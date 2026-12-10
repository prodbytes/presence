package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/prodbytes/presence/presence_streamer/internal/detect"
	"github.com/prodbytes/presence/presence_streamer/internal/presence"
	"github.com/prodbytes/presence/presence_streamer/internal/session"
	"github.com/prodbytes/presence/presence_streamer/internal/stream"
)

const (
	thisStreamer  = "brave_little_lamp"
	otherStreamer = "swift_gentle_fox"
)

// fakeLease is the lease as collect asks for it: the profile led by leader,
// or the asking failing with err.
type fakeLease struct {
	mu      sync.Mutex
	leader  string
	err     error
	silence time.Duration
	asked   chan struct{}
}

func newFakeLease(leader string) *fakeLease {
	return &fakeLease{leader: leader, silence: time.Hour, asked: make(chan struct{}, 1<<16)}
}

func (f *fakeLease) set(leader string, err error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.leader, f.err = leader, err
}

func (f *fakeLease) ask(context.Context) (presence.Lease, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.asked <- struct{}{}
	if f.err != nil {
		return presence.Lease{}, f.err
	}
	return presence.Lease{Leader: f.leader == thisStreamer, StreamLeader: &presence.Leader{Device: f.leader, SeenAt: 1},
		SilenceMs: f.silence.Milliseconds()}, nil
}

// asks waits for the lease to be asked n more times, counted from now.
func (f *fakeLease) asks(t *testing.T, n int) {
	t.Helper()
	for len(f.asked) > 0 {
		<-f.asked
	}
	for range n {
		select {
		case <-f.asked:
		case <-time.After(10 * time.Second):
			t.Fatal("the lease isn't asked")
		}
	}
}

// fakeTerms are the terms of collecting collect starts: each runs until it's
// stopped, and stopping one takes a while, as a pipeline's does (or, after
// hold, for as long as the test says).
type fakeTerms struct {
	t       *testing.T
	running atomic.Int32
	events  chan string
	// Each held stop says here that it began.
	stopping chan struct{}
	mu       sync.Mutex
	held     chan struct{}
}

func newFakeTerms(t *testing.T) *fakeTerms {
	return &fakeTerms{t: t, events: make(chan string, 64), stopping: make(chan struct{}, 64)}
}

func (f *fakeTerms) start(context.Context) func() {
	if n := f.running.Add(1); n != 1 {
		f.t.Errorf("%d terms at once", n)
	}
	f.events <- "start"
	return func() {
		f.mu.Lock()
		held := f.held
		f.mu.Unlock()
		if held != nil {
			f.stopping <- struct{}{}
			<-held
		} else {
			time.Sleep(20 * time.Millisecond)
		}
		f.running.Add(-1)
		f.events <- "stop"
	}
}

// hold makes a stop that begins from now on last until release, as one
// with a search to finish: what collect does meanwhile can be looked at.
func (f *fakeTerms) hold() {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.held = make(chan struct{})
	// A test that fails while it holds one must still end.
	f.t.Cleanup(f.release)
}

func (f *fakeTerms) release() {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.held != nil {
		close(f.held)
		f.held = nil
	}
}

// stopBegun waits for a held stop to begin.
func (f *fakeTerms) stopBegun(t *testing.T) {
	t.Helper()
	select {
	case <-f.stopping:
	case <-time.After(10 * time.Second):
		t.Fatal("the term isn't stopped")
	}
}

// heldUp checks that collect waits for a stop under way, though the lease
// says this streamer leads again: no term starts until the stop, let go
// only then, has ended. One started sooner would run beside the last one's
// pipelines, on the same spools and state files.
func (f *fakeTerms) heldUp(t *testing.T, lease *fakeLease) {
	t.Helper()
	f.stopBegun(t)
	lease.set(thisStreamer, nil)
	// Time for several asks, were collect not waiting.
	time.Sleep(5 * leaseEvery)
	f.none(t)
	if n := f.running.Load(); n != 1 {
		t.Fatalf("%d terms while one stops", n)
	}
	f.release()
	if e := f.next(t); e != "stop" {
		t.Fatalf("let go: a term's %s", e)
	}
	if e := f.next(t); e != "start" {
		t.Fatalf("leading again: a term's %s", e)
	}
}

