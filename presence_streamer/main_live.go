package main

import (
	"context"
	"encoding/base64"

	"github.com/prodbytes/presence/presence_streamer/internal/livesync"
	"github.com/prodbytes/presence/presence_streamer/internal/session"
	"github.com/prodbytes/presence/presence_streamer/internal/sigv4"
)

// liveSync is the streamer's live sync (specs/streamer.md, "Live sync") for
// the profile's identity, or nil when it's off: no IoT endpoint, or a
// setting that's wrong (logged). Off, events reach the profile's devices
// from the bucket, as before; nothing else changes.
func liveSync(o *options, deviceID, identityID string, key []byte, sess *session.Session, logf func(string, ...any)) *livesync.Live {
	if o.iotEndpoint == "" || o.iotEndpoint == "off" {
		logf("live sync: off (no IoT endpoint; PRESENCE_STREAMER_IOT_ENDPOINT sets one)")
		return nil
	}
	live, err := livesync.New(livesync.Config{
		Endpoint: o.iotEndpoint, Stage: liveStage, IdentityID: identityID, DeviceID: deviceID,
		MediaKey: base64.StdEncoding.EncodeToString(key),
		// The session's credentials, renewed 5 minutes before they expire:
		// the connection renews 2 minutes before, with the new ones.
		Credentials: func(ctx context.Context) (sigv4.Credentials, error) {
			aws, err := sess.AWS(ctx)
			return sigv4.Credentials{AccessKeyID: aws.AccessKeyID, SecretKey: aws.SecretKey,
				SessionToken: aws.SessionToken, Expiration: aws.Expiration}, err
		},
		Logf: logf,
	})
	if err != nil {
		logf("live sync: off: %v", err)
		return nil
	}
	logf("live sync: %s, stage %s", o.iotEndpoint, liveStage)
	return live
}

// liveStage is live sync's stage, the topics' `presence/<stage>/…`, as the
// auth API's IoT policy allows: prod, the only stage.
const liveStage = "prod"
