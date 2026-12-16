package presence.auth;

import software.amazon.awssdk.services.cognitoidentity.CognitoIdentityClient;
import software.amazon.awssdk.services.cognitoidentity.model.DeleteIdentitiesRequest;
import software.amazon.awssdk.services.cognitoidentity.model.GetOpenIdTokenForDeveloperIdentityRequest;
import software.amazon.awssdk.services.cognitoidentity.model.GetOpenIdTokenForDeveloperIdentityResponse;
import software.amazon.awssdk.services.dynamodb.DynamoDbClient;
import software.amazon.awssdk.services.dynamodb.model.AttributeValue;
import software.amazon.awssdk.services.dynamodb.model.ConditionalCheckFailedException;
import software.amazon.awssdk.services.dynamodb.model.DeleteItemRequest;
import software.amazon.awssdk.services.dynamodb.model.GetItemRequest;
import software.amazon.awssdk.services.dynamodb.model.PutItemRequest;
import software.amazon.awssdk.services.dynamodb.model.QueryRequest;
import software.amazon.awssdk.services.dynamodb.model.ReturnValue;
import software.amazon.awssdk.services.dynamodb.model.ScanRequest;
import software.amazon.awssdk.services.iot.IotClient;
import software.amazon.awssdk.services.iot.model.AttachPolicyRequest;
import software.amazon.awssdk.services.iot.model.DetachPolicyRequest;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.CopyObjectRequest;
import software.amazon.awssdk.services.s3.model.Delete;
import software.amazon.awssdk.services.s3.model.DeleteObjectsRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.ListObjectsV2Request;
import software.amazon.awssdk.services.s3.model.ObjectIdentifier;
import software.amazon.awssdk.services.s3.model.S3Exception;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

import static presence.auth.Attrs.text;

/**
 * {@link ProfileHandler.Backend} in AWS: the link-codes table (DynamoDB),
 * the identity pool (Cognito, its developer provider), the user-data
 * bucket (S3: whether a folder is empty, and a profile's folder deleted, or
 * moved into the one it joins) and live sync's IoT
 * policy (AWS IoT, attached to each identity). Profiles and their subjects
 * are {@link Profiles}'.
 */
final class ProfileBackend implements ProfileHandler.Backend {

    private final DynamoDbClient dynamo;
    private final CognitoIdentityClient cognito;
    private final S3Client s3;
    private final String codesTable;

    /** The stream keys table ({@code STREAM_KEYS_TABLE}): {@code {"device": "<profile>/<device>", "hash", "createdBy", "subject", "createdAt"}}. */
    String streamKeysTable;

    /** Cloud recognition's table ({@code RECOGNITION_TABLE}): {@code {"profile", "item"}}; null: none. */
    String recognitionTable;

    /** Feedback and Help's table ({@code FEEDBACK_TABLE}): {@code {"conversation" (identity), "sentAt", "email"}}; null: none. */
    String feedbackTable;

    /** Tells when an account deletion's time is up. */
    Clock clock = Clock.systemUTC();

    /**
     * A Cognito identity ID, {@code <region>:<UUID>}: the only prefix whose
     * folder {@link #deleteFolder} deletes, so an empty or odd one can never
     * reach the rest of the bucket.
     */
    static final Pattern IDENTITY_ID =
            Pattern.compile("[a-z]{2}(-[a-z]+)+-[0-9]+:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}");
    private final String identityPoolId;
    private final String developerProvider;
    private final String bucket;
    private final IotClient iot;
    private final String iotPolicy;

    /** Identities this function instance has attached the IoT policy to: not asked again while it's warm. */
    private final Set<String> liveSyncAllowed = ConcurrentHashMap.newKeySet();

    ProfileBackend(DynamoDbClient dynamo, CognitoIdentityClient cognito, S3Client s3,
                   String codesTable, String identityPoolId, String developerProvider, String bucket) {
        this(dynamo, cognito, s3, codesTable, identityPoolId, developerProvider, bucket, null, null);
    }

