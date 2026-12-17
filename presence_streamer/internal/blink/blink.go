// Package blink makes a Blink account's cameras Presence devices
// (specs/streamer.md, "Blink cameras"): one streamer of the profile, the one
// the app's Settings pick, while it leads the profile's streamers
// (specs/streamer-leader.md), logs in to Blink with blinkpy (the
// presence-blink.py helper), and every camera becomes a device of its own,
// with an ID made here, whose clips go through the same chunk pipeline as
// the Pi's own recordings.
//
// The app and this streamer talk through the profile's folder, sealed with
// this streamer's media key (only the profile's devices hold it):
//
//   - devices/<streamer>/blink.json, the app's request: {"email",
//     "password", "pin", "disconnect", "remove" (a camera's device ID),
//     "requestedAt"}. Deleted once handled, so the password doesn't stay
//     in the cloud.
//   - devices/<streamer>/blink-status.json, this streamer's answer:
//     {"state", "error", "account", "cameras": [{"name", "deviceId"}],
//     "lastFetch", "requestedAt", "updatedAt"}.
//
// Here, in the state folder: blink-token.json (blinkpy's token, mode 600:
// never the password) and blink-state.json (the cameras' device IDs, the
// cameras removed, those Blink no longer lists, and where fetching got to).
//
// The account's cameras can change at any time (one added, renamed, moved
// or deleted in Blink's app): every fetch brings the cameras Blink lists
// now, and the devices follow them (listed).
package blink

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/prodbytes/presence/presence_streamer/internal/seal"
)

// States the status says.
const (
	StateOff        = "off"
	StateInstalling = "installing"
	StateLoggingIn  = "logging-in"
	StatePIN        = "pin-required"
	StateConnected  = "connected"
	StateError      = "error"
)

// Store is the profile's folder in the bucket.
type Store interface {
	Put(ctx context.Context, path, key, contentType string) error
	Get(ctx context.Context, key, path string) error
	Delete(ctx context.Context, key string) error
}

// Request is the app's (devices/<streamer>/blink.json).
type Request struct {
	Email      string `json:"email,omitempty"`
	Password   string `json:"password,omitempty"`
	PIN        string `json:"pin,omitempty"`
	Disconnect bool   `json:"disconnect,omitempty"`
	// Remove is a camera's device ID: it's no longer fetched, nor one of
	// the profile's devices.
	Remove      string `json:"remove,omitempty"`
	RequestedAt int64  `json:"requestedAt"`
}

// Camera is a Blink camera and the Presence device it is.
type Camera struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	DeviceID string `json:"deviceId"`
}

// Status is this streamer's answer (devices/<streamer>/blink-status.json).
type Status struct {
	State       string         `json:"state"`
	Error       string         `json:"error,omitempty"`
	Account     string         `json:"account,omitempty"`
	Cameras     []StatusCamera `json:"cameras,omitempty"`
	LastFetch   int64          `json:"lastFetch,omitempty"`
	RequestedAt int64          `json:"requestedAt,omitempty"`
	UpdatedAt   int64          `json:"updatedAt"`
}

// StatusCamera is a camera as the app lists it.
type StatusCamera struct {
	Name     string `json:"name"`
	DeviceID string `json:"deviceId"`
}

// saved is blink-state.json.
type saved struct {
	Account string            `json:"account,omitempty"`
	Cameras map[string]Camera `json:"cameras,omitempty"`
	// Removed are the cameras the app removed, by their Blink ID: not
	// fetched, nor made devices again, till a disconnect forgets them (a
	// new connect then makes each a new device).
	Removed map[string]Camera `json:"removed,omitempty"`
	// Gone are the cameras Blink no longer lists (deleted there), by their
	// Blink ID, with their devices: not registered, nor in the status;
	// their events stay. One Blink lists again is its old device again.
	Gone map[string]Camera `json:"gone,omitempty"`
	// Since is where fetching got to, in epoch seconds.
	Since int64 `json:"since,omitempty"`
	// Handled is the requestedAt of the last request handled.
	Handled int64 `json:"handled,omitempty"`
	// Refused: Blink refused the saved login at the last fetch. It's tried
	// again every Retry (a failed start isn't always a dead login: Blink
	// or the network may only have been out), and a new login clears it.
	Refused bool `json:"refused,omitempty"`
}

