package presence.auth;

import com.amazonaws.services.lambda.runtime.events.APIGatewayV2HTTPEvent;
import org.junit.jupiter.api.Test;
import software.amazon.awssdk.awscore.exception.AwsErrorDetails;
import software.amazon.awssdk.services.cognitoidentity.model.CognitoIdentityException;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ProfileTest {

    private static final Instant NOW = Instant.parse("2026-10-04T12:00:00Z");

    private static final String GOOGLE = "https://accounts.google.com";

    /** The profiles and subjects tables, link codes, and what Cognito and S3 hold. */
    private final MemoryProfiles store = new MemoryProfiles();
    private final Map<String, ProfileHandler.LinkCode> codes = new HashMap<>();
    /** "tok-<owner sub>" -> the identity Cognito makes for that owner's profile (newIdentity). */
    private final Map<String, String> googleIdentities = new HashMap<>();
    /** Identity -> the developer identifier (profile) linked to it. */
    private final Map<String, String> linked = new HashMap<>();
    private final Set<String> foldersWithData = new HashSet<>();
    private final List<String> tokensIssued = new ArrayList<>();
    /** The tier each credentials token was tagged with, in order. */
    private final List<String> tiers = new ArrayList<>();
    /** Whether each token issued was tagged admin. */
    private final List<Boolean> admins = new ArrayList<>();
    /** Identities the live-sync IoT policy was attached to, in order. */
    private final List<String> liveSyncAllowed = new ArrayList<>();
    private Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);
    private int ids;
    /** When set, Cognito fails every token request with it. */
    private RuntimeException cognitoFails;

    private final ProfileHandler.Backend backend = new ProfileHandler.Backend() {
        @Override
        public void saveCode(String hash, ProfileHandler.LinkCode code) {
            codes.put(hash, code);
        }

        @Override
        public Optional<ProfileHandler.LinkCode> peekCode(String hash, Instant now) {
            var code = codes.get(hash);
            return code == null || !code.expiresAt().isAfter(now) ? Optional.empty() : Optional.of(code);
        }

        @Override
        public Optional<ProfileHandler.LinkCode> takeCode(String hash, Instant now) {
            var code = codes.remove(hash);
            return code == null || !code.expiresAt().isAfter(now) ? Optional.empty() : Optional.of(code);
        }

        @Override
        public String newIdentity(String profileId) {
            if (cognitoFails != null) {
                throw cognitoFails;
            }
            // The identity made for the profile: the one a test named for its
            // owner ("tok-<sub>"), or a new one. Made linked to the profile.
            var owner = store.profile(profileId).ownerSubject();
            var identity = googleIdentities.computeIfAbsent("tok-" + owner.substring(owner.indexOf('#') + 1),
                    t -> "us-east-1:new-" + googleIdentities.size());
            assertNull(linked.putIfAbsent(identity, profileId) == null ? null : linked.get(identity).equals(profileId)
                    ? null : "identity " + identity + " relinked");
            return identity;
        }

        @Override
        public String openIdToken(String identityId, String profileId) {
            if (cognitoFails != null) {
                throw cognitoFails;
            }
            // As Cognito: a developer identifier belongs to one identity.
            linked.putIfAbsent(identityId, profileId);
            assertEquals(profileId, linked.get(identityId), "identity " + identityId + " relinked");
            tokensIssued.add(identityId + "|" + profileId);
            return "token-for-" + identityId;
        }

        @Override
        public String openIdToken(String identityId, String profileId, String tier) {
            var token = openIdToken(identityId, profileId);
            tiers.add(tier);
            return token;
        }

        @Override
        public String openIdToken(String identityId, String profileId, String tier, boolean admin) {
            admins.add(admin);
            return openIdToken(identityId, profileId, tier);
        }

        @Override
        public boolean folderEmpty(String identityId) {
            return !foldersWithData.contains(identityId);
        }

        @Override
        public void allowLiveSync(String identityId) {
            liveSyncAllowed.add(identityId);
        }

        @Override
        public void saveStreamKey(String profileId, String deviceId, ProfileHandler.StreamKey key) {
            streamKeys.put(profileId + "/" + deviceId, key);
        }

        @Override
        public Optional<ProfileHandler.StreamKey> streamKey(String profileId, String deviceId) {
            return Optional.ofNullable(streamKeys.get(profileId + "/" + deviceId));
        }

        @Override
        public void deleteStreamKey(String profileId, String deviceId) {
            streamKeys.remove(profileId + "/" + deviceId);
        }

        @Override
        public ProfileHandler.FolderDeletion deleteFolder(String identityId, Instant deadline) {
            // One page of up to 1000 a call while pagesPerCall allows.
            var left = folderObjects.getOrDefault(identityId, 0);
            var deleted = 0;
            for (var page = 0; page < pagesPerCall && left > 0; page++) {
                var n = Math.min(1000, left);
                left -= n;
                deleted += n;
            }
            folderObjects.put(identityId, left);
            if (left == 0) {
                foldersWithData.remove(identityId);
            }
            return new ProfileHandler.FolderDeletion(deleted, left == 0);
        }

        @Override
        public boolean deleteIdentity(String identityId) {
            deletedIdentities.add(identityId);
            liveSyncAllowed.remove(identityId);
            return true;
        }

        @Override
        public int deleteFeedback(String identityId, String email) {
            var conversation = feedback.getOrDefault(identityId, new ArrayList<>());
            var before = conversation.size();
            conversation.removeIf(from -> email == null || from.equals(email));
            return before - conversation.size();
        }

        @Override
        public int deleteRecognition(String profileId) {
            var labels = recognition.remove(profileId);
            return labels == null ? 0 : labels;
        }

        @Override
        public int deleteStreamKeys(String profileId) {
            var before = streamKeys.size();
            streamKeys.keySet().removeIf(k -> k.startsWith(profileId + "/"));
            return before - streamKeys.size();
        }

        @Override
        public int deleteLinkCodes(String profileId) {
            var before = codes.size();
            codes.values().removeIf(c -> c.profileId().equals(profileId));
            return before - codes.size();
        }

        @Override
        public int countEvents(String identityId, int max) {
            return Math.min(max, folderEvents.getOrDefault(identityId, 0));
        }

        @Override
        public ProfileHandler.FolderDeletion moveFolder(String from, String to, Instant deadline) {
            // One page of up to 1000 a call while pagesPerCall allows, as deleteFolder.
            var left = folderObjects.getOrDefault(from, 0);
            var moved = 0;
            for (var page = 0; page < pagesPerCall && left > 0; page++) {
                var n = Math.min(1000, left);
                left -= n;
                moved += n;
            }
            folderObjects.put(from, left);
            folderObjects.merge(to, moved, Integer::sum);
            if (moved > 0) {
                foldersWithData.add(to);
            }
            if (left == 0) {
                foldersWithData.remove(from);
            }
            return new ProfileHandler.FolderDeletion(moved, left == 0);
        }

        @Override
        public int moveFeedback(String from, String to) {
            var messages = feedback.remove(from);
            if (messages == null) {
                return 0;
            }
            feedback.computeIfAbsent(to, k -> new ArrayList<>()).addAll(messages);
            return messages.size();
        }

        @Override
        public int moveRecognition(String from, String to, long labeledAt) {
            var labels = recognition.remove(from);
            if (labels == null) {
                return 0;
            }
            recognition.merge(to, labels, Integer::sum);
            relabeledAt = labeledAt;
            return labels;
        }
    };

    /** Identity -> how many event records its folder holds. */
    private final Map<String, Integer> folderEvents = new HashMap<>();
    /** The time moved recognition labels were given. */
    private long relabeledAt;

    /** Identity -> how many objects its folder holds. */
    private final Map<String, Integer> folderObjects = new HashMap<>();
    /** How many 1000-object pages one deletion request gets through before its time is up. */
    private int pagesPerCall = Integer.MAX_VALUE;
    /** Identities deleted from the pool. */
    private final List<String> deletedIdentities = new ArrayList<>();
    /** Identity -> its Feedback conversation, each message by the email that sent it. */
    private final Map<String, List<String>> feedback = new HashMap<>();
    /** Profile -> how many recognition items (labels and the model) it has. */
    private final Map<String, Integer> recognition = new HashMap<>();

    /** The stream keys table: "<profile>/<device>" -> the key's record. */
    private final Map<String, ProfileHandler.StreamKey> streamKeys = new HashMap<>();

    /** The streamer's call: no Google token, the stream key as the bearer. */
    private static APIGatewayV2HTTPEvent streamerCall(String key, String body) {
        var event = new APIGatewayV2HTTPEvent();
        event.setRequestContext(new APIGatewayV2HTTPEvent.RequestContext());
        event.setRouteKey(ProfileHandler.STREAM_CREDENTIALS);
        event.setHeaders(key == null ? Map.of() : Map.of("authorization", "Bearer " + key));
        event.setBody(body);
        return event;
    }

    /** The streamer's lease: its stream key as the bearer, like {@link #streamerCall}. */
    private static APIGatewayV2HTTPEvent leaseCall(String key, String body) {
        var event = streamerCall(key, body);
        event.setRouteKey(ProfileHandler.STREAM_LEASE);
        return event;
    }

    /** {@code call} as a streamer with {@code memory}: {@code X-Presence-Memory}, as API Gateway passes it. */
    private static APIGatewayV2HTTPEvent withMemory(APIGatewayV2HTTPEvent call, String memory) {
        var headers = new HashMap<String, String>(call.getHeaders() == null ? Map.of() : call.getHeaders());
        headers.put("x-presence-memory", memory);
        call.setHeaders(headers);
        return call;
    }

    /**
     * A member makes a stream key for {@code device} of their profile while
     * premium (streamers are Premium's); the key. Their roles are as before
     * after.
     */
    private String streamKeyFor(String sub, String email, String device) {
        var held = rbacr.get(email);
        if (held == null || !(held.contains("premium") || held.contains("pro") || held.contains("admin"))) {
            rbacr.put(email, Set.of("premium"));
        }
        var response = profiles.handleRequest(call("POST /api/auth/profile/stream-key", sub, email, device), null);
        if (held == null) {
            rbacr.remove(email);
        } else {
            rbacr.put(email, held);
        }
        assertEquals(200, response.getStatusCode(), response.getBody());
        var m = java.util.regex.Pattern.compile("\\\"key\\\":\\\"(psk_[A-Za-z0-9_-]{43})\\\"").matcher(response.getBody());
        assertTrue(m.find(), response.getBody());
        return m.group(1);
    }

    @Test
    void aStreamKeyGetsItsDeviceThePremiumProfilesCredentialsWithoutGoogle() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var key = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        // Only its hash is kept, with who made it.
        var stored = streamKeys.get("profile_1/calm_quiet_otter");
        assertEquals(ProfileHandler.hash(key), stored.hash());
        assertEquals("julio@nu01.com", stored.createdBy());
        assertEquals("work", stored.subject());

        var response = profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null);

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertEquals("{\"identityId\":\"us-east-1:work\",\"token\":\"token-for-us-east-1:work\","
                + "\"deviceLimit\":25,\"devices\":[\"calm_quiet_otter\"],\"tier\":\"premium\","
                + "\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":" + NOW.toEpochMilli() + "},"
                + "\"leader\":true,\"userId\":\"work\"}", response.getBody());
        assertEquals("premium", tiers.getLast());
        assertEquals(false, admins.getLast());
    }

    @Test
    void aStreamersBlinkCamerasJoinTheProfilesDevicesUnderItsKey() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var key = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");

        var response = profiles.handleRequest(
                streamerCall(key, "profile_1 calm_quiet_otter brave_little_lamp swift_gentle_fox"), null);

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertTrue(response.getBody().contains(
                "\"devices\":[\"calm_quiet_otter\",\"brave_little_lamp\",\"swift_gentle_fox\"]"),
                response.getBody());
        // As many cameras as a streamer may have, their IDs as long as IDs
        // get: the body is read whole (the lease's too, which ignores them).
        var full = new StringBuilder("profile_1 calm_quiet_otter");
        for (var i = 0; i < ProfileHandler.MAX_STREAMED_DEVICES; i++) {
            full.append(" camera_").append("x".repeat(ProfileHandler.MAX_DEVICE_ID - 9)).append('_')
                    .append((char) ('a' + i));
        }
        assertEquals(200, profiles.handleRequest(streamerCall(key, full.toString()), null).getStatusCode());
        assertEquals(200, profiles.handleRequest(leaseCall(key, full.toString()), null).getStatusCode());
        // Bad camera IDs, or too many: refused, nothing added.
        assertEquals(400, profiles.handleRequest(
                streamerCall(key, "profile_1 calm_quiet_otter Not/A/Device"), null).getStatusCode());
        var many = new StringBuilder("profile_1 calm_quiet_otter");
        for (var i = 0; i <= ProfileHandler.MAX_STREAMED_DEVICES; i++) {
            many.append(" camera_number_").append((char) ('a' + i));
        }
        assertEquals(400, profiles.handleRequest(streamerCall(key, many.toString()), null).getStatusCode());
        // Its cameras don't make another device's key good.
        assertEquals(401, profiles.handleRequest(
                streamerCall(key, "profile_1 brave_little_lamp calm_quiet_otter"), null).getStatusCode());
    }

    @Test
    void streamersArePremiums() {
        googleIdentities.put("tok-work", "us-east-1:work");
        // A free member makes no stream key.
        var free = profiles.handleRequest(call("POST /api/auth/profile/stream-key", "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        assertEquals(403, free.getStatusCode(), free.getBody());
        assertTrue(streamKeys.isEmpty());
        // A key made while premium gets nothing once the owner is free: no free token.
        var key = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var issued = tokensIssued.size();
        var response = profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null);
        assertEquals(403, response.getStatusCode(), response.getBody());
        assertEquals(issued, tokensIssued.size());
        // Pro's streamers stream, with Premium's tag and Pro's devices.
        rbacr.put("julio@nu01.com", Set.of("pro"));
        var pro = profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null);
        assertEquals(200, pro.getStatusCode(), pro.getBody());
        assertTrue(pro.getBody().contains("\"deviceLimit\":50,"), pro.getBody());
        assertEquals("premium", tiers.getLast());
    }

    @Test
    void aStreamerPastThePlansLimitGetsNoCredentials() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        for (var i = 0; i < ProfileHandler.PREMIUM_DEVICES; i++) {
            profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                    "device_" + (char) ('a' + i) + "_lamp"), null);
        }
        var key = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var response = profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null);
        assertEquals(403, response.getStatusCode(), response.getBody());
        assertTrue(response.getBody().contains("\"reason\":\"deviceLimit\",\"deviceLimit\":25,"), response.getBody());
        // Deleting one of the first gives it a place.
        profiles.handleRequest(call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com",
                "device_a_lamp"), null);
        assertEquals(200, profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null)
                .getStatusCode());
    }

    @Test
    void aStreamKeyIsOnlyItsDevicesAndGoesWithIt() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var key = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var other = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        for (var refused : List.of(
                streamerCall(other, "profile_1 calm_quiet_otter"),
                streamerCall(key, "profile_1 brave_little_lamp"),
                streamerCall(key, "profile_2 calm_quiet_otter"),
                streamerCall("psk_" + "A".repeat(43), "profile_1 calm_quiet_otter"),
                streamerCall("not-a-key", "profile_1 calm_quiet_otter"),
                streamerCall(null, "profile_1 calm_quiet_otter"))) {
            assertEquals(401, profiles.handleRequest(refused, null).getStatusCode());
        }
        assertEquals(400, profiles.handleRequest(streamerCall(key, "profile_1"), null).getStatusCode());
        assertEquals(400, profiles.handleRequest(streamerCall(key, "profile_1 Not/A/Device"), null).getStatusCode());

        // A new key replaces the old one.
        var newer = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        assertEquals(401, profiles.handleRequest(streamerCall(key, "profile_1 calm_quiet_otter"), null).getStatusCode());
        assertEquals(200, profiles.handleRequest(streamerCall(newer, "profile_1 calm_quiet_otter"), null).getStatusCode());

        // Deleting the device revokes it.
        profiles.handleRequest(call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        assertEquals(401, profiles.handleRequest(streamerCall(newer, "profile_1 calm_quiet_otter"), null).getStatusCode());
    }

    @Test
    void everyStreamerGetsCredentialsAndOnlyOneLeads() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");

        // The first to ask leads.
        var leader = profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        assertEquals(200, leader.getStatusCode(), leader.getBody());
        assertTrue(leader.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":"
                + NOW.toEpochMilli() + "},\"leader\":true,"), leader.getBody());
        // The second doesn't lead, and streams all the same: the profile's
        // credentials, with who leads.
        var issued = tokensIssued.size();
        var allowed = liveSyncAllowed.size();
        var other = profiles.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, other.getStatusCode(), other.getBody());
        assertEquals("{\"identityId\":\"us-east-1:work\",\"token\":\"token-for-us-east-1:work\","
                + "\"deviceLimit\":25,\"devices\":[\"calm_quiet_otter\",\"brave_little_lamp\"],"
                + "\"tier\":\"premium\","
                + "\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":" + NOW.toEpochMilli() + "},"
                + "\"leader\":false,\"userId\":\"work\"}", other.getBody());
        assertEquals(issued + 1, tokensIssued.size());
        assertEquals("premium", tiers.getLast());
        assertEquals(false, admins.getLast());
        assertEquals(allowed + 1, liveSyncAllowed.size());
        // It's a device of the profile, and the first still leads.
        assertTrue(store.devices("profile_1").contains("brave_little_lamp"));
        assertEquals("calm_quiet_otter", store.leader("profile_1").device());

        // The lease says the same, to each.
        var lease = profiles.handleRequest(leaseCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, lease.getStatusCode(), lease.getBody());
        assertEquals("{\"leader\":false,\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":"
                + NOW.toEpochMilli() + "},\"silenceMs\":3600000}", lease.getBody());
        var leading = profiles.handleRequest(leaseCall(first, "profile_1 calm_quiet_otter"), null);
        assertTrue(leading.getBody().startsWith("{\"leader\":true,"), leading.getBody());

        // The phones' credentials name the leader, for the device list.
        var phone = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "swift_gentle_fox"), null);
        assertEquals(200, phone.getStatusCode(), phone.getBody());
        assertTrue(phone.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\","),
                phone.getBody());
        // Phones never lead: their answer doesn't say whether they do.
        assertFalse(phone.getBody().contains("\"leader\""), phone.getBody());
        assertEquals("calm_quiet_otter", store.leader("profile_1").device());
        // A lease takes the stream key, as the credentials do.
        assertEquals(401, profiles.handleRequest(leaseCall(first, "profile_1 brave_little_lamp"), null)
                .getStatusCode());
    }

    @Test
    void aStreamerThatDoesntLeadGetsCredentialsAndThePhonesAnswerHasNoLeaderField() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);

        // Later, so the leader's time is its own claim's, not this request's.
        clock = Clock.fixed(NOW.plusSeconds(600), ZoneOffset.UTC);
        var later = handler(true);
        var other = later.handleRequest(streamerCall(second, "profile_1 brave_little_lamp swift_gentle_fox"),
                null);
        assertEquals(200, other.getStatusCode(), other.getBody());
        assertTrue(other.getBody().contains("\"token\":\"token-for-us-east-1:work\","), other.getBody());
        assertTrue(other.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":"
                + NOW.toEpochMilli() + "},\"leader\":false,\"userId\":\"work\"}"), other.getBody());
        // The cameras it names join the profile's devices, leading or not.
        assertTrue(other.getBody().contains(
                "\"devices\":[\"calm_quiet_otter\",\"brave_little_lamp\",\"swift_gentle_fox\"]"),
                other.getBody());
        // Asking didn't renew the leader's lease for it, or take its place.
        assertEquals(new Profiles.Leader("calm_quiet_otter", NOW, 0), store.leader("profile_1"));

        // The phones' route says who leads, and nothing about leading itself.
        var phone = later.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "bright_tiny_wren"), null);
        assertEquals(200, phone.getStatusCode(), phone.getBody());
        assertTrue(phone.getBody().contains("\"token\":"), phone.getBody());
        assertTrue(phone.getBody().endsWith(",\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":"
                + NOW.toEpochMilli() + "}}"), phone.getBody());
        assertFalse(phone.getBody().contains("\"leader\""), phone.getBody());
        // Neither does it without a leader at all.
        later.handleRequest(call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        phone = later.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "bright_tiny_wren"), null);
        assertEquals(200, phone.getStatusCode(), phone.getBody());
        assertFalse(phone.getBody().toLowerCase().contains("leader"), phone.getBody());
    }

    @Test
    void aLeaderSilentForAnHourIsReplaced() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        profiles.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);

        // Silent for an hour, it still leads.
        clock = Clock.fixed(NOW.plus(ProfileHandler.LEADER_SILENCE), ZoneOffset.UTC);
        var later = handler(true);
        assertTrue(later.handleRequest(leaseCall(second, "profile_1 brave_little_lamp"), null).getBody()
                .startsWith("{\"leader\":false,"));
        var still = later.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, still.getStatusCode(), still.getBody());
        assertTrue(still.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\",\"seenAt\":"
                + NOW.toEpochMilli() + "},\"leader\":false,"), still.getBody());
        // Longer: the other streamer takes its place.
        clock = Clock.fixed(NOW.plus(ProfileHandler.LEADER_SILENCE).plusSeconds(1), ZoneOffset.UTC);
        later = handler(true);
        var takeover = later.handleRequest(leaseCall(second, "profile_1 brave_little_lamp"), null);
        assertTrue(takeover.getBody().startsWith("{\"leader\":true,"), takeover.getBody());
        var taker = later.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, taker.getStatusCode(), taker.getBody());
        assertTrue(taker.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\",\"seenAt\":"
                + clock.millis() + "},\"leader\":true,"), taker.getBody());
        // The old leader, back, streams and no longer leads.
        var issued = tokensIssued.size();
        var former = later.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        assertEquals(200, former.getStatusCode(), former.getBody());
        assertTrue(former.getBody().contains("\"token\":\"token-for-us-east-1:work\","), former.getBody());
        assertTrue(former.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\",\"seenAt\":"
                + clock.millis() + "},\"leader\":false,"), former.getBody());
        assertEquals(issued + 1, tokensIssued.size());
        assertTrue(later.handleRequest(leaseCall(first, "profile_1 calm_quiet_otter"), null).getBody()
                .startsWith("{\"leader\":false,"));
    }

    @Test
    void aSilentLeadersPlaceIsTakenByTheCredentialsRequestToo() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);

        // Asking for credentials claims the lead as the lease does.
        clock = Clock.fixed(NOW.plus(ProfileHandler.LEADER_SILENCE).plusSeconds(1), ZoneOffset.UTC);
        var later = handler(true);
        var taker = later.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, taker.getStatusCode(), taker.getBody());
        assertTrue(taker.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\",\"seenAt\":"
                + clock.millis() + "},\"leader\":true,"), taker.getBody());
        var former = later.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        assertEquals(200, former.getStatusCode(), former.getBody());
        assertTrue(former.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\","),
                former.getBody());
        assertTrue(former.getBody().contains(",\"leader\":false,"), former.getBody());
    }

    @Test
    void theStreamerWithMoreMemoryLeads() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var small = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var big = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        var alike = streamKeyFor("work", "julio@nu01.com", "swift_gentle_fox");
        var old = streamKeyFor("work", "julio@nu01.com", "quiet_little_owl");
        // An older streamer, saying no memory, leads first.
        var oldest = profiles.handleRequest(streamerCall(old, "profile_1 quiet_little_owl"), null);
        assertEquals(200, oldest.getStatusCode(), oldest.getBody());
        assertTrue(oldest.getBody().contains(",\"leader\":true,"), oldest.getBody());
        // Any streamer that says its memory takes its place.
        var smaller = profiles.handleRequest(withMemory(streamerCall(small, "profile_1 calm_quiet_otter"),
                "512000000"), null);
        assertEquals(200, smaller.getStatusCode(), smaller.getBody());
        assertTrue(smaller.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\","),
                smaller.getBody());
        assertTrue(smaller.getBody().contains(",\"leader\":true,"), smaller.getBody());
        assertTrue(profiles.handleRequest(leaseCall(old, "profile_1 quiet_little_owl"), null).getBody()
                .startsWith("{\"leader\":false,"));
        assertEquals(512_000_000L, store.leader("profile_1").memory());

        // More memory takes the lead; the smaller one, back, streams and
        // no longer leads.
        var takeover = profiles.handleRequest(withMemory(streamerCall(big, "profile_1 brave_little_lamp"),
                "4000000000"), null);
        assertEquals(200, takeover.getStatusCode(), takeover.getBody());
        assertTrue(takeover.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\","),
                takeover.getBody());
        assertTrue(takeover.getBody().contains(",\"leader\":true,"), takeover.getBody());
        var replaced = profiles.handleRequest(withMemory(leaseCall(small, "profile_1 calm_quiet_otter"),
                "512000000"), null);
        assertTrue(replaced.getBody().startsWith("{\"leader\":false,\"streamLeader\":{\"device\":"
                + "\"brave_little_lamp\","), replaced.getBody());
        var issued = tokensIssued.size();
        var former = profiles.handleRequest(withMemory(streamerCall(small, "profile_1 calm_quiet_otter"),
                "512000000"), null);
        assertEquals(200, former.getStatusCode(), former.getBody());
        assertTrue(former.getBody().contains("\"token\":\"token-for-us-east-1:work\","), former.getBody());
        assertTrue(former.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\","),
                former.getBody());
        assertTrue(former.getBody().contains(",\"leader\":false,"), former.getBody());
        assertEquals(issued + 1, tokensIssued.size());

        // As much memory keeps the leader: no taking turns.
        var same = profiles.handleRequest(withMemory(streamerCall(alike, "profile_1 swift_gentle_fox"),
                "4000000000"), null);
        assertEquals(200, same.getStatusCode(), same.getBody());
        assertTrue(same.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\","),
                same.getBody());
        assertTrue(same.getBody().contains(",\"leader\":false,"), same.getBody());
        assertEquals("brave_little_lamp", store.leader("profile_1").device());
        // Neither does saying none, or junk.
        for (var junk : List.of("", "lots", "-1", "9".repeat(17), Long.toString(Http.MAX_MEMORY + 1))) {
            assertTrue(profiles.handleRequest(withMemory(leaseCall(alike, "profile_1 swift_gentle_fox"), junk),
                    null).getBody().startsWith("{\"leader\":false,"), junk);
        }
        // The leader renews with its memory, and keeps the lead.
        assertTrue(profiles.handleRequest(withMemory(leaseCall(big, "profile_1 brave_little_lamp"),
                "4000000000"), null).getBody().startsWith("{\"leader\":true,"));
        assertEquals(4_000_000_000L, store.leader("profile_1").memory());

        // Signed in with Google, the same.
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", "bright_tiny_wren"),
                null);
        var google = profiles.handleRequest(withMemory(call(ProfileHandler.PROFILE_STREAM_LEASE, "work",
                "julio@nu01.com", "bright_tiny_wren"), "8000000000"), null);
        assertTrue(google.getBody().startsWith("{\"leader\":true,"), google.getBody());
    }

    @Test
    void aDeletedLeaderLeavesItsPlace() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        profiles.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);

        // Deleting a streamer that doesn't lead leaves the leader.
        var removed = profiles.handleRequest(call("POST /api/auth/profile/devices/remove", "work",
                "julio@nu01.com", "brave_little_lamp"), null);
        assertTrue(removed.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\","),
                removed.getBody());
        var third = streamKeyFor("work", "julio@nu01.com", "swift_gentle_fox");
        var other = profiles.handleRequest(streamerCall(third, "profile_1 swift_gentle_fox"), null);
        assertEquals(200, other.getStatusCode(), other.getBody());
        assertTrue(other.getBody().contains("\"token\":\"token-for-us-east-1:work\","), other.getBody());
        assertTrue(other.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\","),
                other.getBody());
        assertTrue(other.getBody().contains(",\"leader\":false,"), other.getBody());
        // Deleting the leader: the next to ask leads, at once.
        removed = profiles.handleRequest(call("POST /api/auth/profile/devices/remove", "work",
                "julio@nu01.com", "calm_quiet_otter"), null);
        assertFalse(removed.getBody().contains("streamLeader"), removed.getBody());
        assertTrue(profiles.handleRequest(leaseCall(third, "profile_1 swift_gentle_fox"), null).getBody()
                .startsWith("{\"leader\":true,"));
        var taker = profiles.handleRequest(streamerCall(third, "profile_1 swift_gentle_fox"), null);
        assertEquals(200, taker.getStatusCode(), taker.getBody());
        assertTrue(taker.getBody().contains("\"streamLeader\":{\"device\":\"swift_gentle_fox\","),
                taker.getBody());
        assertTrue(taker.getBody().contains(",\"leader\":true,"), taker.getBody());
        // The deleted leader's key went with it: it gets nothing, and doesn't lead again.
        assertEquals(401, profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null)
                .getStatusCode());
        assertEquals("swift_gentle_fox", store.leader("profile_1").device());
    }

    @Test
    void aDeletedLeadersPlaceIsTakenByTheCredentialsRequestToo() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        var second = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        profiles.handleRequest(streamerCall(first, "profile_1 calm_quiet_otter"), null);
        var other = profiles.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertTrue(other.getBody().contains(",\"leader\":false,"), other.getBody());

        profiles.handleRequest(call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        var taker = profiles.handleRequest(streamerCall(second, "profile_1 brave_little_lamp"), null);
        assertEquals(200, taker.getStatusCode(), taker.getBody());
        assertTrue(taker.getBody().contains("\"streamLeader\":{\"device\":\"brave_little_lamp\","),
                taker.getBody());
        assertTrue(taker.getBody().contains(",\"leader\":true,"), taker.getBody());
    }

    @Test
    void aStreamerSignedInWithGoogleLeasesWithItsSession() {
        rbacr.put("julio@nu01.com", Set.of("premium"));
        googleIdentities.put("tok-work", "us-east-1:work");
        // Not a device of the profile yet: it can't lead.
        var unknown = profiles.handleRequest(call(ProfileHandler.PROFILE_STREAM_LEASE, "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        assertEquals(403, unknown.getStatusCode(), unknown.getBody());
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", "calm_quiet_otter"),
                null);
        var lease = profiles.handleRequest(call(ProfileHandler.PROFILE_STREAM_LEASE, "work", "julio@nu01.com",
                "calm_quiet_otter"), null);
        assertEquals(200, lease.getStatusCode(), lease.getBody());
        assertTrue(lease.getBody().startsWith("{\"leader\":true,"), lease.getBody());
        // A keyed streamer then streams, and doesn't lead.
        var key = streamKeyFor("work", "julio@nu01.com", "brave_little_lamp");
        var keyed = profiles.handleRequest(streamerCall(key, "profile_1 brave_little_lamp"), null);
        assertEquals(200, keyed.getStatusCode(), keyed.getBody());
        assertTrue(keyed.getBody().contains("\"token\":\"token-for-us-east-1:work\","), keyed.getBody());
        assertTrue(keyed.getBody().contains("\"streamLeader\":{\"device\":\"calm_quiet_otter\","),
                keyed.getBody());
        assertTrue(keyed.getBody().contains(",\"leader\":false,"), keyed.getBody());
        // Free members lease nothing.
        rbacr.put("julio@nu01.com", Set.of("user"));
        assertEquals(403, profiles.handleRequest(call(ProfileHandler.PROFILE_STREAM_LEASE, "work",
                "julio@nu01.com", "calm_quiet_otter"), null).getStatusCode());
        assertEquals(400, profiles.handleRequest(call(ProfileHandler.PROFILE_STREAM_LEASE, "work",
                "julio@nu01.com", "Not/A/Device"), null).getStatusCode());
    }

    @Test
    void onlyMembersMakeStreamKeysForADevice() {
        var stranger = profiles.handleRequest(call("POST /api/auth/profile/stream-key", "x", "x@example.com",
                "calm_quiet_otter"), null);
        assertEquals(403, stranger.getStatusCode());
        var noDevice = profiles.handleRequest(call("POST /api/auth/profile/stream-key", "work", "julio@nu01.com",
                ""), null);
        assertEquals(400, noDevice.getStatusCode());
        assertTrue(streamKeys.isEmpty());
    }

    /** rbacr's roles in the presence system, by email: julio@ and ana@nu01.com are (free) members, others nothing. */
    private final Map<String, Set<String>> rbacr = new HashMap<>(Map.of(
            "julio@nu01.com", Set.of("free"), "ana@nu01.com", Set.of("free")));

    private final Roles roles = new Roles(e -> rbacr.getOrDefault(e, Set.of()));

    /** The subjects whose sign-ins a deletion ended (sessions, Apple tokens), in order. */
    private final List<String> signInsEnded = new ArrayList<>();
    /** Whether Apple can't be told (AccountSessions.end answers false). */
    private boolean appleUnreachable;

    private ProfileHandler handler(boolean configured) {
        var profiles = new Profiles(store, clock, () -> "profile_" + (++ids));
        return new ProfileHandler(roles, profiles, backend, configured, new SecureRandom(), null, subject -> {
            if (appleUnreachable) {
                return false;
            }
            signInsEnded.add(subject);
            return true;
        });
    }

    /** The profile {@code sub}'s subject is linked to. */
    private Profiles.Profile profileOf(String sub) {
        var id = store.links.get(GOOGLE + "#" + sub);
        return id == null ? null : store.profile(id);
    }

    private final ProfileHandler profiles = handler(true);

    @Test
    void anExistingUserKeepsTheFolderGoogleSignInGaveThem() {
        googleIdentities.put("tok-work", "us-east-1:work");
        foldersWithData.add("us-east-1:work");

        var response = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);

        assertEquals(200, response.getStatusCode());
        assertEquals("{\"identityId\":\"us-east-1:work\",\"token\":\"token-for-us-east-1:work\","
                + "\"deviceLimit\":10,\"devices\":[],\"tier\":\"free\"}", response.getBody());
        var profile = profileOf("work");
        assertEquals("profile_1", profile.id());
        assertEquals(GOOGLE + "#work", profile.ownerSubject());
        assertEquals("julio@nu01.com", profile.ownerEmail());
        assertEquals("us-east-1:work", profile.identityId());
        assertEquals("profile_1", linked.get("us-east-1:work"));
        // The next call reuses the profile and its identity.
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertEquals(1, store.profiles.size());
        assertEquals(List.of("us-east-1:work|profile_1", "us-east-1:work|profile_1"), tokensIssued);
        // Each time, the identity may use live sync (AttachPolicy is idempotent).
        assertEquals(List.of("us-east-1:work", "us-east-1:work"), liveSyncAllowed);
    }

    @Test
    void credentialsNameTheBucketWhenItsConfigured() {
        googleIdentities.put("tok-work", "us-east-1:work");
        var withBucket = new ProfileHandler(roles, new Profiles(store, clock, () -> "profile_" + (++ids)), backend,
                true, new SecureRandom(), "presence-user-data-123");
        var response = withBucket.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertTrue(response.getBody().endsWith(",\"tier\":\"free\",\"bucket\":\"presence-user-data-123\"}"),
                response.getBody());
    }

    @Test
    void credentialsListTheProfilesDevicesInTheOrderTheyCame() {
        googleIdentities.put("tok-work", "us-east-1:work");
        var first = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "first_quiet_gadget"), null);
        assertTrue(first.getBody().contains(",\"deviceLimit\":10,\"devices\":[\"first_quiet_gadget\"],"),
                first.getBody());
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", "second_bold_lamp"), null);
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", "third_shy_kettle"), null);
        // Asking again keeps a device's place.
        var again = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "first_quiet_gadget"), null);
        assertTrue(again.getBody().contains(",\"devices\":[\"first_quiet_gadget\",\"second_bold_lamp\","
                + "\"third_shy_kettle\"],"), again.getBody());
        // Without a device (an older app), the list as it is.
        var none = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertTrue(none.getBody().contains("\"third_shy_kettle\"]"), none.getBody());
        // Premium shows twenty-five.
        rbacr.put("julio@nu01.com", Set.of("premium"));
        var premium = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "first_quiet_gadget"), null);
        assertTrue(premium.getBody().contains(",\"deviceLimit\":25,"), premium.getBody());
        // Pro shows fifty, with Premium's cloud access: the same tier tag.
        rbacr.put("julio@nu01.com", Set.of("pro"));
        var pro = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "first_quiet_gadget"), null);
        assertTrue(pro.getBody().contains(",\"deviceLimit\":50,"), pro.getBody());
        assertTrue(pro.getBody().contains(",\"tier\":\"premium\""), pro.getBody());
        assertEquals("premium", tiers.getLast());
        // An admin gets at least Pro's.
        rbacr.put("julio@nu01.com", Set.of("admin"));
        var admin = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "first_quiet_gadget"), null);
        assertTrue(admin.getBody().contains(",\"deviceLimit\":50,"), admin.getBody());
    }

    @Test
    void aDevicePastThePlansLimitIsListedButGetsNoCredentials() {
        googleIdentities.put("tok-work", "us-east-1:work");
        for (var i = 0; i < ProfileHandler.FREE_DEVICES; i++) {
            var ok = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                    "device_" + (char) ('a' + i) + "_lamp"), null);
            assertEquals(200, ok.getStatusCode(), ok.getBody());
        }
        // An empty body (an older app) is fine while nothing's past the limit.
        assertEquals(200, profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null),
                null).getStatusCode());
        var issued = tokensIssued.size();
        var eleventh = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "eleventh_shy_kettle"), null);
        assertEquals(403, eleventh.getStatusCode(), eleventh.getBody());
        assertTrue(eleventh.getBody().contains("\"reason\":\"deviceLimit\",\"deviceLimit\":10,\"devices\":["),
                eleventh.getBody());
        assertTrue(eleventh.getBody().contains("\"eleventh_shy_kettle\"]"), eleventh.getBody());
        // Now one is past it, a device that doesn't say which it is gets nothing either.
        assertEquals(403, profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null),
                null).getStatusCode());
        assertEquals(issued, tokensIssued.size());
        // Premium's limit takes it in.
        rbacr.put("julio@nu01.com", Set.of("premium"));
        assertEquals(200, profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "eleventh_shy_kettle"), null).getStatusCode());
    }

    @Test
    void theDeviceLimitFollowsThePlan() {
        assertEquals(10, ProfileHandler.deviceLimit(Set.of()));
        assertEquals(10, ProfileHandler.deviceLimit(Set.of(Roles.USER)));
        assertEquals(25, ProfileHandler.deviceLimit(Set.of(Roles.USER, Roles.PREMIUM)));
        assertEquals(50, ProfileHandler.deviceLimit(Set.of(Roles.USER, Roles.PREMIUM, Roles.PRO)));
        assertEquals(50, ProfileHandler.MAX_DEVICES);
    }

    @Test
    void aProfileListsAtMostFiftyDevices() {
        googleIdentities.put("tok-work", "us-east-1:work");
        String last = null;
        for (var i = 0; i < 51; i++) {
            var device = "device_" + (char) ('a' + i / 26) + (char) ('a' + i % 26) + "_lamp";
            last = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", device), null)
                    .getBody();
        }
        assertEquals(50, store.devices.get("profile_1").size());
        assertFalse(last.contains("device_by_lamp"), last);
    }

    @Test
    void credentialsRefuseABodyThatIsntADeviceId() {
        for (var body : List.of("Not A Device", "a_b", "x".repeat(65), "{\"device\":\"a_b_c\"}")) {
            var response = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", body), null);
            assertEquals(400, response.getStatusCode(), body);
        }
        assertTrue(tokensIssued.isEmpty());
    }

    @Test
    void aRemovedDeviceGivesItsPlaceToTheNext() {
        googleIdentities.put("tok-work", "us-east-1:work");
        for (var device : List.of("first_quiet_gadget", "second_bold_lamp", "third_shy_kettle")) {
            profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", device), null);
        }
        var removed = profiles.handleRequest(
                call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com", "second_bold_lamp"), null);
        assertEquals(200, removed.getStatusCode());
        assertEquals("{\"deviceLimit\":10,\"devices\":[\"first_quiet_gadget\",\"third_shy_kettle\"]}",
                removed.getBody());
        // Back again, it's last.
        var back = profiles.handleRequest(
                call("POST /api/auth/credentials", "work", "julio@nu01.com", "second_bold_lamp"), null);
        assertTrue(back.getBody().contains("[\"first_quiet_gadget\",\"third_shy_kettle\",\"second_bold_lamp\"]"),
                back.getBody());
        // Only a member, and only a device ID.
        assertEquals(403, profiles.handleRequest(
                call("POST /api/auth/profile/devices/remove", "home", "julio@gmail.com", "third_shy_kettle"), null)
                .getStatusCode());
        assertEquals(400, profiles.handleRequest(
                call("POST /api/auth/profile/devices/remove", "work", "julio@nu01.com", ""), null).getStatusCode());
    }

    @Test
    void credentialsNeedPresenceUser() {
        var response = profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertEquals(403, response.getStatusCode());
        assertTrue(tokensIssued.isEmpty());
        assertTrue(liveSyncAllowed.isEmpty());
        assertFalse(profileOf("home").hasIdentity());
    }

    @Test
    void aLinkedAccountGetsTheSameFolderAndMembershipButNotAdministration() {
        rbacr.put("julio@nu01.com", Set.of("admin"));
        googleIdentities.put("tok-work", "us-east-1:work");
        foldersWithData.add("us-east-1:work");
        var code = linkCode("work", "julio@nu01.com");

        var linkedResponse = profiles.handleRequest(
                call("POST /api/auth/profile/link", "home", "julio@gmail.com", " " + code.toLowerCase() + " "), null);
        assertEquals(200, linkedResponse.getStatusCode());
        // Shared from the admin owner: membership, premium and pro, not administration.
        assertEquals("{\"profile\":\"profile_1\",\"shared\":[\"presence_premium\",\"presence_pro\",\"presence_user\"],"
                + "\"accounts\":["
                + "{\"email\":\"julio@nu01.com\",\"owner\":true,\"current\":false},"
                + "{\"email\":\"julio@gmail.com\",\"owner\":false,\"current\":true}]}", linkedResponse.getBody());

        // The gmail account now has nu01.com's folder, and in the listing
        // it asks at sign-in, its membership and premium, not administration.
        var response = profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertEquals(200, response.getStatusCode());
        assertTrue(response.getBody().contains("\"identityId\":\"us-east-1:work\""));
        assertTrue(listing("home", "julio@gmail.com").contains(
                "\"shared\":[\"presence_premium\",\"presence_pro\",\"presence_user\"]"));
        // An admin owner's profile shows Pro's devices to its linked account too.
        assertTrue(response.getBody().contains(",\"deviceLimit\":50,"), response.getBody());
        // The owner shares nothing with itself.
        assertTrue(listing("work", "julio@nu01.com").contains("\"shared\":[]"));
    }

    @Test
    void anOwnerWithoutRolesSharesNoMembership() {
        // rbacr gives mallory@nu01.com nothing.
        var event = call("POST /api/auth/profile/link-code", "mallory", "mallory@nu01.com", null);
        event.getRequestContext().getAuthorizer().getJwt().setClaims(Map.of("idp", GOOGLE, "idp_sub", "mallory",
                "email", "mallory@nu01.com", "email_verified", "true"));
        assertEquals(403, profiles.handleRequest(event, null).getStatusCode());
        // Even linked by hand, its accounts get nothing from it.
        var owner = profileOf("mallory");
        store.links.put(GOOGLE + "#home", owner.id());
        assertEquals(Set.of(), roles.of(Caller.of(Map.of("idp", GOOGLE, "idp_sub", "home",
                "email", "julio@gmail.com", "email_verified", "true")), store.profile(owner.id())));
    }

    @Test
    void theOwnersNewEmailCarriesItsRoles() {
        profiles.handleRequest(call("GET /api/auth/profile", "work", "julio@nu01.com", null), null);
        profiles.handleRequest(call("GET /api/auth/profile", "work", "julio@new.example", null), null);
        assertEquals("julio@new.example", profileOf("work").ownerEmail());
    }

    @Test
    void aRefusedLinkLeavesTheCodeUsable() {
        ownData("home", "julio@gmail.com", "us-east-1:home");
        var code = linkCode("work", "julio@nu01.com");
        assertEquals(409, link("home", "julio@gmail.com", code).getStatusCode());
        assertEquals(1, codes.size());
        // The data is moved away: the same code links.
        foldersWithData.remove("us-east-1:home");
        assertEquals(200, link("home", "julio@gmail.com", code).getStatusCode());
        assertTrue(codes.isEmpty());
        assertEquals(profileOf("work").id(), profileOf("home").id());
    }

    @Test
    void codesAreSingleUseAndExpire() {
        googleIdentities.put("tok-work", "us-east-1:work");
        var code = linkCode("work", "julio@nu01.com");
        assertTrue(Pattern.matches("[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}", code), code);
        assertEquals(200, link("home", "julio@gmail.com", code).getStatusCode());
        assertEquals(404, link("other", "ana@example.com", code).getStatusCode());

        var late = linkCode("work", "julio@nu01.com");
        clock = Clock.fixed(NOW.plus(ProfileHandler.CODE_TTL).plusSeconds(1), ZoneOffset.UTC);
        assertEquals(404, handler(true).handleRequest(
                call("POST /api/auth/profile/link", "other", "ana@example.com", late), null).getStatusCode());
        // Refused before anything is made for the caller.
        assertNull(profileOf("other"));
        assertEquals(400, link("other", "ana@example.com", "not a code").getStatusCode());
    }

    @Test
    void codesAreStoredOnlyAsHashes() {
        var code = linkCode("work", "julio@nu01.com").replace("-", "");
        assertFalse(codes.containsKey(code));
        assertTrue(codes.containsKey(ProfileHandler.hash(code)));
    }

    @Test
    void onlyMembersMakeCodes() {
        var response = profiles.handleRequest(call("POST /api/auth/profile/link-code", "home", "julio@gmail.com", null), null);
        assertEquals(403, response.getStatusCode());
        assertTrue(codes.isEmpty());
    }

    @Test
    void anAccountWithItsOwnDataIsntLinked() {
        ownData("home", "julio@gmail.com", "us-east-1:home");
        var code = linkCode("work", "julio@nu01.com");
        var response = link("home", "julio@gmail.com", code);
        assertEquals(409, response.getStatusCode());
        assertNotEquals(profileOf("work").id(), profileOf("home").id());
    }

    @Test
    void aProfileWithLinkedAccountsCantJoinAnother() {
        var first = linkCode("work", "julio@nu01.com");
        assertEquals(200, link("home", "julio@gmail.com", first).getStatusCode());
        var other = linkCode("ana", "ana@nu01.com");
        assertEquals(409, link("work", "julio@nu01.com", other).getStatusCode());
        // A linked (not owning) account may move.
        assertEquals(200, link("home", "julio@gmail.com", linkCode("ana", "ana@nu01.com")).getStatusCode());
        assertEquals(profileOf("ana").id(), profileOf("home").id());
    }

    @Test
    void unlinkingGivesTheAccountBackAProfileOfItsOwn() {
        googleIdentities.put("tok-work", "us-east-1:work");
        googleIdentities.put("tok-home", "us-east-1:home");
        assertEquals(200, link("home", "julio@gmail.com", linkCode("work", "julio@nu01.com")).getStatusCode());

        assertEquals(409, profiles.handleRequest(
                call("POST /api/auth/profile/unlink", "home", "julio@gmail.com", "julio@nu01.com"), null).getStatusCode());
        var response = profiles.handleRequest(
                call("POST /api/auth/profile/unlink", "work", "julio@nu01.com", "JULIO@gmail.com"), null);
        assertEquals(200, response.getStatusCode());
        assertEquals("{\"profile\":\"profile_1\",\"shared\":[],\"accounts\":["
                + "{\"email\":\"julio@nu01.com\",\"owner\":true,\"current\":true}]}", response.getBody());
        assertNull(store.links.get(GOOGLE + "#home"));
        assertEquals(404, profiles.handleRequest(
                call("POST /api/auth/profile/unlink", "work", "julio@nu01.com", "nobody@nu01.com"), null).getStatusCode());
        // Its next sign-in: a new profile it owns, on its own Google identity.
        var again = profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertEquals(403, again.getStatusCode(), "no roles of its own any more");
        assertEquals(GOOGLE + "#home", profileOf("home").ownerSubject());
    }

    @Test
    void theListingOfANewAccountIsJustItself() {
        var response = profiles.handleRequest(call("GET /api/auth/profile", "home", "Julio@Gmail.com", null), null);
        assertEquals(200, response.getStatusCode());
        assertEquals("{\"profile\":\"profile_1\",\"shared\":[],\"accounts\":["
                + "{\"email\":\"julio@gmail.com\",\"owner\":true,\"current\":true}]}", response.getBody());
    }

    @Test
    void withoutCloudSyncOnlyTheListingAnswers() {
        var off = handler(false);
        assertEquals(503, off.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null)
                .getStatusCode());
        assertEquals(503, off.handleRequest(call("POST /api/auth/profile/link-code", "work", "julio@nu01.com", null), null)
                .getStatusCode());
        assertEquals(200, off.handleRequest(call("GET /api/auth/profile", "work", "julio@nu01.com", null), null)
                .getStatusCode());
    }

    @Test
    void anUnverifiedEmailIsRefused() {
        var event = call("POST /api/auth/credentials", "work", "julio@nu01.com", null);
        event.getRequestContext().getAuthorizer().getJwt().setClaims(
                Map.of("idp", GOOGLE, "idp_sub", "work", "email", "julio@nu01.com", "email_verified", "false"));
        assertEquals(403, profiles.handleRequest(event, null).getStatusCode());
        assertTrue(store.links.isEmpty());
    }

    @Test
    void credentialsAreTaggedPremiumOnlyWhenRbacrSaysSo() {
        googleIdentities.put("tok-work", "us-east-1:work");
        // A free member: live sync only.
        var free = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertEquals(200, free.getStatusCode());
        assertTrue(free.getBody().endsWith(",\"tier\":\"free\"}"), free.getBody());
        // rbacr's premium, or its admin: premium, the bucket too.
        rbacr.put("julio@nu01.com", Set.of("free", "premium"));
        var premium = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertTrue(premium.getBody().endsWith(",\"tier\":\"premium\"}"), premium.getBody());
        rbacr.put("julio@nu01.com", Set.of("admin"));
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        // rbacr's free alone is free.
        rbacr.put("julio@nu01.com", Set.of("free"));
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        assertEquals(List.of("free", "premium", "premium", "free"), tiers);
    }

    @Test
    void theListingSaysWhatALinkedAccountSharesFromItsOwner() {
        // A free owner: membership only.
        assertEquals(200, link("home", "julio@gmail.com", linkCode("work", "julio@nu01.com")).getStatusCode());
        assertTrue(listing("home", "julio@gmail.com").startsWith(
                "{\"profile\":\"profile_1\",\"shared\":[\"presence_user\"],\"accounts\":["), listing("home", "julio@gmail.com"));
        // A premium owner: premium too, sorted.
        rbacr.put("julio@nu01.com", Set.of("premium"));
        assertTrue(listing("home", "julio@gmail.com").contains("\"shared\":[\"presence_premium\",\"presence_user\"]"));
        // A root owner: never root or admin.
        rbacr.put("julio@nu01.com", Set.of(Rbacr.ROOT, "admin"));
        assertTrue(listing("home", "julio@gmail.com").contains(
                "\"shared\":[\"presence_premium\",\"presence_pro\",\"presence_user\"]"));
        // An owner no longer a member: nothing.
        rbacr.remove("julio@nu01.com");
        assertTrue(listing("home", "julio@gmail.com").contains("\"shared\":[]"));
        // The owner itself, whatever it has: nothing shared.
        rbacr.put("julio@nu01.com", Set.of("premium"));
        assertTrue(listing("work", "julio@nu01.com").contains("\"shared\":[]"));
    }

    @Test
    void theListingMakesTheProfileAtTheFirstSignIn() {
        assertNull(profileOf("work"));
        var response = profiles.handleRequest(call("GET /api/auth/profile", "work", "julio@nu01.com", null), null);
        assertEquals(200, response.getStatusCode());
        assertEquals("julio@nu01.com", profileOf("work").ownerEmail());
        // And finds the same one after.
        profiles.handleRequest(call("GET /api/auth/profile", "work", "julio@nu01.com", null), null);
        assertEquals(1, store.profiles.size());
    }

    @Test
    void onlyAnAdministratorsOwnCredentialsAreTaggedAdmin() {
        googleIdentities.put("tok-work", "us-east-1:work");
        rbacr.put("julio@nu01.com", Set.of("free"));
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        rbacr.put("julio@nu01.com", Set.of("admin"));
        profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);
        // A linked account shares the admin owner's membership, never the
        // administration: its credentials aren't tagged admin.
        var code = linkCode("work", "julio@nu01.com");
        profiles.handleRequest(call("POST /api/auth/profile/link", "home", "julio@gmail.com", code), null);
        profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertEquals(List.of(false, true, false), admins);
    }

    @Test
    void aLinkedAccountSharesItsOwnersPremium() {
        googleIdentities.put("tok-work", "us-east-1:work");
        rbacr.put("julio@nu01.com", Set.of("premium"));
        var code = linkCode("work", "julio@nu01.com");
        profiles.handleRequest(call("POST /api/auth/profile/link", "home", "julio@gmail.com", code), null);

        var response = profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertTrue(response.getBody().endsWith(",\"tier\":\"premium\"}"), response.getBody());
        // The owner's premium gone: the folder is free for both.
        rbacr.put("julio@nu01.com", Set.of("free"));
        response = profiles.handleRequest(call("POST /api/auth/credentials", "home", "julio@gmail.com", null), null);
        assertTrue(response.getBody().endsWith(",\"tier\":\"free\"}"), response.getBody());
    }

    @Test
    void premiumIsOnlyForAVerifiedEmail() {
        // Not for an unverified email, whatever rbacr says.
        assertEquals(Set.of(), roles.of("julio@gmail.com", false));
        rbacr.put("julio@gmail.com", Set.of("premium"));
        assertEquals(Set.of(), roles.of("julio@gmail.com", false));
        assertEquals(Set.of(Roles.PREMIUM, Roles.USER), roles.of("julio@gmail.com", true));
    }

    @Test
    void aLinkedAccountSharesOnlyTheOwnersMembership() {
        var gmail = Caller.of(Map.of("idp", GOOGLE, "idp_sub", "home", "email", "julio@gmail.com", "email_verified", "true"));
        var owned = new Profiles.Profile("p", "", GOOGLE + "#work", "julio@nu01.com", "nu01.com");
        assertEquals(Set.of(), roles.of(gmail));
        assertEquals(Set.of(Roles.USER), roles.of(gmail, owned));
        var unverified = Caller.of(Map.of("idp", GOOGLE, "idp_sub", "home", "email", "julio@gmail.com",
                "email_verified", "false"));
        assertEquals(Set.of(), roles.of(unverified, owned));
        assertEquals(Set.of(), roles.of(gmail, null));
        assertEquals(Set.of(), roles.of(gmail, new Profiles.Profile("p", "", GOOGLE + "#work", null, null)));
        // An admin owner shares membership, premium and pro, never the administration.
        var members = new Roles(e -> e.equals("ana@example.com") ? Set.of("admin") : Set.of());
        assertEquals(Set.of(Roles.PREMIUM, Roles.PRO, Roles.USER),
                members.of(gmail, new Profiles.Profile("p", "", GOOGLE + "#ana", "ana@example.com", null)));
    }

    /** julio@nu01.com ("work") owns profile_1, with its folder, julio@gmail.com ("home") linked to it. */
    private void ownerWithLinkedAccountAndData() {
        googleIdentities.put("tok-work", "us-east-1:work");
        googleIdentities.put("tok-home", "us-east-1:home");
        assertEquals(200, link("home", "julio@gmail.com", linkCode("work", "julio@nu01.com")).getStatusCode());
        assertEquals(200, profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com",
                "calm_quiet_otter"), null).getStatusCode());
        streamKeyFor("work", "julio@nu01.com", "calm_quiet_otter");
        linkCode("work", "julio@nu01.com");
        folderObjects.put("us-east-1:work", 2500);
        foldersWithData.add("us-east-1:work");
        feedback.put("us-east-1:work", new ArrayList<>(List.of("julio@nu01.com", "julio@gmail.com",
                "julio@nu01.com")));
        recognition.put("profile_1", 4);
    }

    private com.amazonaws.services.lambda.runtime.events.APIGatewayV2HTTPResponse deleteAccount(
            String sub, String email, String profile) {
        return profiles.handleRequest(call(ProfileHandler.DELETE_ACCOUNT, sub, email, profile), null);
    }

    @Test
    void theOwnerDeletesTheWholeProfile() {
        ownerWithLinkedAccountAndData();

        var response = deleteAccount("work", "julio@nu01.com", "profile_1");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertEquals("{\"deleted\":\"profile\",\"profile\":\"profile_1\",\"accounts\":2,\"objects\":2500,"
                + "\"feedback\":3,\"recognition\":4,\"streamKeys\":1,\"identity\":true,\"complete\":true}",
                response.getBody());
        // The profile, every account's link, its codes, keys, folder and identity.
        assertNull(store.profile("profile_1"));
        assertNull(store.links.get(GOOGLE + "#work"));
        assertNull(store.links.get(GOOGLE + "#home"));
        assertTrue(codes.isEmpty());
        assertTrue(streamKeys.isEmpty());
        assertEquals(0, folderObjects.get("us-east-1:work"));
        assertEquals(List.of("us-east-1:work"), deletedIdentities);
        assertTrue(feedback.get("us-east-1:work").isEmpty());
        assertFalse(recognition.containsKey("profile_1"));
        // The next sign-in of either account starts a new, empty profile.
        listing("work", "julio@nu01.com");
        listing("home", "julio@gmail.com");
        assertNotEquals("profile_1", profileOf("work").id());
        assertNotEquals("profile_1", profileOf("home").id());
        assertNotEquals(profileOf("work").id(), profileOf("home").id());
        assertFalse(profileOf("work").hasIdentity());
    }

    @Test
    void aLinkedAccountOnlyLeavesTheProfile() {
        ownerWithLinkedAccountAndData();

        var response = deleteAccount("home", "julio@gmail.com", "profile_1");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertEquals("{\"deleted\":\"account\",\"profile\":\"profile_1\",\"accounts\":1,\"objects\":0,"
                + "\"feedback\":1,\"identity\":false,\"complete\":true}", response.getBody());
        assertNull(store.links.get(GOOGLE + "#home"));
        // The owner's profile and data stay; only the account's own messages go.
        assertEquals("profile_1", store.links.get(GOOGLE + "#work"));
        assertNotNull(store.profile("profile_1"));
        assertEquals(2500, folderObjects.get("us-east-1:work"));
        assertTrue(deletedIdentities.isEmpty());
        assertEquals(List.of("julio@nu01.com", "julio@nu01.com"), feedback.get("us-east-1:work"));
        assertEquals(1, streamKeys.size());
        assertEquals(4, recognition.get("profile_1"));
        assertEquals("{\"profile\":\"profile_1\",\"shared\":[],\"accounts\":["
                + "{\"email\":\"julio@nu01.com\",\"owner\":true,\"current\":true}]}", listing("work", "julio@nu01.com"));
    }

    @Test
    void deletingTheProfileEndsEveryAccountsSignIns() {
        ownerWithLinkedAccountAndData();
        assertEquals(200, deleteAccount("work", "julio@nu01.com", "profile_1").getStatusCode());
        assertEquals(Set.of(GOOGLE + "#work", GOOGLE + "#home"), Set.copyOf(signInsEnded));
    }

    @Test
    void aLinkedAccountEndsOnlyItsOwnSignIns() {
        ownerWithLinkedAccountAndData();
        assertEquals(200, deleteAccount("home", "julio@gmail.com", "profile_1").getStatusCode());
        assertEquals(List.of(GOOGLE + "#home"), signInsEnded);
    }

    @Test
    void whenAppleCantBeToldNothingMoreIsDeletedAndARetryFinishes() {
        ownerWithLinkedAccountAndData();
        appleUnreachable = true;
        var refused = deleteAccount("home", "julio@gmail.com", "profile_1");
        assertEquals(503, refused.getStatusCode());
        assertEquals("profile_1", store.links.get(GOOGLE + "#home"));
        var owner = deleteAccount("work", "julio@nu01.com", "profile_1");
        assertEquals(503, owner.getStatusCode());
        assertNotNull(store.profile("profile_1"));
        assertEquals("profile_1", store.links.get(GOOGLE + "#work"));
        appleUnreachable = false;
        assertEquals(200, deleteAccount("work", "julio@nu01.com", "profile_1").getStatusCode());
        assertNull(store.profile("profile_1"));
    }

    @Test
    void deletingIsSafeToRepeat() {
        ownerWithLinkedAccountAndData();
        assertEquals(200, deleteAccount("work", "julio@nu01.com", "profile_1").getStatusCode());

        var again = deleteAccount("work", "julio@nu01.com", "profile_1");

        assertEquals(200, again.getStatusCode());
        assertEquals("{\"deleted\":\"nothing\",\"complete\":true}", again.getBody());
        // Nothing was made for the caller by asking.
        assertNull(store.links.get(GOOGLE + "#work"));
        assertEquals(List.of("us-east-1:work"), deletedIdentities);
    }

    @Test
    void anotherProfileIdDeletesNothing() {
        ownerWithLinkedAccountAndData();
        for (var body : new String[] {null, "", "profile_2", "profile_1 profile_2"}) {
            var response = deleteAccount("work", "julio@nu01.com", body);
            assertEquals(409, response.getStatusCode(), String.valueOf(body));
        }
        assertNotNull(store.profile("profile_1"));
        assertEquals("profile_1", store.links.get(GOOGLE + "#home"));
        assertEquals(2500, folderObjects.get("us-east-1:work"));
    }

    @Test
    void aBigFolderTakesMoreThanOneRequest() {
        ownerWithLinkedAccountAndData();
        pagesPerCall = 2;

        var first = deleteAccount("work", "julio@nu01.com", "profile_1");

        assertEquals(202, first.getStatusCode());
        assertEquals("{\"deleted\":\"profile\",\"profile\":\"profile_1\",\"objects\":2000,\"complete\":false}",
                first.getBody());
        // Nothing else went yet: the next request finds everything.
        assertNotNull(store.profile("profile_1"));
        assertEquals("profile_1", store.links.get(GOOGLE + "#home"));
        assertTrue(deletedIdentities.isEmpty());

        var second = deleteAccount("work", "julio@nu01.com", "profile_1");

        assertEquals(200, second.getStatusCode());
        assertTrue(second.getBody().contains("\"objects\":500,"), second.getBody());
        assertNull(store.profile("profile_1"));
        assertNull(store.links.get(GOOGLE + "#home"));
    }

    @Test
    void aDeletionStoppedHalfWayIsFinished() {
        ownerWithLinkedAccountAndData();
        // The profile went, but the links didn't (the function stopped).
        store.delete("profile_1");

        var response = deleteAccount("home", "julio@gmail.com", "profile_1");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertTrue(response.getBody().startsWith("{\"deleted\":\"profile\""), response.getBody());
        assertNull(store.links.get(GOOGLE + "#home"));
        assertNull(store.links.get(GOOGLE + "#work"));
        assertTrue(streamKeys.isEmpty());
        assertFalse(recognition.containsKey("profile_1"));
    }

    @Test
    void anAccountWithoutRolesCanDeleteItself() {
        listing("x", "x@example.com");

        var response = deleteAccount("x", "x@example.com", "profile_1");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertTrue(response.getBody().startsWith("{\"deleted\":\"profile\""), response.getBody());
        assertTrue(store.links.isEmpty());
        assertNull(store.profile("profile_1"));
        // No folder or identity yet: nothing to delete in the cloud.
        assertTrue(deletedIdentities.isEmpty());
    }

    @Test
    void withoutCloudSyncTheProfileIsStillDeleted() {
        var off = handler(false);
        off.handleRequest(call("GET /api/auth/profile", "work", "julio@nu01.com", null), null);
        store.identity("profile_1", "us-east-1:work");
        folderObjects.put("us-east-1:work", 10);

        var response = off.handleRequest(call(ProfileHandler.DELETE_ACCOUNT, "work", "julio@nu01.com",
                "profile_1"), null);

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertNull(store.profile("profile_1"));
        assertEquals(10, folderObjects.get("us-east-1:work"), "no bucket to delete from");
    }

    @Test
    void bearerTokens() {
        var event = new APIGatewayV2HTTPEvent();
        event.setHeaders(Map.of("authorization", "Bearer abc.def"));
        assertEquals("abc.def", Http.bearer(event));
        assertNull(ProfileHandler.normalizeCode(null));
        assertEquals("ABCDEFGH", ProfileHandler.normalizeCode("abcd-efgh"));
        assertNull(ProfileHandler.normalizeCode("ABCD-EFG0"));
    }

    private String linkCode(String sub, String email) {
        var response = profiles.handleRequest(call("POST /api/auth/profile/link-code", sub, email, null), null);
        assertEquals(201, response.getStatusCode(), response.getBody());
        var matcher = Pattern.compile("\"code\":\"([^\"]+)\"").matcher(response.getBody());
        assertTrue(matcher.find());
        assertNotNull(matcher.group(1));
        return matcher.group(1);
    }

    /** The {@code GET /api/auth/profile} answer for {@code sub}. */
    private String listing(String sub, String email) {
        var response = profiles.handleRequest(call("GET /api/auth/profile", sub, email, null), null);
        assertEquals(200, response.getStatusCode(), response.getBody());
        return response.getBody();
    }

    private com.amazonaws.services.lambda.runtime.events.APIGatewayV2HTTPResponse link(
            String sub, String email, String code) {
        return profiles.handleRequest(call("POST /api/auth/profile/link", sub, email, code), null);
    }

    @Test
    void aCognitoFailureSaysWhichServiceAndErrorWithoutAwsDetails() {
        googleIdentities.put("tok-work", "us-east-1:work");
        cognitoFails = CognitoIdentityException.builder()
                .statusCode(400)
                .message("arn:aws:cognito-identity:us-east-1:123456789012:identitypool/x is not authorized")
                .awsErrorDetails(AwsErrorDetails.builder()
                        .serviceName("CognitoIdentity")
                        .errorCode("AccessDeniedException")
                        .errorMessage("arn:aws:cognito-identity:us-east-1:123456789012:identitypool/x")
                        .build())
                .build();

        var response = profiles.handleRequest(call("POST /api/auth/credentials", "work", "julio@nu01.com", null), null);

        assertEquals(502, response.getStatusCode());
        assertEquals("{\"error\":\"the profile service failed\","
                + "\"cause\":\"CognitoIdentity AccessDeniedException (HTTP 400)\"}", response.getBody());
        assertFalse(response.getBody().contains("123456789012"));
    }

    @Test
    void aFailureNamesTheOperationAndAnEmulatorThatLacksIt() {
        var e = CognitoIdentityException.builder()
                .statusCode(400)
                .awsErrorDetails(AwsErrorDetails.builder()
                        .serviceName("CognitoIdentity")
                        .errorCode("UnknownOperationException")
                        .build())
                .build();
        e.setStackTrace(new StackTraceElement[] {
                new StackTraceElement("software.amazon.awssdk.core.internal.handler.BaseSyncClientHandler",
                        "execute", null, 1),
                new StackTraceElement("software.amazon.awssdk.services.cognitoidentity.DefaultCognitoIdentityClient",
                        "getId", null, 1),
                new StackTraceElement("presence.auth.ProfileBackend", "googleIdentity", null, 1),
        });

        assertEquals("CognitoIdentity GetId: UnknownOperationException (HTTP 400); "
                + "the endpoint doesn't implement it: a local AWS emulator (Floci, in the local"
                + " stack) has no CognitoIdentity, so this works only against AWS"
                + " (production)", Aws.cause(e));
    }

    @Test
    void anOtherFailureNamesItsType() {
        assertEquals("IllegalStateException", Aws.cause(new IllegalStateException("x")));
    }

    /** home (julio@gmail.com) owns profile_1 with 2500 objects, 40 events, Feedback and labels; work owns profile_2. */
    private String homeWithDataJoiningWork() {
        ownData("home", "julio@gmail.com", "us-east-1:0a1b2c3d-0000-4000-8000-000000000001");
        folderObjects.put("us-east-1:0a1b2c3d-0000-4000-8000-000000000001", 2500);
        folderEvents.put("us-east-1:0a1b2c3d-0000-4000-8000-000000000001", 40);
        feedback.put("us-east-1:0a1b2c3d-0000-4000-8000-000000000001", new ArrayList<>(List.of("julio@gmail.com")));
        recognition.put("profile_1", 3);
        googleIdentities.put("tok-work", "us-east-1:work");
        return linkCode("work", "julio@nu01.com");
    }

    private static final String HOME_FOLDER = "us-east-1:0a1b2c3d-0000-4000-8000-000000000001";

    private com.amazonaws.services.lambda.runtime.events.APIGatewayV2HTTPResponse link(
            String sub, String email, String code, String data) {
        var event = call("POST /api/auth/profile/link", sub, email, code);
        event.setQueryStringParameters(Map.of("data", data));
        return profiles.handleRequest(event, null);
    }

    @Test
    void aLinkRefusedForTheAccountsOwnDataSaysHowManyEvents() {
        var code = homeWithDataJoiningWork();

        var response = link("home", "julio@gmail.com", code);

        assertEquals(409, response.getStatusCode());
        assertEquals("{\"error\":\"this account already has cloud data of its own\",\"reason\":\"ownData\","
                + "\"events\":40,\"more\":false}", response.getBody());
        // The code still works, for the choice.
        assertEquals(1, codes.size());
        assertEquals("profile_1", profileOf("home").id());
    }

    @Test
    void mergingMovesTheAccountsDataIntoTheProfileItJoins() {
        var code = homeWithDataJoiningWork();

        var response = link("home", "julio@gmail.com", code, "merge");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertEquals("profile_2", profileOf("home").id());
        assertTrue(response.getBody().contains("\"accounts\":[{\"email\":\"julio@nu01.com\",\"owner\":true"));
        // The sum: home's objects, Feedback and labels are work's now.
        assertEquals(0, folderObjects.get(HOME_FOLDER));
        assertEquals(2500, folderObjects.get("us-east-1:work"));
        assertEquals(List.of("julio@gmail.com"), feedback.get("us-east-1:work"));
        assertEquals(3, recognition.get("profile_2"));
        assertFalse(recognition.containsKey("profile_1"));
        assertEquals(NOW.toEpochMilli(), relabeledAt);
        // home's own profile, identity and codes are gone; nobody signed out.
        assertNull(store.profile("profile_1"));
        assertEquals(List.of(HOME_FOLDER), deletedIdentities);
        assertTrue(codes.isEmpty());
        assertTrue(signInsEnded.isEmpty());
    }

    @Test
    void pruningDeletesTheAccountsDataBeforeItJoins() {
        var code = homeWithDataJoiningWork();

        var response = link("home", "julio@gmail.com", code, "prune");

        assertEquals(200, response.getStatusCode(), response.getBody());
        assertEquals("profile_2", profileOf("home").id());
        assertEquals(0, folderObjects.get(HOME_FOLDER));
        assertFalse(folderObjects.containsKey("us-east-1:work"));
        assertTrue(feedback.get(HOME_FOLDER).isEmpty());
        assertFalse(feedback.containsKey("us-east-1:work"));
        assertFalse(recognition.containsKey("profile_1"));
        assertFalse(recognition.containsKey("profile_2"));
        assertNull(store.profile("profile_1"));
        assertEquals(List.of(HOME_FOLDER), deletedIdentities);
    }

    @Test
    void aBigMergeCarriesOnInTheNextRequests() {
        var code = homeWithDataJoiningWork();
        pagesPerCall = 1;

        var first = link("home", "julio@gmail.com", code, "merge");

        assertEquals(202, first.getStatusCode());
        assertEquals("{\"joining\":\"profile_2\",\"data\":\"merge\",\"objects\":1000,\"complete\":false}",
                first.getBody());
        // Still in its own profile, which says so, and nobody can join it.
        assertEquals("profile_1", profileOf("home").id());
        assertTrue(listing("home", "julio@gmail.com")
                .contains("\"joining\":{\"profile\":\"profile_2\",\"data\":\"merge\"}"));
        rbacr.put("julio@gmail.com", Set.of("free"));
        assertEquals(409, profiles.handleRequest(call("POST /api/auth/profile/link-code", "home",
                "julio@gmail.com", null), null).getStatusCode());
        // The code is used up: the next requests carry on without it, whatever data says.
        assertTrue(codes.isEmpty());
        assertEquals(202, link("home", "julio@gmail.com", "", "prune").getStatusCode());
        var last = link("home", "julio@gmail.com", "");

        assertEquals(200, last.getStatusCode(), last.getBody());
        assertEquals("profile_2", profileOf("home").id());
        assertEquals(2500, folderObjects.get("us-east-1:work"));
        assertFalse(listing("home", "julio@gmail.com").contains("joining"));
    }

    @Test
    void aJoinWhoseProfileWentEndsAndKeepsWhatsLeft() {
        var code = homeWithDataJoiningWork();
        pagesPerCall = 1;
        assertEquals(202, link("home", "julio@gmail.com", code, "prune").getStatusCode());
        store.delete("profile_2");

        var response = link("home", "julio@gmail.com", "");

        assertEquals(404, response.getStatusCode());
        assertEquals("profile_1", profileOf("home").id());
        assertNull(store.joining("profile_1"));
        assertEquals(1500, folderObjects.get(HOME_FOLDER));
    }

    @Test
    void aLinkSaysOnlyMergeOrPrune() {
        var code = homeWithDataJoiningWork();

        assertEquals(400, link("home", "julio@gmail.com", code, "everything").getStatusCode());
        assertEquals(1, codes.size());
    }

    @Test
    void anAccountWithoutDataOfItsOwnJoinsWhateverDataSays() {
        googleIdentities.put("tok-work", "us-east-1:work");
        var code = linkCode("work", "julio@nu01.com");

        assertEquals(200, link("home", "julio@gmail.com", code, "prune").getStatusCode());
        assertEquals(profileOf("work").id(), profileOf("home").id());
        assertTrue(deletedIdentities.isEmpty());
    }

    /** {@code sub} signs in, and its profile has an identity whose folder holds data. */
    private void ownData(String sub, String email, String identity) {
        profiles.handleRequest(call("GET /api/auth/profile", sub, email, null), null);
        store.identity(profileOf(sub).id(), identity);
        foldersWithData.add(identity);
    }

    /** A request the JWT authorizer let through: a session of Google account {@code sub}. */
    private static APIGatewayV2HTTPEvent call(String route, String sub, String email, String body) {
        var jwt = new APIGatewayV2HTTPEvent.RequestContext.Authorizer.JWT();
        var claims = RolesTest.verified(email);
        claims.put("idp", GOOGLE);
        claims.put("idp_sub", sub);
        jwt.setClaims(claims);
        var authorizer = new APIGatewayV2HTTPEvent.RequestContext.Authorizer();
        authorizer.setJwt(jwt);
        var context = new APIGatewayV2HTTPEvent.RequestContext();
        context.setAuthorizer(authorizer);
        var event = new APIGatewayV2HTTPEvent();
        event.setRequestContext(context);
        event.setRouteKey(route);
        event.setBody(body);
        return event;
    }
}