    /**
     * @param iot       AWS IoT's control plane, for {@code AttachPolicy}; null without live sync
     * @param iotPolicy the live-sync policy (presence_infra/identity.yaml); null or empty without live sync
     */
    ProfileBackend(DynamoDbClient dynamo, CognitoIdentityClient cognito, S3Client s3,
                   String codesTable, String identityPoolId, String developerProvider, String bucket,
                   IotClient iot, String iotPolicy) {
        this.dynamo = dynamo;
        this.cognito = cognito;
        this.s3 = s3;
        this.codesTable = codesTable;
        this.identityPoolId = identityPoolId;
        this.developerProvider = developerProvider;
        this.bucket = bucket;
        this.iot = iot;
        this.iotPolicy = iotPolicy;
    }

    /** Whether the function has an identity pool and a bucket (template parameters, empty locally). */
    static boolean configured() {
        return Settings.fromEnvironment().aws();
    }

    static ProfileBackend fromEnvironment() {
        var http = Aws.http();
        var iotPolicy = System.getenv("IOT_POLICY_NAME");
        var backend = new ProfileBackend(
                Aws.dynamo(),
                CognitoIdentityClient.builder().httpClient(http).build(),
                // Floci's S3 (the local stack) is reached path-style.
                S3Client.builder().httpClient(http).forcePathStyle(LocalCloudBackend.enabled()).build(),
                System.getenv("LINK_CODES_TABLE"),
                System.getenv("COGNITO_IDENTITY_POOL_ID"),
                System.getenv("DEVELOPER_PROVIDER"),
                System.getenv("USER_DATA_BUCKET"),
                iotPolicy == null || iotPolicy.isBlank() ? null : IotClient.builder().httpClient(http).build(),
                iotPolicy);
        backend.streamKeysTable = System.getenv("STREAM_KEYS_TABLE");
        backend.recognitionTable = blankToNull(System.getenv("RECOGNITION_TABLE"));
        backend.feedbackTable = blankToNull(System.getenv("FEEDBACK_TABLE"));
        return backend;
    }

    private static Map<String, AttributeValue> streamKeyOf(String profileId, String deviceId) {
        return Map.of("device", AttributeValue.fromS(profileId + "/" + deviceId));
    }

    @Override
    public void saveStreamKey(String profileId, String deviceId, ProfileHandler.StreamKey key) {
        var item = new java.util.HashMap<>(streamKeyOf(profileId, deviceId));
        item.put("hash", AttributeValue.fromS(key.hash()));
        item.put("createdBy", AttributeValue.fromS(key.createdBy()));
        item.put("subject", AttributeValue.fromS(key.subject()));
        item.put("createdAt", AttributeValue.fromS(key.createdAt().toString()));
        dynamo.putItem(PutItemRequest.builder().tableName(streamKeysTable).item(item).build());
    }

    @Override
    public Optional<ProfileHandler.StreamKey> streamKey(String profileId, String deviceId) {
        var item = dynamo.getItem(GetItemRequest.builder()
                .tableName(streamKeysTable)
                .key(streamKeyOf(profileId, deviceId))
                .consistentRead(true)
                .build()).item();
        if (item == null || item.isEmpty() || text(item, "hash") == null) {
            return Optional.empty();
        }
        var createdAt = text(item, "createdAt");
        return Optional.of(new ProfileHandler.StreamKey(text(item, "hash"), text(item, "createdBy"),
                text(item, "subject"), createdAt == null ? Instant.EPOCH : Instant.parse(createdAt)));
    }

    @Override
    public void deleteStreamKey(String profileId, String deviceId) {
        dynamo.deleteItem(DeleteItemRequest.builder()
                .tableName(streamKeysTable)
                .key(streamKeyOf(profileId, deviceId))
                .build());
    }

    @Override
    public void saveCode(String hash, ProfileHandler.LinkCode code) {
        dynamo.putItem(PutItemRequest.builder()
                .tableName(codesTable)
                .item(Map.of(
                        "code", AttributeValue.fromS(hash),
                        "profileId", AttributeValue.fromS(code.profileId()),
                        "createdBy", AttributeValue.fromS(code.createdBy()),
                        // Epoch seconds: the table's TTL attribute.
                        "expiresAt", AttributeValue.fromN(Long.toString(code.expiresAt().getEpochSecond()))))
                .build());
    }