// Blink fetches a Blink account's clips for its cameras' devices.
type Blink struct {
	// Dir is the state folder.
	Dir string
	// DeviceID is this streamer's; Key its media key.
	DeviceID string
	Key      []byte
	Store    Store
	// Helper makes the command running presence-blink.py with args.
	Helper func(ctx context.Context, args ...string) *exec.Cmd
	// Ensure makes blinkpy ready to run (installs it the first time).
	Ensure func(ctx context.Context) error
	// NewDevice makes a camera's device ID.
	NewDevice func() string
	// Cameras is told the cameras' device IDs whenever they change, so they
	// join the profile's devices and get their pipelines.
	Cameras func(ctx context.Context, cameras []Camera) error
	// Clip hands a camera's fetched clip to its pipeline (it's moved).
	Clip func(ctx context.Context, camera Camera, file string) error
	// Poll is how often the request is looked for; Every how often clips
	// are fetched; Backfill how far back the first fetch goes.
	Poll, Every, Backfill time.Duration
	// PINWait is how long a PIN is waited for.
	PINWait time.Duration
	// GoneAfter is how long Blink must have left a camera out of its list
	// before it leaves the cameras here (a list can miss one for a moment:
	// its sync module unreachable).
	GoneAfter time.Duration
	// Retry is how often a login Blink refused is tried again (0: never,
	// only a new login from the app brings fetching back).
	Retry time.Duration
	Now   func() time.Time
	Logf  func(string, ...any)

	state     saved
	lastFetch time.Time
	status    Status
	// missing is since when Blink's list has left out each camera.
	missing map[string]time.Time
}

func (b *Blink) statePath() string { return filepath.Join(b.Dir, "blink-state.json") }

// TokenPath is blinkpy's token's file.
func (b *Blink) TokenPath() string { return filepath.Join(b.Dir, "blink-token.json") }

func (b *Blink) requestKey() string { return "devices/" + b.DeviceID + "/blink.json" }
func (b *Blink) statusKey() string  { return "devices/" + b.DeviceID + "/blink-status.json" }

func (b *Blink) now() time.Time {
	if b.Now != nil {
		return b.Now()
	}
	return time.Now()
}

func (b *Blink) load() {
	b.state = saved{}
	if data, err := os.ReadFile(b.statePath()); err == nil {
		json.Unmarshal(data, &b.state)
	}
	if b.state.Cameras == nil {
		b.state.Cameras = map[string]Camera{}
	}
	if b.state.Removed == nil {
		b.state.Removed = map[string]Camera{}
	}
	if b.state.Gone == nil {
		b.state.Gone = map[string]Camera{}
	}
}

func (b *Blink) save() error { return writeFile(b.statePath(), mustJSON(b.state)) }

func mustJSON(v any) []byte {
	data, _ := json.Marshal(v)
	return data
}

func writeFile(path string, data []byte) error {
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

// Known returns the cameras saved (their device IDs), for the start.
func (b *Blink) Known() []Camera {
	b.load()
	return b.cameraList()
}

func (b *Blink) cameraList() []Camera {
	out := make([]Camera, 0, len(b.state.Cameras))
	for _, c := range b.state.Cameras {
		out = append(out, c)
	}
	sort.Slice(out, func(i, j int) bool { return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name) })
	return out
}

func (b *Blink) connected() bool {
	_, err := os.Stat(b.TokenPath())
	return err == nil && !b.state.Refused
}

// Run looks for the app's requests and fetches clips until ctx ends.
func (b *Blink) Run(ctx context.Context) error {
	b.load()
	if b.connected() {
		b.setStatus(ctx, Status{State: StateConnected})
	}
	for {
		b.step(ctx)
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(b.Poll):
		}
	}
}