// fakeClock is the time as collect reads it: it stands still until the test
// moves it on.
type fakeClock struct {
	mu sync.Mutex
	at time.Time
}

// setClock makes collect read the time from a fakeClock until the test
// ends. Called before collect starts, so it's put back after it returned.
func setClock(t *testing.T) *fakeClock {
	c := &fakeClock{at: time.Now()}
	was := now
	now = func() time.Time {
		c.mu.Lock()
		defer c.mu.Unlock()
		return c.at
	}
	t.Cleanup(func() { now = was })
	return c
}

func (c *fakeClock) advance(by time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.at = c.at.Add(by)
}

// next is the next term started or stopped.
func (f *fakeTerms) next(t *testing.T) string {
	t.Helper()
	select {
	case e := <-f.events:
		return e
	case <-time.After(10 * time.Second):
		t.Fatal("no term started or stopped")
		return ""
	}
}

// none fails when a term started or stopped.
func (f *fakeTerms) none(t *testing.T) {
	t.Helper()
	select {
	case e := <-f.events:
		t.Fatalf("a term's %s", e)
	default:
	}
}

// logged keeps what's logged.
type logged struct {
	mu    sync.Mutex
	lines []string
}

func (l *logged) logf(format string, args ...any) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.lines = append(l.lines, fmt.Sprintf(format, args...))
}

// count is how many lines have text in them.
func (l *logged) count(text string) int {
	l.mu.Lock()
	defer l.mu.Unlock()
	n := 0
	for _, line := range l.lines {
		if strings.Contains(line, text) {
			n++
		}
	}
	return n
}

// collecting runs collect, as a streamer with a camera of its own, until
// the test ends; ctx is the streamer's, which collect may only cancel for a
// fatal error, and done closes when collect returns.
func collecting(t *testing.T, lease *fakeLease, terms *fakeTerms, logf func(string, ...any)) (ctx context.Context, cancel context.CancelCauseFunc, done chan struct{}) {
	return collectingWith(t, true, lease, terms, logf)
}

// collectingWith is collecting for a streamer with a camera of its own, or
// without one.
func collectingWith(t *testing.T, camera bool, lease *fakeLease, terms *fakeTerms, logf func(string, ...any)) (ctx context.Context, cancel context.CancelCauseFunc, done chan struct{}) {
	ctx, cancel = context.WithCancelCause(context.Background())
	done = make(chan struct{})
	go func() {
		defer close(done)
		collect(ctx, lease.ask, terms.start, cancel, camera, logf)
	}()
	t.Cleanup(func() {
		cancel(nil)
		<-done
	})
	return ctx, cancel, done
}

func returned(t *testing.T, done chan struct{}) {
	t.Helper()
	select {
	case <-done:
	case <-time.After(10 * time.Second):
		t.Fatal("collect doesn't return")
	}
}