    @Override
    public Optional<ProfileHandler.LinkCode> peekCode(String hash, Instant now) {
        var item = dynamo.getItem(GetItemRequest.builder()
                .tableName(codesTable)
                .key(Map.of("code", AttributeValue.fromS(hash)))
                .consistentRead(true)
                .build()).item();
        if (item == null || item.isEmpty()) {
            return Optional.empty();
        }
        var code = linkCode(item);
        // TTL deletion lags: an expired one may still be there.
        return code.expiresAt().getEpochSecond() > now.getEpochSecond() ? Optional.of(code) : Optional.empty();
    }

    @Override
    public Optional<ProfileHandler.LinkCode> takeCode(String hash, Instant now) {
        try {
            // One use: deleted as it's read. TTL deletion lags, hence the check.
            var old = dynamo.deleteItem(DeleteItemRequest.builder()
                    .tableName(codesTable)
                    .key(Map.of("code", AttributeValue.fromS(hash)))
                    .conditionExpression("expiresAt > :now")
                    .expressionAttributeValues(Map.of(":now", AttributeValue.fromN(Long.toString(now.getEpochSecond()))))
                    .returnValues(ReturnValue.ALL_OLD)
                    .build()).attributes();
            return Optional.of(linkCode(old));
        } catch (ConditionalCheckFailedException e) {
            return Optional.empty();
        }
    }

    @Override
    public String newIdentity(String profileId) {
        // No identity named: Cognito makes one for the developer identifier
        // (or answers the one it's linked to already).
        return cognito.getOpenIdTokenForDeveloperIdentity(GetOpenIdTokenForDeveloperIdentityRequest.builder()
                .identityPoolId(identityPoolId)
                .logins(Map.of(developerProvider, profileId))
                .build()).identityId();
    }

    @Override
    public String openIdToken(String identityId, String profileId) {
        return openIdToken(identityId, profileId, ProfileHandler.FREE);
    }

    @Override
    public String openIdToken(String identityId, String profileId, String tier) {
        return openIdToken(identityId, profileId, tier, false);
    }

    @Override
    public String openIdToken(String identityId, String profileId, String tier, boolean admin) {
        var tags = admin
                ? Map.of(ProfileHandler.TIER_TAG, tier, ProfileHandler.ADMIN_TAG, "true")
                : Map.of(ProfileHandler.TIER_TAG, tier);
        // The profile ID is the proof: it's linked to the identity (made
        // with it, or linked while the bearer was still Google's ID token).
        var result = openIdToken(identityId, Map.of(developerProvider, profileId), tags);
        if (!identityId.equals(result.identityId())) {
            // Never hand out another folder's credentials.
            throw new IllegalStateException("Cognito answered for identity " + result.identityId()
                    + ", not " + identityId);
        }
        return result.token();
    }

    /**
     * The token, with {@code tags} as its principal tags: Cognito sets them
     * on the session of the credentials it's traded for, where IAM reads
     * them ({@code aws:PrincipalTag/tier}).
     */
    private GetOpenIdTokenForDeveloperIdentityResponse openIdToken(String identityId, Map<String, String> logins,
                                                                   Map<String, String> tags) {
        return cognito.getOpenIdTokenForDeveloperIdentity(GetOpenIdTokenForDeveloperIdentityRequest.builder()
                .identityPoolId(identityPoolId)
                .identityId(identityId)
                .logins(logins)
                .principalTags(tags)
                .build());
    }

    @Override
    public boolean folderEmpty(String identityId) {
        return s3.listObjectsV2(ListObjectsV2Request.builder()
                .bucket(bucket)
                .prefix(identityId + "/")
                .maxKeys(1)
                .build()).keyCount() == 0;
    }