// step is one look for a request, and a fetch when it's time.
func (b *Blink) step(ctx context.Context) {
	req, err := b.request(ctx)
	if err != nil {
		b.Logf("blink: the request: %v", err)
	}
	if req != nil && req.RequestedAt > b.state.Handled {
		b.handle(ctx, req)
	}
	if b.due() {
		b.fetch(ctx)
	}
}

// due is whether it's time to fetch: every Every while connected, and
// every Retry while the saved login is refused, to see if it still is.
func (b *Blink) due() bool {
	if _, err := os.Stat(b.TokenPath()); err != nil {
		return false
	}
	every := b.Every
	if b.state.Refused {
		if b.Retry <= 0 {
			return false
		}
		every = b.Retry
	}
	return b.now().Sub(b.lastFetch) >= every
}

// request is the app's request, opened; nil when there's none.
func (b *Blink) request(ctx context.Context) (*Request, error) {
	tmp, err := os.MkdirTemp(b.Dir, "blink-req-")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(tmp)
	path := filepath.Join(tmp, "blink.json")
	if err := b.Store.Get(ctx, b.requestKey(), path); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, nil
		}
		return nil, err
	}
	sealed, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer sealed.Close()
	var plain bytes.Buffer
	if err := seal.Open(&plain, sealed, b.Key); err != nil {
		return nil, fmt.Errorf("the request doesn't open with this device's key: %w", err)
	}
	req := &Request{}
	if err := json.Unmarshal(plain.Bytes(), req); err != nil {
		return nil, err
	}
	return req, nil
}

// handle answers one request: a disconnect, a camera removed, or a login.
func (b *Blink) handle(ctx context.Context, req *Request) {
	defer func() {
		b.state.Handled = req.RequestedAt
		if err := b.save(); err != nil {
			b.Logf("blink: saving: %v", err)
		}
		// The password goes from the cloud once it's been used.
		if err := b.Store.Delete(ctx, b.requestKey()); err != nil {
			b.Logf("blink: deleting the request: %v", err)
		}
	}()
	if req.Disconnect {
		os.Remove(b.TokenPath())
		b.state.Account, b.state.Refused = "", false
		// The cameras removed are forgotten: a new connect makes them
		// devices again (new ones).
		b.state.Removed = map[string]Camera{}
		b.Logf("blink: disconnected; its cameras' devices stay")
		b.setStatus(ctx, Status{State: StateOff, RequestedAt: req.RequestedAt})
		return
	}
	if req.Remove != "" {
		b.remove(ctx, req)
		return
	}
	b.login(ctx, req)
}

// remove stops fetching the camera whose device is req.Remove, and takes
// it from the cameras registered (its pipeline stops); it's remembered as
// removed, so neither a fetch nor a login makes it a device again. Its
// device's events stay.
func (b *Blink) remove(ctx context.Context, req *Request) {
	for id, c := range b.state.Cameras {
		if c.DeviceID != req.Remove {
			continue
		}
		delete(b.state.Cameras, id)
		b.state.Removed[id] = c
		b.Logf("blink: camera %q (%s) removed; its device's events stay", c.Name, c.DeviceID)
		if err := b.save(); err != nil {
			b.Logf("blink: saving: %v", err)
		}
		b.announce(ctx)
		os.RemoveAll(filepath.Join(b.Dir, "blink-incoming", id))
	}
	s := Status{State: b.status.State, Error: b.status.Error, RequestedAt: req.RequestedAt}
	if s.State == "" || s.State == StateInstalling || s.State == StateLoggingIn || s.State == StatePIN {
		s.State = StateOff
		if b.connected() {
			s.State = StateConnected
		}
	}
	b.setStatus(ctx, s)
}

