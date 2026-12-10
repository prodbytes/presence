package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/prodbytes/presence/presence_streamer/internal/presence"
	"github.com/prodbytes/presence/presence_streamer/internal/session"
	"github.com/prodbytes/presence/presence_streamer/internal/state"
)

func TestDetectInCloud(t *testing.T) {
	const mb = 1 << 20
	for _, c := range []struct {
		mode  string
		total int64
		cloud bool
	}{
		{"auto", 427 * mb, true},   // Pi Zero W (512 MB)
		{"auto", 922 * mb, true},   // Pi 3 (1 GB)
		{"auto", 1849 * mb, false}, // Pi 4 2 GB, as it reports itself
		{"auto", 7820 * mb, false}, // Pi 5 8 GB
		{"auto", 0, false},         // unknown
		{"local", 427 * mb, false},
		{"cloud", 7820 * mb, true},
	} {
		cloud, why, err := detectInCloud(c.mode, c.total)
		if err != nil || cloud != c.cloud || why == "" {
			t.Errorf("%s with %d MB: cloud %v (%q), %v", c.mode, c.total/mb, cloud, why, err)
		}
	}
	if _, _, err := detectInCloud("gpu", 0); err == nil {
		t.Error("an unknown mode taken")
	}
}

func TestMemTotal(t *testing.T) {
	// Linux only; elsewhere it's unknown (0).
	if total := memTotal(); total < 0 {
		t.Fatalf("memory %d", total)
	}
}

func TestChooseProfile(t *testing.T) {
	saved := &state.State{ProfileID: "saved_profile_id"}
	for _, c := range []struct {
		flag, saved, want string
		bad               bool
	}{
		{"given_profile_id", "", "given_profile_id", false},
		{"", "saved_profile_id", "saved_profile_id", false},
		{"", "", "", false}, // the account's, after the sign-in
		{"not a profile", "", "", true},
	} {
		saved.ProfileID = c.saved
		got, err := chooseProfile(&options{profile: c.flag}, saved)
		if got != c.want || (err != nil) != c.bad {
			t.Errorf("--profile %q, saved %q: %q, %v", c.flag, c.saved, got, err)
		}
	}
}

// leaseServer is the auth API's lease route, the profile led by leader
// (empty: none; "fail": it answers 500). Its credentials route is api's:
// "new" answers every streamer, and says whether it leads; "old", an older
// auth API, answers the leader only (409 to another); "refuse" says another
// leads whatever the lease says; empty, it's not to be asked.
type leaseServer struct {
	mu          sync.Mutex
	leader      string
	api         string
	asked       int
	credentials int
}

func (l *leaseServer) set(leader string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.leader = leader
}

// counts are how often the lease and the credentials were asked for.
func (l *leaseServer) counts() (lease, credentials int) {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.asked, l.credentials
}

func (l *leaseServer) session(t *testing.T) *session.Session {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		credentials := r.URL.Path == "/api/auth/stream/credentials" && l.api != ""
		if (r.URL.Path != "/api/auth/stream/lease" && !credentials) || r.Header.Get("Authorization") != "Bearer psk_good" {
			t.Errorf("%s %s", r.Method, r.URL.Path)
			w.WriteHeader(404)
			return
		}
		body, _ := io.ReadAll(r.Body)
		if string(body) != "calm_quiet_otter brave_little_lamp" {
			t.Errorf("%s body %q", r.URL.Path, body)
		}
		l.mu.Lock()
		defer l.mu.Unlock()
		if credentials {
			l.credentials++
			leads := l.leader == "brave_little_lamp"
			if l.api == "refuse" || (l.api == "old" && !leads) {
				w.WriteHeader(409)
				fmt.Fprintf(w, `{"error":"another streamer leads this profile","reason":"notLeader","streamLeader":{"device":"swift_gentle_fox","seenAt":1}}`)
				return
			}
			says := ""
			if l.api == "new" {
				says = fmt.Sprintf(`"leader":%t,`, leads)
			}
			// As the local stack answers: with the AWS credentials.
			fmt.Fprintf(w, `{"identityId":"us-east-1:0f3c1a2b-4d5e-4f60-8a7b-9c0d1e2f3a4b","token":"tok","tier":"premium","bucket":"user-data-test",`+
				`"streamLeader":{"device":%q,"seenAt":1},%s"userId":"7",`+
				`"credentials":{"AccessKeyId":"AK","SecretKey":"SK","SessionToken":"ST","Expiration":%d}}`,
				l.leader, says, time.Now().Add(time.Hour).Unix())
			return
		}
		l.asked++
		switch l.leader {
		case "fail":
			w.WriteHeader(500)
		case "":
			l.leader = "brave_little_lamp"
			fallthrough
		default:
			fmt.Fprintf(w, `{"leader":%t,"streamLeader":{"device":%q,"seenAt":1},"silenceMs":60}`,
				l.leader == "brave_little_lamp", l.leader)
		}
	}))
	t.Cleanup(srv.Close)
	return &session.Session{API: &presence.API{BaseURL: srv.URL}, StreamKey: "psk_good",
		ProfileID: "calm_quiet_otter", DeviceID: "brave_little_lamp"}
}