    @Override
    public void allowLiveSync(String identityId) {
        if (iot == null || iotPolicy == null || iotPolicy.isBlank() || liveSyncAllowed.contains(identityId)) {
            return;
        }
        try {
            // Idempotent: attaching it again changes nothing.
            iot.attachPolicy(AttachPolicyRequest.builder()
                    .policyName(iotPolicy)
                    .target(identityId)
                    .build());
            liveSyncAllowed.add(identityId);
        } catch (RuntimeException e) {
            // Live sync is extra: the bucket still syncs everything.
            System.err.println("presence: could not attach the live-sync policy: "
                    + Aws.cause(e) + ": " + e);
        }
    }

    /**
     * Lists the folder's first 1000 objects and deletes them
     * ({@code DeleteObjects}), again until none are left or {@code deadline}
     * passes. The bucket is versioned: what's deleted stays a noncurrent
     * version until the bucket's lifecycle expires it (30 days).
     */
    @Override
    public ProfileHandler.FolderDeletion deleteFolder(String identityId, Instant deadline) {
        checkIdentity(identityId);
        var prefix = identityId + "/";
        var deleted = 0;
        while (true) {
            var page = s3.listObjectsV2(ListObjectsV2Request.builder()
                    .bucket(bucket)
                    .prefix(prefix)
                    .maxKeys(1000)
                    .build());
            var keys = new ArrayList<ObjectIdentifier>();
            for (var object : page.contents()) {
                if (object.key() != null && object.key().startsWith(prefix)) {
                    keys.add(ObjectIdentifier.builder().key(object.key()).build());
                }
            }
            if (keys.isEmpty()) {
                return new ProfileHandler.FolderDeletion(deleted, true);
            }
            deleteObjects(keys);
            deleted += keys.size();
            if (!clock.instant().isBefore(deadline)) {
                return new ProfileHandler.FolderDeletion(deleted, false);
            }
        }
    }

    /** Deletes {@code keys} (at most 1000) from the bucket in one {@code DeleteObjects}. */
    private void deleteObjects(List<ObjectIdentifier> keys) {
        var result = s3.deleteObjects(DeleteObjectsRequest.builder()
                .bucket(bucket)
                .delete(Delete.builder().objects(keys).quiet(true).build())
                .build());
        if (result.hasErrors() && !result.errors().isEmpty()) {
            var first = result.errors().getFirst();
            throw new IllegalStateException("S3 didn't delete " + result.errors().size() + " of "
                    + keys.size() + " objects: " + first.code());
        }
    }

    /** Never a prefix that could reach other folders, or the bucket. */
    private static void checkIdentity(String identityId) {
        if (identityId == null || !IDENTITY_ID.matcher(identityId).matches()) {
            throw new IllegalArgumentException("not an identity ID");
        }
    }

    @Override
    public int countEvents(String identityId, int max) {
        checkIdentity(identityId);
        var count = 0;
        var request = ListObjectsV2Request.builder()
                .bucket(bucket)
                .prefix(identityId + "/events/")
                .maxKeys(1000)
                .build();
        for (var page : s3.listObjectsV2Paginator(request)) {
            for (var object : page.contents()) {
                if (object.key() != null && object.key().endsWith(".json") && ++count >= max) {
                    return max;
                }
            }
        }
        return count;
    }

    /** The encryption marker at a folder's root ({@code encryption.json}, see specs/encryption.md). */
    static final String MARKER = "encryption.json";

    /** How many objects a move copies at once, then deletes, between looks at the deadline. */
    static final int MOVE_CHUNK = 100;

    /** Copies run on these, {@link #MOVE_CHUNK} at a time (S3's client takes 50 connections). */
    private static final ExecutorService COPIERS = Executors.newFixedThreadPool(16, r -> {
        var thread = new Thread(r, "presence-move");
        thread.setDaemon(true);
        return thread;
    });