// The leader collects, and only it: a streamer that doesn't lead goes on
// streaming (its context lasts), and starts collecting when the place is
// its own; it stops when another takes it, and never runs two terms.
func TestCollectsOnlyWhileItLeads(t *testing.T) {
	fastLease(t)
	lease, terms, said := newFakeLease(otherStreamer), newFakeTerms(t), &logged{}
	ctx, cancel, done := collecting(t, lease, terms, said.logf)

	// Another leads: nothing is collected, and the streamer isn't stopped.
	lease.asks(t, 3)
	terms.none(t)
	if ctx.Err() != nil {
		t.Fatalf("stopped while another leads: %v", context.Cause(ctx))
	}
	// Who leads is said once, not at every ask.
	if n := said.count(otherStreamer + " leads the profile's streamers and collects"); n != 1 {
		t.Errorf("who leads said %d times: %q", n, said.lines)
	}

	// The place is its own: one term, however often the lease is renewed.
	lease.set(thisStreamer, nil)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading: a term's %s", e)
	}
	lease.asks(t, 3)
	terms.none(t)

	// Another takes it: the term is stopped, the streamer isn't.
	lease.set(otherStreamer, nil)
	if e := terms.next(t); e != "stop" {
		t.Fatalf("another leads: a term's %s", e)
	}
	lease.asks(t, 3)
	terms.none(t)
	if ctx.Err() != nil {
		t.Fatalf("stopped when another took the lead: %v", context.Cause(ctx))
	}
	if n := said.count(otherStreamer + " leads the profile's streamers now"); n != 1 || said.count("keeps streaming its own camera") != 1 {
		t.Errorf("the lead lost said %d times: %q", n, said.lines)
	}

	// Leading again: a second term, after the first ended.
	lease.set(thisStreamer, nil)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading again: a term's %s", e)
	}
	if n := said.count("leading the profile's streamers: collecting from its Blink, GoPro, Reolink and USB cameras"); n != 2 {
		t.Errorf("leading said %d times: %q", n, said.lines)
	}

	// Another takes it and gives it back while the term is still stopping:
	// the third term waits for the second to have ended.
	terms.hold()
	lease.set(otherStreamer, nil)
	terms.heldUp(t, lease)
	if n := said.count("leading the profile's streamers: collecting"); n != 3 {
		t.Errorf("leading said %d times: %q", n, said.lines)
	}

	// The streamer stops: the term is stopped, and waited for, first.
	cancel(nil)
	returned(t, done)
	if e := terms.next(t); e != "stop" || terms.running.Load() != 0 {
		t.Fatalf("stopped: a term's %s, %d running", e, terms.running.Load())
	}
	terms.none(t)
	if n := said.count(otherStreamer + " leads the profile's streamers and collects"); n != 1 {
		t.Errorf("who leads said %d times: %q", n, said.lines)
	}
}

// A leader that can't renew its lease for as long as a leader may be silent
// (less one ask) stops collecting (another may lead by then), not sooner,
// goes on streaming, and collects again once the lease is its own.
func TestStopsCollectingWhenTheLeaseLapses(t *testing.T) {
	fastLease(t)
	clock := setClock(t)
	lease, terms, said := newFakeLease(thisStreamer), newFakeTerms(t), &logged{}
	// Leaders are replaced after an hour of silence: this one must have
	// stopped one ask before that.
	lapse := lease.silence - leaseEvery
	ctx, _, _ := collecting(t, lease, terms, said.logf)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading: a term's %s", e)
	}
	// unreachable is the auth API, from now on. It returns once an ask
	// failed: the last renewal is noted by then, at the clock's time.
	unreachable := func() {
		lease.set("", errors.New("network down"))
		lease.asks(t, 1)
	}

	// Just short of that long without a renewal: still collecting.
	unreachable()
	clock.advance(lapse - time.Millisecond)
	lease.asks(t, 3)
	terms.none(t)
	if terms.running.Load() != 1 || said.count("couldn't be renewed") != 0 {
		t.Fatalf("%d terms just before the lease lapsed, said %q", terms.running.Load(), said.lines)
	}

	// That long: stopped, and the streamer isn't.
	clock.advance(time.Millisecond)
	if e := terms.next(t); e != "stop" {
		t.Fatalf("the lease lapsed: a term's %s", e)
	}
	lease.asks(t, 3)
	terms.none(t)
	if ctx.Err() != nil {
		t.Fatalf("stopped when the lease lapsed: %v", context.Cause(ctx))
	}
	if said.count("the lead couldn't be renewed for 1h0m0s") != 1 || said.count("keeps streaming its own camera") != 1 ||
		said.count("asking for the lead: network down") == 0 {
		t.Errorf("said %q", said.lines)
	}

	// Back, and still the leader.
	lease.set(thisStreamer, nil)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading again: a term's %s", e)
	}

	// It lapses again, and the auth API is back while the term is still
	// stopping: the third term waits for the second to have ended.
	terms.hold()
	unreachable()
	clock.advance(lapse)
	terms.heldUp(t, lease)
	if n := said.count("couldn't be renewed"); n != 2 {
		t.Errorf("the lapse said %d times: %q", n, said.lines)
	}
}

