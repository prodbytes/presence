# Device grabs

The Profile tab's device list ([Sign-in](sign-in.md), `ProfileDevices` in
[account_sheet.dart](../presence_app/lib/auth/account_sheet.dart)) can ask
a device for a **grab**: a fresh clip, taken now. When it's here, the
device's row links to it in the events view.

## One device

Every device that can take a grab has a **grab button**
(`add_a_photo_outlined`, tooltip "Ask <device ID> for a grab") in its
row, before the eye:

- **This device** takes a clip on its open camera, as its Clip button
  does (trigger `manual`).
- **Another device** is sent a [Capture all](camera.md#capture-all)
  request that names it (`AppEvent.captureAll(target:)`, the record's
  `target`; `CameraRig.askDevice`). It travels like any Capture all
  request (cloud sync, and live sync within a second), but **only the
  named device answers**, with a clip of trigger `all`; the others leave
  it. The named device answers even within 10 s of its last Capture all
  clip (someone asked for this one), once per request, and not a request
  older than 5 minutes. The request is a system event titled "Grab
  requested", its detail the device asked.

## Every device

Above the list, beside the device count, a **grab-all button**
(`grid_view`, tooltip "Ask every device for a grab") asks every device
that can take a grab, at once, as Clip in the Camera tab's All grid does:
one Capture all request for the others (`CameraRig.askAll`, pressed) and
this device's clip (trigger `all`). The others aren't asked again within
5 s of the last request. It's off while every one of them is awaited.

## Waiting, and the link

`DeviceGrabs` ([device_grab.dart](../presence_app/lib/device_grab.dart)),
kept by the home screen so it survives switching tabs, follows each
asked device (the latest ask per device; not kept across a restart):

- **Asking:** a spinner takes the grab button's place (tooltip "Waiting
  for the grab…").
- **Done:** once the device's clip is in the event log, a link shows
  under the device, **"Grab taken · open in Events"**. A tap opens the
  Monitoring tab with that event scrolled to and outlined, clearing
  whatever filter hid it (`EventFilters.focus`). The grab button is back,
  to ask again. The clip is one the log didn't have when asked: this
  device's, any new clip of its own; another's, a Capture all clip
  within 5 minutes of the request either way (clocks differ). Asked by
  the grab-all button, a device that took a Capture all clip within the
  **10 s** before the request takes no other (that one is fresh enough;
  [Capture all](camera.md#capture-all)), so that clip is its answer, at
  once.
- **No answer:** after **90 s** without one, "No answer to the grab"
  shows under the device and the button is back. A clip arriving later
  still turns it into the link.

## Which devices

- Not a camera a streamer fetches clips from (Blink, GoPro, Reolink, a
  USB camera): it only has what the camera recorded.
- Not a [streamer](streamer.md) (a device whose `os` is `Linux`, as the
  camera settings tell streamers): it has no live sync and doesn't read
  requests. A streamer that hasn't sent an event yet (no `os` known)
  still has the button.
- Not a device whose events are hidden here (its eye is off, or it's
  past the plan's limit): its grab wouldn't show.
- Other devices only with cloud sync, which carries the request; this
  device always. Only with access (the list's other buttons too).

## Tests

`device_grab_test.dart`: only the named device answers a request for one
device, right after a Capture all clip too, once, and not an old one; the
request survives storage with its target and title; the rig publishes it;
`DeviceGrabs` goes from asking to done with the device's Capture all
clip (not another device's, a motion clip, an old clip or one the log
had), takes a Capture all clip from the 10 s before everyone's request
as the answer (not an older one, nor for a request for that device
alone), takes any new clip for this device, and is unanswered after the
wait, then done by a late clip; the list shows the grab button on the
devices that can take one (not a fetched camera or a streamer), the
grab-all button with those devices (off
while all are awaited), the spinner, the link (its tap opens the event)
and "No answer"; in the app, this device's grab button, and the grab-all
button, take a clip and the link opens it outlined in Events.

## Known limitations

- A device that's off, offline, signed out, or without an open camera
  never answers: "No answer" after 90 s.
- A streamer listed before its first event (its `os` unknown) has a grab
  button, and never answers it.
- Devices running a version older than this one don't know `target`:
  each takes a clip for a request meant for one device.