    /**
     * Copies each object of {@code from}'s folder to the same path in
     * {@code to}'s ({@code CopyObject}, within the bucket), {@link
     * #MOVE_CHUNK} at once, and deletes them from {@code from}'s, until it's
     * empty or {@code deadline} passes. A copy is S3's: no bytes pass
     * through here, and it's written now, so a device of {@code to}'s that
     * purges what's older than the encryption marker leaves it alone.
     * <ul>
     *   <li>{@code to}'s own are kept: a device's settings ({@code
     *       devices/…}) or the marker it already has isn't replaced; {@code
     *       from}'s copy is deleted.</li>
     *   <li>The marker goes first: copied when {@code to} has none, so
     *       nothing moved is older than it.</li>
     *   <li>A streamer's chunks waiting to be searched ({@code ingest/}) are
     *       deleted, not moved: a new job there would start the cloud
     *       detector on a chunk that may not be there yet.</li>
     * </ul>
     */
    @Override
    public ProfileHandler.FolderDeletion moveFolder(String from, String to, Instant deadline) {
        checkIdentity(from);
        checkIdentity(to);
        if (from.equals(to)) {
            throw new IllegalArgumentException("a folder can't move into itself");
        }
        var fromPrefix = from + "/";
        var toPrefix = to + "/";
        var moved = 0;
        if (exists(fromPrefix + MARKER)) {
            if (!exists(toPrefix + MARKER)) {
                copy(fromPrefix + MARKER, toPrefix + MARKER);
            }
            deleteObjects(List.of(ObjectIdentifier.builder().key(fromPrefix + MARKER).build()));
            moved++;
        }
        while (true) {
            var page = s3.listObjectsV2(ListObjectsV2Request.builder()
                    .bucket(bucket)
                    .prefix(fromPrefix)
                    .maxKeys(1000)
                    .build());
            var keys = new ArrayList<String>();
            for (var object : page.contents()) {
                if (object.key() != null && object.key().startsWith(fromPrefix)) {
                    keys.add(object.key());
                }
            }
            if (keys.isEmpty()) {
                return new ProfileHandler.FolderDeletion(moved, true);
            }
            for (var i = 0; i < keys.size(); i += MOVE_CHUNK) {
                var chunk = keys.subList(i, Math.min(keys.size(), i + MOVE_CHUNK));
                var copies = chunk.stream()
                        .map(key -> CompletableFuture.runAsync(
                                () -> moveOne(key, toPrefix + key.substring(fromPrefix.length()),
                                        key.substring(fromPrefix.length())), COPIERS))
                        .toList();
                try {
                    copies.forEach(CompletableFuture::join);
                } catch (CompletionException e) {
                    throw e.getCause() instanceof RuntimeException cause ? cause : e;
                }
                deleteObjects(chunk.stream().map(k -> ObjectIdentifier.builder().key(k).build()).toList());
                moved += chunk.size();
                if (!clock.instant().isBefore(deadline)) {
                    return new ProfileHandler.FolderDeletion(moved, false);
                }
            }
        }
    }

    /** Copies one object of a move to {@code dest}, unless it's one to drop or {@code to} keeps its own. */
    private void moveOne(String key, String dest, String path) {
        if (path.startsWith("ingest/")) {
            return;
        }
        if ((path.startsWith("devices/") || path.equals(MARKER)) && exists(dest)) {
            return;
        }
        copy(key, dest);
    }

    private void copy(String key, String dest) {
        s3.copyObject(CopyObjectRequest.builder()
                .sourceBucket(bucket)
                .sourceKey(key)
                .destinationBucket(bucket)
                .destinationKey(dest)
                .build());
    }

    /** Whether the bucket has {@code key} ({@code HeadObject}). */
    private boolean exists(String key) {
        try {
            s3.headObject(HeadObjectRequest.builder().bucket(bucket).key(key).build());
            return true;
        } catch (S3Exception e) {
            if (e.statusCode() == 404) {
                return false;
            }
            throw e;
        }
    }