// The lease is asked for at once, not after the first leaseEvery (5
// minutes, left as it is here): a leader that starts collects right away.
func TestAsksForTheLeadAtOnce(t *testing.T) {
	lease, terms := newFakeLease(thisStreamer), newFakeTerms(t)
	collecting(t, lease, terms, t.Logf)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading: a term's %s", e)
	}
}

// A streamer without a camera of its own records nothing: it isn't said to
// stream its own camera, while another leads, when it loses the lead or
// when its lease lapses.
func TestAStreamerWithoutACameraIsntSaidToStream(t *testing.T) {
	fastLease(t)
	clock := setClock(t)
	lease, terms, said := newFakeLease(otherStreamer), newFakeTerms(t), &logged{}
	collectingWith(t, false, lease, terms, said.logf)
	const idle = "this one has no camera of its own and stays idle until it leads"

	// Another leads.
	lease.asks(t, 3)
	if n := said.count(otherStreamer + " leads the profile's streamers and collects from its Blink, GoPro, Reolink and USB cameras; " + idle); n != 1 {
		t.Errorf("another leads said %d times: %q", n, said.lines)
	}

	// It leads, then another does.
	lease.set(thisStreamer, nil)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading: a term's %s", e)
	}
	lease.set(otherStreamer, nil)
	if e := terms.next(t); e != "stop" {
		t.Fatalf("another leads: a term's %s", e)
	}
	if n := said.count("stopped collecting here; " + idle + " again"); n != 1 {
		t.Errorf("the lead lost said %d times: %q", n, said.lines)
	}

	// It leads again, and its lease lapses.
	lease.set(thisStreamer, nil)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading again: a term's %s", e)
	}
	lease.set("", errors.New("network down"))
	lease.asks(t, 1)
	clock.advance(lease.silence - leaseEvery)
	if e := terms.next(t); e != "stop" {
		t.Fatalf("the lease lapsed: a term's %s", e)
	}
	if n := said.count("stopped collecting from the profile's Blink, GoPro, Reolink and USB cameras; " + idle + " again"); n != 1 {
		t.Errorf("the lapse said %d times: %q", n, said.lines)
	}
	if n := said.count("its own camera"); n != 0 {
		t.Errorf("said to stream its own camera %d times: %q", n, said.lines)
	}
}

// Asks that fail for less than that leave the term alone.
func TestKeepsCollectingThroughFailedAsks(t *testing.T) {
	fastLease(t)
	lease, terms := newFakeLease(thisStreamer), newFakeTerms(t)
	ctx, _, _ := collecting(t, lease, terms, t.Logf)
	if e := terms.next(t); e != "start" {
		t.Fatalf("leading: a term's %s", e)
	}
	lease.set("", errors.New("network down"))
	lease.asks(t, 5)
	lease.set(thisStreamer, nil)
	lease.asks(t, 3)
	terms.none(t)
	if ctx.Err() != nil || terms.running.Load() != 1 {
		t.Fatalf("%d terms, the streamer: %v", terms.running.Load(), context.Cause(ctx))
	}
}

// A lease refused for good (the key, a free profile, the device limit)
// stops the streamer, collecting or not; an older auth API's "another
// leads" doesn't.
func TestAFatalLeaseStopsTheStreamer(t *testing.T) {
	fastLease(t)
	for _, leader := range []string{thisStreamer, otherStreamer} {
		for _, fatal := range []error{presence.ErrKeyRefused, session.ErrFree, presence.ErrDeviceLimit} {
			lease, terms := newFakeLease(leader), newFakeTerms(t)
			ctx, _, done := collecting(t, lease, terms, t.Logf)
			if leader == thisStreamer {
				terms.next(t)
			}
			lease.asks(t, 2)
			lease.set("", fmt.Errorf("the lease: %w", fatal))
			returned(t, done)
			if cause := context.Cause(ctx); !errors.Is(cause, fatal) {
				t.Errorf("led by %s, %v: stopped with %v", leader, fatal, cause)
			}
			// The term was stopped before collect returned.
			if terms.running.Load() != 0 {
				t.Errorf("led by %s, %v: %d terms left", leader, fatal, terms.running.Load())
			}
		}
	}

	lease, terms := newFakeLease(thisStreamer), newFakeTerms(t)
	ctx, _, _ := collecting(t, lease, terms, t.Logf)
	terms.next(t)
	lease.set("", presence.NotLeaderError{Leader: &presence.Leader{Device: otherStreamer}})
	lease.asks(t, 3)
	terms.none(t)
	if ctx.Err() != nil {
		t.Errorf("stopped: %v", context.Cause(ctx))
	}
}