func (b *Blink) login(ctx context.Context, req *Request) {
	b.setStatus(ctx, Status{State: StateInstalling, RequestedAt: req.RequestedAt})
	if err := b.Ensure(ctx); err != nil {
		b.fail(ctx, req, "blinkpy couldn't be installed: "+err.Error())
		return
	}
	b.setStatus(ctx, Status{State: StateLoggingIn, RequestedAt: req.RequestedAt})
	cmd := b.Helper(ctx, "login", "--token", b.TokenPath())
	stdin, _ := cmd.StdinPipe()
	stdout, _ := cmd.StdoutPipe()
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	if err := cmd.Start(); err != nil {
		b.fail(ctx, req, "the Blink helper didn't start: "+err.Error())
		return
	}
	defer cmd.Wait()
	defer stdin.Close()
	io.WriteString(stdin, string(mustJSON(map[string]string{"email": req.Email, "password": req.Password}))+"\n")
	lines := bufio.NewScanner(stdout)
	for lines.Scan() {
		var answer struct {
			State   string   `json:"state"`
			Error   string   `json:"error"`
			Cameras []Listed `json:"cameras"`
		}
		if json.Unmarshal(lines.Bytes(), &answer) != nil {
			continue
		}
		switch answer.State {
		case StatePIN:
			b.setStatus(ctx, Status{State: StatePIN, Account: req.Email, RequestedAt: req.RequestedAt})
			pin := b.waitPIN(ctx, req)
			io.WriteString(stdin, string(mustJSON(map[string]string{"pin": pin}))+"\n")
		case "ok":
			b.state.Account, b.state.Refused = req.Email, false
			if b.state.Since == 0 {
				b.state.Since = b.now().Add(-b.Backfill).Unix()
			}
			// One removed stays so: a login doesn't add it again.
			b.listed(answer.Cameras)
			b.save()
			b.announce(ctx)
			b.Logf("blink: logged in as %s, %d camera(s)", req.Email, len(answer.Cameras))
			b.setStatus(ctx, Status{State: StateConnected, RequestedAt: req.RequestedAt})
			b.lastFetch = time.Time{}
			return
		case StateError:
			b.fail(ctx, req, answer.Error)
			return
		}
	}
	b.fail(ctx, req, "the Blink helper stopped: "+strings.TrimSpace(lastLine(stderr.String())))
}

// waitPIN waits for the app's request to carry a PIN (the same request,
// written again with it); "" if none comes in time.
func (b *Blink) waitPIN(ctx context.Context, req *Request) string {
	deadline := b.now().Add(b.PINWait)
	for b.now().Before(deadline) {
		select {
		case <-ctx.Done():
			return ""
		case <-time.After(b.Poll):
		}
		next, err := b.request(ctx)
		if err == nil && next != nil && next.PIN != "" && next.RequestedAt >= req.RequestedAt {
			return next.PIN
		}
	}
	return ""
}

func lastLine(s string) string {
	lines := strings.Split(strings.TrimSpace(s), "\n")
	return lines[len(lines)-1]
}

func (b *Blink) fail(ctx context.Context, req *Request, why string) {
	b.Logf("blink: login failed: %s", why)
	b.setStatus(ctx, Status{State: StateError, Error: why, Account: req.Email, RequestedAt: req.RequestedAt})
}

// Listed is a camera as Blink lists it (the helper's "cameras").
type Listed struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

// listed takes the cameras Blink lists now (a login's, a fetch's), so the
// devices follow the account as it changes: a new camera becomes a device,
// a renamed one is renamed, one gone and back is its old device again, and
// one Blink has left out for GoneAfter leaves the cameras (gone: its
// events stay). The cameras removed in the app stay removed. It says
// whether the cameras changed, to be saved and announced.
func (b *Blink) listed(cameras []Listed) bool {
	changed := false
	seen := map[string]bool{}
	for _, c := range cameras {
		if c.ID == "" {
			continue
		}
		seen[c.ID] = true
		if _, removed := b.state.Removed[c.ID]; removed {
			continue
		}
		before, known := b.state.Cameras[c.ID]
		if after, _ := b.camera(c.ID, c.Name); !known || after.Name != before.Name {
			changed = true
		}
	}
	if b.missing == nil {
		b.missing = map[string]time.Time{}
	}
	for id, c := range b.state.Cameras {
		if seen[id] {
			delete(b.missing, id)
			continue
		}
		since, was := b.missing[id]
		if !was {
			since = b.now()
			b.missing[id] = since
		}
		if b.now().Sub(since) < b.GoneAfter {
			continue
		}
		delete(b.missing, id)
		delete(b.state.Cameras, id)
		b.state.Gone[id] = c
		b.Logf("blink: camera %q (%s) is no longer in the Blink account; its device's events stay", c.Name, c.DeviceID)
		changed = true
	}
	return changed
}