    /**
     * Puts each message of {@code from}'s conversation in {@code to}'s, at
     * the same time ({@code sentAt}), then deletes it. One whose time {@code
     * to} has already is left where it is.
     */
    @Override
    public int moveFeedback(String from, String to) {
        if (feedbackTable == null) {
            return 0;
        }
        var query = QueryRequest.builder()
                .tableName(feedbackTable)
                .keyConditionExpression("#c = :c")
                .expressionAttributeNames(Map.of("#c", "conversation"))
                .expressionAttributeValues(Map.of(":c", AttributeValue.fromS(from)))
                .consistentRead(true)
                .build();
        var moved = 0;
        for (var page : dynamo.queryPaginator(query)) {
            for (var item : page.items()) {
                var copy = new java.util.HashMap<>(item);
                copy.put("conversation", AttributeValue.fromS(to));
                try {
                    dynamo.putItem(PutItemRequest.builder()
                            .tableName(feedbackTable)
                            .item(copy)
                            .conditionExpression("attribute_not_exists(sentAt)")
                            .build());
                } catch (ConditionalCheckFailedException e) {
                    System.err.println("presence: a Feedback message of " + from + " at "
                            + item.get("sentAt").n() + " wasn't moved: " + to + " has one then");
                    continue;
                }
                dynamo.deleteItem(DeleteItemRequest.builder()
                        .tableName(feedbackTable)
                        .key(Map.of("conversation", item.get("conversation"), "sentAt", item.get("sentAt")))
                        .build());
                moved++;
            }
        }
        return moved;
    }

    /** Recognition labels' items: {@code label#<id>} (the model is {@code model}). */
    private static final String LABEL = "label#";

    @Override
    public int moveRecognition(String from, String to, long labeledAt) {
        if (recognitionTable == null) {
            return 0;
        }
        var query = QueryRequest.builder()
                .tableName(recognitionTable)
                .keyConditionExpression("#p = :p")
                .expressionAttributeNames(Map.of("#p", "profile"))
                .expressionAttributeValues(Map.of(":p", AttributeValue.fromS(from)))
                .consistentRead(true)
                .build();
        var moved = 0;
        var keys = new ArrayList<Map<String, AttributeValue>>();
        for (var page : dynamo.queryPaginator(query)) {
            for (var item : page.items()) {
                keys.add(Map.of("profile", item.get("profile"), "item", item.get("item")));
                if (!text(item, "item").startsWith(LABEL)) {
                    continue;
                }
                var copy = new java.util.HashMap<>(item);
                copy.put("profile", AttributeValue.fromS(to));
                copy.put("labeledAt", AttributeValue.fromN(Long.toString(labeledAt)));
                dynamo.putItem(PutItemRequest.builder().tableName(recognitionTable).item(copy).build());
                moved++;
            }
        }
        deleteAll(recognitionTable, keys);
        return moved;
    }

    /**
     * Detaches the live-sync IoT policy from the identity, then deletes it
     * from the pool ({@code DeleteIdentities}). Failures are logged with the
     * identity, to delete by hand, and answer false.
     */
    @Override
    public boolean deleteIdentity(String identityId) {
        liveSyncAllowed.remove(identityId);
        if (iot != null && iotPolicy != null && !iotPolicy.isBlank()) {
            try {
                iot.detachPolicy(DetachPolicyRequest.builder().policyName(iotPolicy).target(identityId).build());
            } catch (RuntimeException e) {
                // Not attached, or IoT failed: the identity goes anyway.
                System.err.println("presence: could not detach the live-sync policy from " + identityId + ": "
                        + Aws.cause(e) + ": " + e);
            }
        }
        try {
            var result = cognito.deleteIdentities(DeleteIdentitiesRequest.builder()
                    .identityIdsToDelete(identityId)
                    .build());
            if (result.hasUnprocessedIdentityIds() && !result.unprocessedIdentityIds().isEmpty()) {
                System.err.println("presence: Cognito didn't delete identity " + identityId + ": "
                        + result.unprocessedIdentityIds().getFirst().errorCodeAsString() + "; delete it by hand");
                return false;
            }
            return true;
        } catch (RuntimeException e) {
            System.err.println("presence: could not delete identity " + identityId + " (delete it by hand): "
                    + Aws.cause(e) + ": " + e);
            return false;
        }
    }