// A term's collectors are started on a context and a WaitGroup of its own:
// stopping it waits for everything they started, takes the cameras back,
// and leaves the streamer's context alone.
func TestATermStopsAllItStarted(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var mu sync.Mutex
	var cameras func() []string
	setCameras := func(f func() []string) {
		mu.Lock()
		defer mu.Unlock()
		cameras = f
	}
	sent := func() string {
		mu.Lock()
		defer mu.Unlock()
		if cameras == nil {
			return "none"
		}
		return strings.Join(cameras(), " ")
	}
	var running, made atomic.Int32
	kind := func(camera string) collector {
		return func(ctx context.Context, wg *sync.WaitGroup) (func() []string, func()) {
			made.Add(1)
			// As a pipeline of a camera known from before: at once.
			wg.Add(1)
			running.Add(1)
			go func() {
				defer wg.Done()
				<-ctx.Done()
				// What was under way ends first.
				time.Sleep(20 * time.Millisecond)
				running.Add(-1)
			}()
			return func() []string { return []string{camera} }, func() {
				wg.Add(1)
				running.Add(1)
				go func() {
					defer wg.Done()
					<-ctx.Done()
					running.Add(-1)
				}()
			}
		}
	}
	off := func(context.Context, *sync.WaitGroup) (func() []string, func()) { return nil, nil }
	kinds := []collector{kind("blink_camera_1"), off, kind("usb_camera_1")}

	for term := 1; term <= 2; term++ {
		stop := startTerm(ctx, kinds, setCameras)
		if running.Load() != 4 || sent() != "blink_camera_1 usb_camera_1" {
			t.Fatalf("term %d: %d running, cameras %s", term, running.Load(), sent())
		}
		stop()
		if running.Load() != 0 || sent() != "none" {
			t.Fatalf("term %d stopped: %d running, cameras %s", term, running.Load(), sent())
		}
		// Each term makes its collectors anew.
		if int(made.Load()) != 2*term {
			t.Fatalf("term %d: %d collectors made", term, made.Load())
		}
	}
	if ctx.Err() != nil {
		t.Fatal("stopping a term stopped the streamer")
	}

	// The streamer stopping ends the term too; stop still waits for it.
	stop := startTerm(ctx, kinds, setCameras)
	cancel()
	stop()
	if running.Load() != 0 || sent() != "none" {
		t.Fatalf("the streamer stopped: %d running, cameras %s", running.Load(), sent())
	}
}