// camera is Blink camera id's device, made the first time it's seen; one
// that was gone from Blink's list is its old device again.
func (b *Blink) camera(id, name string) (Camera, bool) {
	if c, ok := b.state.Cameras[id]; ok {
		if name != "" && c.Name != name {
			b.Logf("blink: camera %q (%s) is now %q", c.Name, c.DeviceID, name)
			c.Name = name
			b.state.Cameras[id] = c
		}
		return c, false
	}
	if c, ok := b.state.Gone[id]; ok {
		delete(b.state.Gone, id)
		if name != "" {
			c.Name = name
		}
		b.state.Cameras[id] = c
		b.Logf("blink: camera %q is back in the Blink account, as device %s again", c.Name, c.DeviceID)
		return c, true
	}
	c := Camera{ID: id, Name: name, DeviceID: b.NewDevice()}
	b.state.Cameras[id] = c
	b.Logf("blink: camera %q is device %s", name, c.DeviceID)
	return c, true
}

func (b *Blink) announce(ctx context.Context) {
	if b.Cameras == nil {
		return
	}
	if err := b.Cameras(ctx, b.cameraList()); err != nil {
		b.Logf("blink: registering the cameras: %v", err)
	}
}

// fetch downloads the clips since the last fetch and hands them over.
func (b *Blink) fetch(ctx context.Context) {
	b.lastFetch = b.now()
	if err := b.Ensure(ctx); err != nil {
		b.Logf("blink: blinkpy: %v", err)
		return
	}
	out := filepath.Join(b.Dir, "blink-incoming")
	os.MkdirAll(out, 0o700)
	args := []string{"fetch", "--token", b.TokenPath(), "--since", fmt.Sprint(b.state.Since), "--out", out}
	if len(b.state.Removed) > 0 {
		// The cameras removed aren't downloaded.
		skip := make([]string, 0, len(b.state.Removed))
		for id := range b.state.Removed {
			skip = append(skip, id)
		}
		sort.Strings(skip)
		args = append(args, "--skip", strings.Join(skip, ","))
	}
	cmd := b.Helper(ctx, args...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	err := cmd.Run()
	added := false
	handed := map[string]bool{}
	for _, line := range strings.Split(stdout.String(), "\n") {
		var answer struct {
			State  string `json:"state"`
			Error  string `json:"error"`
			Latest int64  `json:"latest"`
			// The cameras Blink lists now; nil when the line isn't theirs.
			Cameras *[]Listed `json:"cameras"`
			Clip    *struct {
				Camera string `json:"camera"`
				Name   string `json:"name"`
				File   string `json:"file"`
			} `json:"clip"`
		}
		if json.Unmarshal([]byte(line), &answer) != nil {
			continue
		}
		if answer.Cameras != nil {
			// The account as it is now: its devices follow it.
			if b.listed(*answer.Cameras) {
				b.save()
				b.announce(ctx)
			}
			continue
		}
		if c := answer.Clip; c != nil {
			if _, removed := b.state.Removed[c.Camera]; removed {
				// Removed: not handed over (the helper skips it).
				os.Remove(c.File)
				continue
			}
			// A clip names its camera as it was called when the clip was
			// made: only a camera not known yet takes its name from one
			// (Blink's list names the others, as they're called now).
			name := c.Name
			if _, known := b.state.Cameras[c.Camera]; known {
				name = ""
			} else if _, gone := b.state.Gone[c.Camera]; gone {
				name = ""
			}
			camera, isNew := b.camera(c.Camera, name)
			added = added || isNew
			if added {
				b.save()
				b.announce(ctx)
				added = false
			}
			handed[c.File] = true
			if err := b.Clip(ctx, camera, c.File); err != nil {
				b.Logf("blink: clip %s: %v", c.File, err)
			}
			continue
		}
		if answer.State == "ok" && answer.Latest >= b.state.Since {
			b.state.Since = answer.Latest + 1
		}
		if answer.State == StateError {
			b.Logf("blink: fetching: %s", answer.Error)
		}
	}
	b.leftovers(ctx, out, handed)
	var exit *exec.ExitError
	if errors.As(err, &exit) && exit.ExitCode() == 2 {
		// The saved login was refused: a new login from the app brings
		// fetching back, and so does a later try that Blink takes (it,
		// or the network, may only have been out).
		if !b.state.Refused {
			if b.Retry > 0 {
				b.Logf("blink: Blink refused the saved login; trying it again every %s", b.Retry)
			} else {
				b.Logf("blink: Blink refused the saved login; waiting for a new one")
			}
		}
		b.state.Refused = true
		b.setStatus(ctx, Status{State: StateError, Error: "Blink refused the saved login: log in again"})
	} else if err != nil {
		b.Logf("blink: fetching: %v %s", err, strings.TrimSpace(lastLine(stderr.String())))
	} else {
		if b.state.Refused {
			b.Logf("blink: Blink takes the saved login again; fetching")
		}
		b.state.Refused = false
		b.setStatus(ctx, Status{State: StateConnected, LastFetch: b.now().UnixMilli()})
	}
	if err := b.save(); err != nil {
		b.Logf("blink: saving: %v", err)
	}
}

// leftovers hands over the clips a fetch left in out without handing them
// (the streamer stopped before it read the helper's answer, which then
// skips a clip it finds downloaded already; a hand-over that failed), so
// none stays here unsent; handed are this fetch's, handed already. A
// download cut off (`.part`) is deleted: the helper fetches it again while
// Blink still lists it, since where fetching got to moves on only after a
// whole fetch.
func (b *Blink) leftovers(ctx context.Context, out string, handed map[string]bool) {
	dirs, _ := os.ReadDir(out)
	for _, d := range dirs {
		if !d.IsDir() {
			continue
		}
		if _, removed := b.state.Removed[d.Name()]; removed {
			os.RemoveAll(filepath.Join(out, d.Name()))
			continue
		}
		camera, known := b.state.Cameras[d.Name()]
		files, _ := os.ReadDir(filepath.Join(out, d.Name()))
		for _, f := range files {
			file := filepath.Join(out, d.Name(), f.Name())
			switch {
			case strings.HasSuffix(f.Name(), ".part"):
				os.Remove(file)
			case known && !handed[file] && strings.HasPrefix(f.Name(), "rec-") && strings.HasSuffix(f.Name(), ".mp4"):
				if err := b.Clip(ctx, camera, file); err != nil {
					b.Logf("blink: clip %s: %v", file, err)
				}
			}
		}
	}
}

// setStatus publishes the status, sealed, with the cameras and account.
func (b *Blink) setStatus(ctx context.Context, s Status) {
	if s.LastFetch == 0 {
		s.LastFetch = b.status.LastFetch
	}
	if s.Account == "" {
		s.Account = b.state.Account
	}
	if s.RequestedAt == 0 {
		s.RequestedAt = b.state.Handled
	}
	for _, c := range b.cameraList() {
		s.Cameras = append(s.Cameras, StatusCamera{Name: c.Name, DeviceID: c.DeviceID})
	}
	s.UpdatedAt = b.now().UnixMilli()
	b.status = s
	plain := filepath.Join(b.Dir, "blink-status.json")
	if err := writeFile(plain, mustJSON(s)); err != nil {
		b.Logf("blink: status: %v", err)
		return
	}
	defer os.Remove(plain)
	sealed := plain + ".sealed"
	if err := seal.File(plain, sealed, b.Key, b.DeviceID); err != nil {
		b.Logf("blink: status: %v", err)
		return
	}
	defer os.Remove(sealed)
	if err := b.Store.Put(ctx, sealed, b.statusKey(), "application/octet-stream"); err != nil {
		b.Logf("blink: status: %v", err)
	}
}