    @Override
    public int deleteFeedback(String identityId, String email) {
        if (feedbackTable == null) {
            return 0;
        }
        var query = QueryRequest.builder()
                .tableName(feedbackTable)
                .keyConditionExpression("#c = :c")
                .expressionAttributeNames(Map.of("#c", "conversation", "#s", "sentAt", "#e", "email"))
                .expressionAttributeValues(Map.of(":c", AttributeValue.fromS(identityId)))
                .projectionExpression("#c, #s, #e")
                .consistentRead(true)
                .build();
        var deleted = 0;
        for (var page : dynamo.queryPaginator(query)) {
            for (var item : page.items()) {
                var from = text(item, "email");
                if (email != null && (from == null || !from.strip().toLowerCase(Locale.ROOT).equals(email))) {
                    continue;
                }
                dynamo.deleteItem(DeleteItemRequest.builder()
                        .tableName(feedbackTable)
                        .key(Map.of("conversation", item.get("conversation"), "sentAt", item.get("sentAt")))
                        .build());
                deleted++;
            }
        }
        return deleted;
    }

    @Override
    public int deleteRecognition(String profileId) {
        if (recognitionTable == null) {
            return 0;
        }
        var query = QueryRequest.builder()
                .tableName(recognitionTable)
                .keyConditionExpression("#p = :p")
                .expressionAttributeNames(Map.of("#p", "profile", "#i", "item"))
                .expressionAttributeValues(Map.of(":p", AttributeValue.fromS(profileId)))
                .projectionExpression("#p, #i")
                .consistentRead(true)
                .build();
        var keys = new ArrayList<Map<String, AttributeValue>>();
        for (var page : dynamo.queryPaginator(query)) {
            for (var item : page.items()) {
                keys.add(Map.of("profile", item.get("profile"), "item", item.get("item")));
            }
        }
        return deleteAll(recognitionTable, keys);
    }

    /** The table is keyed {@code <profile>/<device>}: a scan finds the profile's (it's small). */
    @Override
    public int deleteStreamKeys(String profileId) {
        if (streamKeysTable == null || streamKeysTable.isBlank()) {
            return 0;
        }
        return deleteAll(streamKeysTable, scan(ScanRequest.builder()
                .tableName(streamKeysTable)
                .filterExpression("begins_with(#d, :p)")
                .expressionAttributeNames(Map.of("#d", "device"))
                .expressionAttributeValues(Map.of(":p", AttributeValue.fromS(profileId + "/")))
                .projectionExpression("#d")
                .consistentRead(true)
                .build(), "device"));
    }

    /** Codes are keyed by their hash: a scan finds the profile's (few, and they expire in minutes). */
    @Override
    public int deleteLinkCodes(String profileId) {
        if (codesTable == null || codesTable.isBlank()) {
            return 0;
        }
        return deleteAll(codesTable, scan(ScanRequest.builder()
                .tableName(codesTable)
                .filterExpression("#p = :p")
                .expressionAttributeNames(Map.of("#p", "profileId", "#c", "code"))
                .expressionAttributeValues(Map.of(":p", AttributeValue.fromS(profileId)))
                .projectionExpression("#c")
                .consistentRead(true)
                .build(), "code"));
    }

    /** The keys ({@code key}, the table's only key attribute) of every item {@code scan} finds. */
    private List<Map<String, AttributeValue>> scan(ScanRequest scan, String key) {
        var keys = new ArrayList<Map<String, AttributeValue>>();
        for (var page : dynamo.scanPaginator(scan)) {
            for (var item : page.items()) {
                if (item.get(key) != null) {
                    keys.add(Map.of(key, item.get(key)));
                }
            }
        }
        return keys;
    }

    /** Deletes each item by its key, one at a time (idempotent); how many. */
    private int deleteAll(String table, List<Map<String, AttributeValue>> keys) {
        for (var key : keys) {
            dynamo.deleteItem(DeleteItemRequest.builder().tableName(table).key(key).build());
        }
        return keys.size();
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }

    private static ProfileHandler.LinkCode linkCode(Map<String, AttributeValue> item) {
        Instant expiresAt;
        try {
            expiresAt = Instant.ofEpochSecond(Long.parseLong(item.get("expiresAt").n()));
        } catch (NumberFormatException | NullPointerException e) {
            expiresAt = Instant.EPOCH;
        }
        return new ProfileHandler.LinkCode(text(item, "profileId"), text(item, "createdBy"), expiresAt);
    }
}