// Leadership lost and had again, with real camera pipelines: each term runs
// pipelines of its own (the first one's are over with it), so a clip left
// in a camera's spool when a term ended goes up in the next, once.
func TestTheNextTermSendsWhatTheLastLeft(t *testing.T) {
	fastLease(t)
	state := t.TempDir()
	bucket := &verifyingBucket{objects: map[string][]byte{}, puts: map[string]int{}}
	base := &stream.Streamer{
		Store: bucket, Searcher: person{},
		Keyframes: func(_ context.Context, _, dir string) ([]detect.Frame, error) {
			return []detect.Frame{{Path: filepath.Join(dir, "1.jpg")}}, nil
		},
		Duration: func(context.Context, string) (time.Duration, error) { return 30 * time.Second, nil },
		Key:      make([]byte, 32), ProfileID: "automatic_paranoid_axolotl",
		UserID:      func() string { return "42" },
		ObjectScore: 0.6, Logf: t.Logf,
	}
	spool := filepath.Join(state, "spool", "blink")
	camera := cameraRef{DeviceID: "calm_quiet_camera", Name: "Porch"}
	leave := func(name string) {
		os.MkdirAll(filepath.Join(spool, camera.DeviceID), 0o700)
		if err := os.WriteFile(filepath.Join(spool, camera.DeviceID, name), []byte("video "+name), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	sent := func(events int) {
		t.Helper()
		for deadline := time.Now().Add(20 * time.Second); ; time.Sleep(10 * time.Millisecond) {
			n, _ := bucket.count("events/")
			left, _ := filepath.Glob(filepath.Join(spool, camera.DeviceID, "*"))
			if n == events && len(left) == 0 {
				return
			}
			if time.Now().After(deadline) {
				t.Fatalf("events %d, left %v", n, left)
			}
		}
	}

	ctx, cancel := context.WithCancelCause(context.Background())
	defer cancel(nil)
	// The camera is known from before, as a manager's Known says: its
	// pipeline starts with the term.
	var mu sync.Mutex
	var terms []*cameraPipelines
	kinds := []collector{func(ctx context.Context, wg *sync.WaitGroup) (func() []string, func()) {
		p := newCameraPipelines(ctx, base, spool, "blink", "Blink", wg, cancel, t.Logf)
		p.set([]cameraRef{camera}, true)
		mu.Lock()
		terms = append(terms, p)
		mu.Unlock()
		return p.deviceIDs, func() {}
	}}
	var cameras atomic.Value
	cameras.Store("")
	setCameras := func(f func() []string) {
		if f == nil {
			cameras.Store("")
			return
		}
		cameras.Store(strings.Join(f(), " "))
	}
	lease := newFakeLease(thisStreamer)
	started := make(chan func(), 1)
	done := make(chan struct{})
	go func() {
		defer close(done)
		collect(ctx, lease.ask, func(ctx context.Context) func() {
			stop := startTerm(ctx, kinds, setCameras)
			stopped := func() {
				stop()
				started <- nil
			}
			started <- stopped
			return stopped
		}, cancel, true, t.Logf)
	}()
	next := func(what string) {
		t.Helper()
		select {
		case f := <-started:
			if (f != nil) != (what == "start") {
				t.Fatalf("not a term's %s", what)
			}
		case <-time.After(20 * time.Second):
			t.Fatalf("no term's %s", what)
		}
	}

	leave("rec-blink-20261014T120000.mp4")
	next("start")
	sent(1)
	if cameras.Load() != camera.DeviceID {
		t.Errorf("leading: cameras %q", cameras.Load())
	}

	// Another leads: the term ends, and what comes after it waits.
	lease.set(otherStreamer, nil)
	next("stop")
	leave("rec-blink-20261014T120100.mp4")
	if cameras.Load() != "" {
		t.Errorf("not leading: cameras %q", cameras.Load())
	}
	lease.asks(t, 3)
	if n, _ := bucket.count("events/"); n != 1 || ctx.Err() != nil {
		t.Fatalf("not leading: %d events, the streamer: %v", n, context.Cause(ctx))
	}

	// Leading again: pipelines anew, which send it.
	lease.set(thisStreamer, nil)
	next("start")
	sent(2)
	// Only the camera's settings go up again with each term.
	bucket.mu.Lock()
	for key, puts := range bucket.puts {
		if puts != 1 && !strings.HasSuffix(key, "/settings.json") {
			t.Errorf("%s uploaded %d times", key, puts)
		}
	}
	bucket.mu.Unlock()
	mu.Lock()
	if len(terms) != 2 || terms[0] == terms[1] || terms[0].ctx.Err() == nil || terms[1].ctx.Err() != nil {
		t.Errorf("%d terms' pipelines", len(terms))
	}
	mu.Unlock()

	cancel(nil)
	returned(t, done)
	next("stop")
}