func fastLease(t *testing.T) {
	was := leaseEvery
	leaseEvery = 10 * time.Millisecond
	t.Cleanup(func() { leaseEvery = was })
}

// An older auth API lets only the leader stream: there, a streamer waits
// for the lead, as every streamer did before.
func TestWaitsToLeadWithAnOlderAuthAPI(t *testing.T) {
	fastLease(t)
	l := &leaseServer{leader: "swift_gentle_fox"}
	sess := l.session(t)
	var said []string
	logf := func(f string, a ...any) { said = append(said, fmt.Sprintf(f, a...)) }
	go func() {
		time.Sleep(50 * time.Millisecond)
		// The leader is gone (deleted, or silent an hour).
		l.set("")
	}()
	if err := waitToLead(context.Background(), sess, logf); err != nil {
		t.Fatal(err)
	}
	if asked, _ := l.counts(); asked < 3 {
		t.Errorf("asked %d times", asked)
	}
	// Who leads, and why it waits, said once, not at every ask.
	if len(said) != 2 || !strings.Contains(said[0], "swift_gentle_fox leads") ||
		!strings.Contains(said[0], "this site's auth API lets only the leader stream") || !strings.Contains(said[1], "leading") {
		t.Errorf("said %q", said)
	}

	// Stopped while waiting: no error to exit with.
	l.set("swift_gentle_fox")
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
	defer cancel()
	if err := waitToLead(ctx, sess, logf); !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("stopped: %v", err)
	}
}

// profileStream runs streamProfile with a camera that answers codes, one
// per run (the last one again after), and says how often it ran, and with
// which credentials last.
func profileStream(t *testing.T, ctx context.Context, sess *session.Session, logf func(string, ...any), codes ...int) (code, ran int, with presence.Credentials) {
	s, err := state.Load(filepath.Join(t.TempDir(), "state"))
	if err != nil {
		t.Fatal(err)
	}
	code = streamProfile(ctx, s, sess, logf, func(creds presence.Credentials) int {
		if creds.Token != "tok" || !creds.Premium() {
			t.Errorf("streaming with the credentials %+v", creds)
		}
		ran, with = ran+1, creds
		return codes[min(ran, len(codes))-1]
	})
	return code, ran, with
}

// A streamer streams whoever leads: it gets its credentials and runs the
// camera at once, without asking for the lease first.
func TestStreamsWithoutLeading(t *testing.T) {
	for _, leader := range []string{"swift_gentle_fox", "brave_little_lamp"} {
		l := &leaseServer{leader: leader, api: "new"}
		code, ran, with := profileStream(t, context.Background(), l.session(t), t.Logf, exitFree)
		asked, credentials := l.counts()
		if code != exitFree || ran != 1 || asked != 0 || credentials != 1 {
			t.Errorf("led by %s: exit %d after %d runs, the lease asked %d times, the credentials %d", leader, code, ran, asked, credentials)
		}
		if with.Leader != (leader == "brave_little_lamp") || with.StreamLeader == nil || with.StreamLeader.Device != leader {
			t.Errorf("led by %s: the credentials say %+v", leader, with)
		}
	}
}

