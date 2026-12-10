package main

import (
	"context"
	"sync"
	"time"

	"github.com/prodbytes/presence/presence_streamer/internal/gopro"
	"github.com/prodbytes/presence/presence_streamer/internal/netcam"
	"github.com/prodbytes/presence/presence_streamer/internal/presence"
	"github.com/prodbytes/presence/presence_streamer/internal/rclone"
	"github.com/prodbytes/presence/presence_streamer/internal/reolink"
	"github.com/prodbytes/presence/presence_streamer/internal/session"
	"github.com/prodbytes/presence/presence_streamer/internal/stream"
)

// Every streamer of a profile streams its own camera. One of them, the
// leader (the auth API says which, specs/streamer-leader.md), also collects
// the videos of the cameras that can't stream by themselves: Blink's,
// GoPro's, Reolink's and USB ones. It collects in terms: one starts when
// the lease says it leads, and stops when it says another does.

// collector starts one kind of camera's collecting for a term: its managers
// and pipelines are made anew, on the term's ctx and counted by its wg. It
// returns its cameras' device IDs and run, which starts its loop (both nil
// when the kind is off).
type collector func(ctx context.Context, wg *sync.WaitGroup) (cameras func() []string, run func())

// collectors are the kinds of cameras this streamer collects from while it
// leads, as its flags say. cancel stops the whole streamer, for a fatal
// error (a free profile, a refused key): not only the term.
func collectors(o *options, deviceID string, key []byte, sess *session.Session, folder *rclone.Folder,
	base *stream.Streamer, cancel context.CancelCauseFunc, logf func(string, ...any)) []collector {
	kinds := []collector{func(ctx context.Context, wg *sync.WaitGroup) (func() []string, func()) {
		return startBlink(ctx, o, deviceID, key, sess, folder, base, wg, cancel, logf)
	}}
	for _, n := range []struct {
		on    string
		kind  netcam.Kind
		os    string
		every time.Duration
	}{
		{o.gopro, gopro.Kind{Full: o.goproVideo == "full"}, "GoPro", o.goproEvery},
		{o.reolink, reolink.Kind{Full: o.reolinkVideo == "full"}, "Reolink", o.reolinkEvery},
	} {
		if n.on == "off" {
			continue
		}
		kinds = append(kinds, func(ctx context.Context, wg *sync.WaitGroup) (func() []string, func()) {
			return startNetcam(ctx, n.kind, n.os, n.every, o, deviceID, key, sess, folder, base, wg, cancel, logf)
		})
	}
	if o.usbcam != "off" {
		kinds = append(kinds, func(ctx context.Context, wg *sync.WaitGroup) (func() []string, func()) {
			return startUSBCams(ctx, o, deviceID, key, sess, folder, base, wg, cancel, logf)
		})
	}
	return kinds
}

// startTerm starts a term of collecting: every kind anew, on a context and
// a WaitGroup of the term's own, so that stopping it leaves the streamer's
// own recording and uploads alone. setCameras takes the term's cameras'
// device IDs, which join the profile's devices at each renewal
// ([session.Session.SetCameras]).
//
// stop ends the term and returns only once everything it started has
// ended, then takes the cameras back (setCameras(nil)). The next term must
// start after that: two would run two pipelines on one camera's spool, and
// two managers on one state file.
func startTerm(ctx context.Context, kinds []collector, setCameras func(func() []string)) (stop func()) {
	ctx, end := context.WithCancel(ctx)
	wg := &sync.WaitGroup{}
	var cameras []func() []string
	var runs []func()
	for _, start := range kinds {
		// Each already runs the pipelines of the cameras known from before.
		if devices, run := start(ctx, wg); run != nil {
			cameras, runs = append(cameras, devices), append(runs, run)
		}
	}
	setCameras(func() []string {
		var out []string
		for _, devices := range cameras {
			out = append(out, devices()...)
		}
		return out
	})
	for _, run := range runs {
		run()
	}
	return func() {
		end()
		// As long as what's under way takes (a search isn't cut short: the
		// detector is the streamer's own pipeline's too).
		wg.Wait()
		setCameras(nil)
	}
}

// now is the time, as collect reads it: a test moves it on to where a lease
// lapses, an hour that can't be waited for.
var now = time.Now

// collect asks for the leadership of the profile's streamers, at once and
// then every [leaseEvery], for as long as ctx lasts, and collects while the
// streamer has it: start starts a term of collecting ([startTerm]) when the
// lease says it leads, and the term is stopped when the lease says another
// does, or couldn't be renewed for as long as a leader may be silent (less
// one ask: another may lead by then, and two must not collect at once).
//
// Neither ends the streamer, which goes on streaming its own camera: only a
// fatal error does (cancel, with it), such as a refused key or a free
// profile. Terms start and stop only here, one after the other; the one
// under way is stopped, and waited for, before it returns.
//
// camera says whether the streamer has a camera of its own: without one it
// records nothing, so what's logged mustn't say that it streams.
func collect(ctx context.Context, lease func(context.Context) (presence.Lease, error),
	start func(context.Context) (stop func()), cancel context.CancelCauseFunc, camera bool, logf func(string, ...any)) {
	// What this streamer does while another collects, and once it stops
	// collecting itself.
	streams, goesOn := "this one streams its own camera", "this one keeps streaming its own camera"
	if !camera {
		streams, goesOn = "this one has no camera of its own and stays idle until it leads", "this one has no camera of its own and stays idle until it leads again"
	}
	// The term under way's; nil while it isn't collecting.
	var stop func()
	defer func() {
		if stop != nil {
			stop()
		}
	}()
	renewed, silence := now(), time.Hour
	// Who leads is said once, not at every ask.
	said := ""
	for pause := 5 * time.Second; ; {
		l, err := lease(ctx)
		wait := leaseEvery
		switch {
		case ctx.Err() != nil:
			return
		case err == nil && l.Leader:
			renewed, pause, said = now(), 5*time.Second, ""
			if l.SilenceMs > 0 {
				silence = time.Duration(l.SilenceMs) * time.Millisecond
			}
			if stop == nil {
				logf("leading the profile's streamers: collecting from its %s", collected)
				stop = start(ctx)
			}
		case err == nil:
			pause = 5 * time.Second
			leader := "another streamer"
			if l.StreamLeader != nil {
				leader = l.StreamLeader.Device
			}
			switch {
			case stop != nil:
				logf("%s leads the profile's streamers now and collects from its %s: stopped collecting here; %s", leader, collected, goesOn)
				stop()
				stop = nil
			case leader != said:
				logf("%s leads the profile's streamers and collects from its %s; %s", leader, collected, streams)
			}
			said = leader
		case session.Fatal(err) && !session.Standby(err):
			cancel(err)
			return
		default:
			wait, pause = min(pause, leaseEvery), min(2*pause, leaseEvery)
			logf("asking for the lead: %v; trying again in %s", err, wait)
			if lapsed := now().Sub(renewed); stop != nil && lapsed >= silence-leaseEvery {
				logf("the lead couldn't be renewed for %s, and another streamer may lead by now: stopped collecting from the profile's %s; %s",
					lapsed.Round(time.Second), collected, goesOn)
				stop()
				stop = nil
			}
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(wait):
		}
	}
}