// The older auth API's fallback: refused its credentials because another
// leads, the streamer records nothing, waits for the lead, then streams.
func TestWaitsThenStreamsWithAnOlderAuthAPI(t *testing.T) {
	fastLease(t)
	l := &leaseServer{leader: "swift_gentle_fox", api: "old"}
	sess := l.session(t)
	var said logged
	go func() {
		time.Sleep(50 * time.Millisecond)
		l.set("")
	}()
	code, ran, _ := profileStream(t, context.Background(), sess, said.logf, 0)
	asked, credentials := l.counts()
	if code != 0 || ran != 1 || asked < 3 || credentials != 2 {
		t.Errorf("exit %d after %d runs, the lease asked %d times, the credentials %d", code, ran, asked, credentials)
	}
	if said.count("this site's auth API lets only the leader stream") != 1 {
		t.Errorf("said %q", said.lines)
	}

	// Refused at a later renewal, another leading by then: the camera stops
	// and answers standby, as streamCamera does. The streamer waits for the
	// lead again, then streams again.
	l.set("swift_gentle_fox")
	before, refused := l.counts()
	stopped := make(chan struct{})
	go func() {
		// That leader is gone once the lease was asked twice more.
		for asked, _ := l.counts(); asked < before+2; asked, _ = l.counts() {
			select {
			case <-stopped:
				return
			case <-time.After(time.Millisecond):
			}
		}
		l.set("")
	}()
	s, err := state.Load(filepath.Join(t.TempDir(), "state"))
	if err != nil {
		t.Fatal(err)
	}
	ran = 0
	code = streamProfile(context.Background(), s, sess, said.logf, func(presence.Credentials) int {
		if ran++; ran > 1 {
			return exitFree
		}
		// A renewal while it streams.
		if err := sess.Register(context.Background()); !session.Standby(err) {
			t.Errorf("the renewal while another leads: %v", err)
		}
		return standby
	})
	close(stopped)
	asked, credentials = l.counts()
	if code != exitFree || ran != 2 || asked < before+3 || credentials <= refused {
		t.Errorf("exit %d after %d runs, the lease asked %d times more, the credentials %d", code, ran, asked-before, credentials-refused)
	}
	if said.count("this site's auth API lets only the leader stream") != 2 {
		t.Errorf("said %q", said.lines)
	}
}

// A lease that says this streamer leads while the credentials say another
// does must not make it ask again and again at once.
func TestTheFallbackNeverSpins(t *testing.T) {
	was := standbyPause
	standbyPause = 20 * time.Millisecond
	t.Cleanup(func() { standbyPause = was })
	l := &leaseServer{leader: "brave_little_lamp", api: "refuse"}
	sess := l.session(t)
	var said logged
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	start := time.Now()
	var code, ran int
	done := make(chan struct{})
	go func() {
		defer close(done)
		code, ran, _ = profileStream(t, ctx, sess, said.logf)
	}()
	// The first ask, the one after the lease, then one after each pause: 20
	// ms, 40 ms (twice as long each time).
	for {
		if _, credentials := l.counts(); credentials >= 4 {
			break
		}
		if time.Since(start) > 10*time.Second {
			t.Fatal("the credentials aren't asked again")
		}
		time.Sleep(time.Millisecond)
	}
	if took := time.Since(start); took < 60*time.Millisecond {
		t.Errorf("4 asks in %s", took)
	}
	if said.count("asking again in 20ms") != 1 || said.count("asking again in 40ms") != 1 {
		t.Errorf("said %q", said.lines)
	}
	// Stopped while it waits: no failure.
	cancel()
	<-done
	if code != 0 || ran != 0 {
		t.Errorf("exit %d after %d runs", code, ran)
	}
}

// What setup says at the end.
func TestReadyText(t *testing.T) {
	other := presence.Credentials{StreamLeader: &presence.Leader{Device: "swift_gentle_fox"}}
	own := presence.Credentials{StreamLeader: &presence.Leader{Device: "brave_little_lamp"}, Leader: true}
	// An older auth API answers only the leader, and no "leader".
	older := presence.Credentials{StreamLeader: &presence.Leader{Device: "brave_little_lamp"}}
	for _, c := range []struct {
		creds   presence.Credentials
		waiting error
		want    string
	}{
		{own, nil, "Ready: device brave_little_lamp streams to profile calm_quiet_otter.\n"},
		{older, nil, "Ready: device brave_little_lamp streams to profile calm_quiet_otter.\n"},
		{presence.Credentials{}, nil, "Ready: device brave_little_lamp streams to profile calm_quiet_otter.\n"},
		{other, nil, "Ready: device brave_little_lamp streams to profile calm_quiet_otter. Another streamer, swift_gentle_fox, leads the profile's streamers: that one collects the profile's Blink, GoPro, Reolink and USB cameras.\n"},
		{presence.Credentials{}, presence.NotLeaderError{Leader: &presence.Leader{Device: "swift_gentle_fox"}},
			"Ready: device brave_little_lamp of profile calm_quiet_otter waits: another streamer, swift_gentle_fox, leads this profile, and this site's auth API lets only the leading streamer stream. It streams once it leads (when that one is gone for an hour, or deleted in the app).\n"},
	} {
		got := readyText("brave_little_lamp", "calm_quiet_otter", otherLeader(c.creds, "brave_little_lamp"), c.waiting)
		if got != c.want {
			t.Errorf("ready: %q, want %q", got, c.want)
		}
	}
}
