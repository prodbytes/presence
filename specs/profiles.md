# Profiles

> **Data belongs to a profile, not to a login.** A profile is the stable
> owner of a user's data: one folder in the user-data bucket, and roles.
> The ways its owner signs in are **subjects linked to the profile**. That
> can be one Google account or several, an Apple ID, even two from Google (for example
> `julio@gmail.com` and `julio@nu01.com`), and other providers later.
> People can change their email, add accounts or switch providers
> **without losing their data**, because none of it is keyed by the email
> or the provider's account.

## The rule

- **No sign-in, no profile.** While nobody is signed in (and in
  [DEV](execution-mode.md), where nobody can), the app has no profile
  (`null`). Events recorded then have none, and nothing syncs.
- **A sign-in finds the account's profile, or makes one.** The app asks
  `GET /api/auth/profile` (with rbacr's `GET /api/me` for the roles; see
  [Sign-in](sign-in.md)). If the token's **subject** is linked to a profile, the
  [auth API](auth-api.md) answers with it. If not, it creates a profile
  with a fresh ID, owned by the subject, and links it, so **every later
  sign-in finds the same one**.
- **Same account, same profile, on every device.** The profile is found
  by the subject, never by the device, so signing in with one account on a
  phone and a laptop gives both the same profile, the same folder and the
  same events.
- **At sign-in, the device's events get the profile.** Everything recorded
  here without a profile (signed out, while the sign-in was being
  answered, or before events had profiles) becomes the profile's, and
  syncs. See [Devices, users and places](devices-users-places.md#users).
- **A subject is the provider's issuer and `sub`**, `<iss>#<sub>`, e.g.
  `https://accounts.google.com#1234567890` or
  `https://appleid.apple.com#001234.abcd…`. That's the provider's stable
  account ID, never the email. The same account with a new email keeps its
  profile; another account with the old email gets its own. The same `sub`
  from another issuer is another subject. The APIs read it from the
  [session token](sessions.md)'s `idp` and `idp_sub` claims (`Caller`),
  never its own `iss` and `sub`, so the subjects profiles were linked by
  when the bearer was Google's ID token are the same.
- **Many subjects, one profile.** The links table maps each subject to one
  profile, and any number of subjects may point at the same profile. A
  subject joins another profile with a **link code** (below). A Cognito
  identity pool can't link accounts itself, since an identity holds only
  one login per provider, which is why the auth API keeps the links.
- **Everyone signed in has a profile,** whatever their roles. A user
  without `presence_user` (see [Membership](membership.md)) has one too.
- The anonymous route (`GET /api/auth/anonymous`) never creates or
  returns profiles, so nobody can make profile rows without signing in.

## Profile IDs

- Like [device IDs](devices-users-places.md#devices), a profile ID is two
  different adjectives and an **animal**, lowercase, joined by
  **underscores**: `automatic_paranoid_axolotl` (`ProfileId`), the same
  shape as a device ID (`automatic_paranoid_gadget`).
  - The two are separate namespaces: 191 animals are also device
    "things", so a profile and a device can have the same ID string.
  - Where both show, as in Settings, a label says which is which.
- The words:
  - the device ID's **1053 adjectives** and **1031 animals**
    (`presence_api_auth/AuthFunction/src/main/resources/presence/auth/`
    `adjectives.txt`, `animals.txt`), a-z only, each unique;
  - words that read as insults are left out;
  - that's about **1.14 billion** IDs, picked with a secure random
    generator.
- **No two profiles ever share an ID.**
  - A long list makes a repeat unlikely: about 1% odds among 5,000
    profiles.
  - The profiles table makes it impossible: a new profile is written only
    if its ID isn't taken (a conditional put).
  - A taken ID is replaced by a fresh one, up to 10 tries, before the
    sign-in fails.
- **Only the auth API makes profile IDs.** The app no longer makes one or
  sends one. The API still accepts `?profile=<id>` and uses it for a new
  profile if it's valid (`ProfileId.valid`) and free, but the app doesn't
  send it. **Squatting:** a profile ID is a name, not a secret, and
  whoever signs in first with a free one claims it. Someone who learns an
  install's ID before its first sign-in could claim it first; the install
  then simply gets a fresh ID at its sign-in, and the squatter owns an
  empty profile (data belongs to a profile only once signed in, and only
  through its credentials), so it's a nuisance, not a leak. Since the app
  no longer sends `?profile=`, it doesn't arise today; binding it to a
  device-held secret wasn't worth it for a parameter nothing sends.
- The profile ID is also the user identifier Cognito knows the profile by
  (its developer identity).

## The profile's folder and roles

- **Credentials** (`POST /api/auth/credentials`, `presence_user` only):
  - the API calls Cognito's `GetOpenIdTokenForDeveloperIdentity` for the
    profile's identity (developer provider `login.presence.profiles`, the
    profile ID as the user identifier);
  - the app trades that token for AWS credentials
    (`GetCredentialsForIdentity`; see [Cloud sync](cloud-sync.md#how));
  - the API also attaches the live-sync IoT policy to the identity
    (`iot:AttachPolicy`, idempotent; a failure is logged and doesn't fail
    the call), so its devices can use [live sync](live-sync.md) on their
    profile's own MQTT topics;
  - every subject of the profile gets the same identity, so the same
    folder;
  - the bucket policy is unchanged:
    `<bucket>/${cognito-identity.amazonaws.com:sub}/*`.
- **The identity is set once**, at the profile's first credentials or link
  code: Cognito makes it for the profile's developer identifier
  (`GetOpenIdTokenForDeveloperIdentity` without an identity, the profile ID
  as the login), so it's linked to the profile as it's made. After that
  the folder never changes (a conditional write), and the profile ID alone
  gets its tokens, for every account in the profile.
- **Profiles from before sessions** got the identity their owner's Google
  sign-in already had (`GetId` with the Google ID token, so data uploaded
  before profiles stayed put), linked to the profile ID beside that Google
  login. Every one of them was linked then, at its first credentials or
  link code, so they keep working with the profile ID alone. The auth API
  no longer sees Google ID tokens ([Sessions](sessions.md)), so a profile
  that never had an identity gets a new, empty one, not its owner's
  pre-profile Google identity (whose data is past the bucket's 365 days).
- **Roles:** a subject has its own roles (from rbacr, for its own email)
  plus the owner's **membership**, premium and Pro: `presence_user`,
  `presence_premium` and `presence_pro` when the **owner** (the subject
  that made the profile) has them in rbacr, never the owner's `presence_admin` or
  `presence_root`, which
  each account gets only from its own email. The auth API computes the
  shared part (`Roles.shared`, with its root rbacr token) and answers it
  as `shared` in `GET /api/auth/profile`; the app adds it to the roles
  rbacr gives the account itself (taking only `presence_user`,
  `presence_premium` and `presence_pro` from it). The profile routes apply the same. A
  `julio@gmail.com` linked to a `julio@nu01.com` profile is a
  `presence_user`; it administers only if its own email does. (A link
  code is a one-time secret any member can make; administration must not
  travel with it.)
- **The owner's email** is kept on the profile (`ownerEmail`, with its
  Workspace domain `ownerHd`, the token's `hd`, kept but no longer used
  for roles) only from a token whose `email_verified` is true, since
  linked subjects share the owner's membership through it: rbacr is asked
  about that email. A verified new email (or `hd`) replaces it when
  the owner signs in; an unverified one never does, and is never stored
  for a new profile or a link either. An `ownerEmail` kept before this
  rule from an unverified token is dropped when the owner signs in with
  that same email still unverified.

## Linking

1. Signed in with an account that has access, open the account sheet's
   **Linked accounts** and tap **Link another account**. A code such as
   `K7QF-M2XD` shows. It works once, for **10 minutes**.
2. Sign out, sign in with the other account, and open **Linked accounts**.
   It's in the account sheet, or, for an account without access yet, in
   the sign-up sheet ("Have access with another Google account? Link it").
   Enter the code and tap **Link this account**.
3. That subject joins the profile:
   - the sheet lists both accounts;
   - the roles are checked again, and Settings shows the new profile ID;
   - cloud sync starts over on the profile's folder.

- **An account with captures of its own is asked first.** When the
  joining account owns a profile whose cloud folder isn't empty, the link
  answers 409 with `"reason": "ownData"` and how many events the folder
  holds (`"events"`, counted up to 10,000, with `"more"` past that). The
  sheet asks, with that count, what becomes of them:
  - **Merge:** they move into the profile it joins, which then has the sum
    of both accounts' captures;
  - **Prune:** they're deleted, in the cloud and on this device, and the
    account joins with nothing;
  - **Cancel:** nothing is linked, and the code still works.

  The choice goes back as `?data=merge` or `?data=prune` with the same
  code. See [Merging or pruning](#merging-or-pruning).

- **Codes:**
  - 8 characters from 32 that don't look alike (no I, O, 0 or 1), so 40
    bits; typed in any case, with or without the dash;
  - stored only as their SHA-256, deleted when used: a link checks the
    code is there (a consistent read), then the refusals below, and only
    then uses it up with a conditional delete, so a refused link (409)
    leaves the code for another try, and two links with one code can't
    both succeed;
  - they expire by DynamoDB TTL, and are checked on use, since TTL
    deletion lags;
  - both code routes are throttled to 1 request a second (burst 5).
- **Refused (409)** when the joining subject owns its profile and:
  - other subjects are linked to it (`"reason": "linked"`);
  - that profile has cloud data and the link doesn't say what becomes of
    it (`"reason": "ownData"`, above). Its folder isn't empty; one without
    an identity has none.

  A subject linked to another profile (not its owner) can move. A wrong,
  used or expired code answers 404, before anything is made for the
  caller.

## Merging or pruning

A link with `?data=merge` or `?data=prune`, from an account whose own
profile has cloud data (`ProfileHandler.join`):

- **The code is used up first.** The profile is then marked as
  **joining** the code's profile (`joinTarget` and `joinData` on its row,
  set once), and its unused link codes are deleted, so nobody joins a
  profile that's going. Making a code for it answers 409 (`"reason":
  "joining"`).
- **The folder, a request at a time.** Merge moves every object of the
  account's folder into the target's at the same path; prune deletes
  them. A request works for up to 20 seconds (as [account
  deletion](account-deletion.md)); until the folder is empty it answers
  202 `{"joining", "data", "objects", "complete": false}`. The account is
  still in its own profile meanwhile, and the listing says so
  (`"joining": {"profile", "data"}`). The app asks again (up to 30
  times), with or without the code: a join under way carries on,
  whatever the body or `data` say.
- **A move is S3's own copy** (`CopyObject` within the bucket, 16 at a
  time, then `DeleteObjects`). No bytes pass through the function, and
  each copy is written now, so a device of the target that hasn't yet
  purged what's older than the [encryption marker](encryption.md) leaves
  it alone. What the target has already of its own is kept, and the
  account's copy deleted: a device's settings (`devices/<id>/settings.json`,
  where the same device was in both) and the marker. A marker the
  target lacks is copied first, so nothing moved is older than it. A
  streamer's chunks waiting to be searched (`ingest/`) are deleted, not
  moved: a new `.ingest.json` would start the cloud detector on a chunk
  that may not be there yet. Media stay readable: each device's media key
  is in its settings, which move with them.
- **Then the rest, and the link.** Merge moves the account's Feedback and
  Help messages into the target's conversation (one at a time the target
  has already stays put) and its cloud recognition labels to the target,
  as labeled now, so the target's next [training check](cloud-recognition.md)
  counts them; its model is deleted. Prune deletes both. Then its Cognito
  identity (and live sync's IoT policy), its devices' stream keys and
  its link codes go, the account is linked to the target, and, last, its
  profile row is deleted: until then a retry finds the join and finishes
  it. The answer is the listing. Nobody signs out.
- **A target that's gone** (its owner deleted it meanwhile) ends the join:
  404, the mark is removed, and the account keeps its profile with what's
  left in it. What already moved went with the target.
- **On the device** (`_joinedProfile` in
  [main.dart](../presence_app/lib/main.dart)), before the roles are
  checked again: merge gives the target every event of the old profile
  here, whichever device or account recorded it (`Persistence.moveProfile`),
  since its folder is the target's now; prune deletes them
  (`Persistence.deleteProfile`, as [account deletion](account-deletion.md)).
  The device then uploads its events into the target's folder, as for
  any new folder.
- **Interrupted:** the sheet shows "Linking isn't finished" with
  **Finish linking**, after the app's 30 rounds or whenever it opens with
  a join under way.

## Unlinking

- **Linked accounts** lists the profile's subjects: the owner first,
  marked **Owner**, then **This account**. Every account but the owner has
  an **Unlink** button, available to any member.
- An unlinked subject loses the owner's membership. Its next sign-in gives it a
  new profile of its own, with a new folder.
- **Deleting an account** ([Account deletion](account-deletion.md)) also
  unlinks a linked account (from that account, with its own Feedback
  messages); the owner's deletes the whole profile and unlinks everyone.
  Either way the deleted accounts' sign-ins end: their sessions, and Sign
  in with Apple's tokens at Apple ([Sessions](sessions.md#sign-in-with-apples-revocation)).

## Routes

| Route | Who | Answer |
|---|---|---|
| `POST /api/auth/credentials` | `presence_user` (body: this device's ID, or empty) | `{"identityId", "token", "deviceLimit", "devices", "tier"}`: the token tagged `tier` `premium` (Premium and Pro) or `free`; the device added to the profile's `devices`; 403 `{"reason": "deviceLimit", "deviceLimit", "devices"}` and no token for a device past the plan's limit ([Plans](premium.md#devices)) |
| `GET /api/auth/profile` | any verified account | `{"profile", "shared", "accounts": [{email, owner, current}]}`: the subject's profile, made at its first sign-in (`?profile=` is ignored); `shared`, what it shares from the owner (`[]` for the owner); `joining` `{"profile", "data"}` while the owner's join of another isn't done |
| `POST /api/auth/profile/link-code` | `presence_user` | 201 `{"code": "ABCD-EFGH", "expiresAt"}` |
| `POST /api/auth/profile/link` | any verified account (body: the code; `?data=merge` or `prune` for an account with its own cloud data) | the listing; 202 `{"joining", "data", "objects", "complete": false}` while a merge or prune isn't done; 404; 409 with `reason` `linked` or `ownData` (with `events`, `more`) |
| `POST /api/auth/profile/unlink` | a member (body: the email) | the listing, or 404, or 409 for the owner |
| `POST /api/auth/profile/devices/remove` | `presence_user` (body: a device ID) | `{"deviceLimit", "devices"}`: the device taken off the profile's list |
| `POST /api/auth/account/delete` | any verified account (body: its profile ID) | `{"deleted": "profile" \| "account" \| "nothing", …, "complete"}`: the owner deletes the whole profile, a linked account leaves it (202 while the folder is still being deleted; 409 for another profile ID); see [Account deletion](account-deletion.md) |

- The profile routes need a verified email. A Cognito or DynamoDB failure
  answers 502 `{"error": "the profile service failed", "cause",
  "requestId"}`: `cause` is the AWS service, the operation that failed
  (the SDK client's method in the stack trace, when it's there), error
  code and HTTP status (`CognitoIdentity GetId: AccessDeniedException
  (HTTP 400)`), or the exception's type for other failures. An
  `UnknownOperationException`, which AWS itself never answers to the SDK,
  adds "the endpoint doesn't implement it: a local AWS emulator (Floci, in
  the local stack) has no <service>, so this works only against AWS
  (production)".
  `requestId` is the Lambda request ID, which finds the full error in the
  function's log (`presence: <route> failed (request <id>): <cause>:
  <exception>`). AWS's message, which names ARNs, isn't sent. Without an
  identity pool and bucket (locally, by default), every profile route but
  the listing answers 503.

## Where it's kept

DynamoDB tables in the auth API's stack. They're on-demand and encrypted,
the first two have point-in-time recovery and are kept if the stack is
deleted, and the contents live only in AWS.

| Table | Key | Attributes |
|---|---|---|
| `ProfilesTable` | `id` (the profile ID) | `createdAt`, `lastSignInAt` (epoch ms), `ownerSubject`, `ownerEmail` (verified only), `ownerHd`, `identityId`, `devices` (device IDs in the order they came, at most 50), `joinTarget` and `joinData` (while its owner merges or prunes into another) |
| `ProfileSubjectsTable` | `subject` (`<iss>#<sub>`); index `profile` by `profileId` | `profileId`, `email` (lowercase), `linkedAt` (epoch ms) |
| `LinkCodesTable` | `code` (its SHA-256) | `profileId`, `createdBy`, `expiresAt` (epoch s, TTL) |

- **Finding:** a consistent read of the subject's link. A found profile's
  `lastSignInAt` is updated, which also returns the profile, and the
  profile row is recreated if a link names one that's missing.
- **Creating:** the new profile is put first, only if its ID is free.
  Then comes the link, only if the subject has none. If two first sign-ins
  of the same subject race, the first link wins and the other sign-in
  reads it, so both get the same profile. The loser's new profile is left
  unused.
- **Least privilege:**
  - the profile function (`ProfileFunction`) may get, put, delete and
    query links, get, put, update and delete profiles, and get, put,
    delete and scan link codes;
  - it may also call `GetOpenIdTokenForDeveloperIdentity` and
    `DeleteIdentities` on this pool only, and `s3:ListBucket` on the
    user-data bucket, to see whether a folder is empty;
  - to [merge](#merging-or-pruning), `s3:GetObject` and `s3:PutObject` on
    any key of the bucket (`CopyObject`, `HeadObject`): like
    `s3:DeleteObject`, IAM can't narrow it to folders known only at run
    time, so the function copies only from the caller's own profile's
    folder into the one its link code named (both identity-shaped);
    and `PutItem` on the recognition and Feedback tables, for the labels
    and messages it moves;
  - for [account deletion](account-deletion.md#least-privilege) it may
    delete the bucket's objects (only the caller's own profile's folder,
    by its code), scan stream keys, and query and delete the profile's
    recognition items and Feedback messages.
- **Identity pool** ([presence_infra/identity.yaml](../presence_infra/identity.yaml)):
  `DeveloperProviderName: login.presence.profiles`, which can't be changed
  once set. Adding it to an existing pool keeps the pool and its identity
  IDs ("update requires: no interruption"). Google stays a login
  provider, for identities made before profiles (the API no longer calls
  `GetId`).
- Locally, Floci gets the same routes
  ([05-auth-api.sh](../presence_floci/init/ready.d/05-auth-api.sh)).

## In the app

- `RolesService.profile`
  ([lib/auth/roles_service.dart](../presence_app/lib/auth/roles_service.dart))
  is the profile the auth API answered the signed-in account with. It's
  null signed out, in DEV, and from a sign-in until the API answers.
  Another account drops the last one's at once. A failed check of the same
  account keeps it. It isn't stored: each launch asks the API again.
- **Events:** every event saved while there's a profile gets it
  (`AppEvent.profileId`). When the profile arrives, the events without one
  become its (`Persistence.claimForProfile`); see [Devices, users and
  places](devices-users-places.md#users).
- **Moving to another profile** (the signed-in account linked to, or
  moved into, another profile while signed in): the events this device
  recorded for that account in the profile before, and that **never went
  up** to the cloud (no upload of their JSON in the `synced` store), become
  the new profile's too, so they aren't stranded where the account no
  longer looks (the Events tab shows only the current profile's). Those
  already uploaded stay the old profile's: its folder and its other
  members have them, and the app doesn't copy one profile's data into
  another's folder. Other devices' and other accounts' events stay too.
  Signing out and in again isn't a move: nothing of another profile's
  comes along then. The app passes the profile before only when the same
  account's profile changes ([main.dart](../presence_app/lib/main.dart),
  `_onProfileChanged`).
- **Cloud sync follows the profile at once:** a pass under way when the
  account signs out or moves stops at its next step; it never stamps,
  stores or uploads one profile's events as another's (see [Cloud
  sync](cloud-sync.md#when)).
- **Settings shows it**, as **Profile** `huge_wavy_darter` under the
  device ID, or *none until signed in*; see [Settings screen](settings.md).
  The [account sheet](sign-in.md) shows it with the profile's devices.
- `CognitoCredentials` ([lib/cloud/cognito.dart](../presence_app/lib/cloud/cognito.dart))
  asks `POST /api/auth/credentials`, then `GetCredentialsForIdentity`.
  A 401 from the API shows as "Sign in again to resume uploads". Callers
  asking at once share one fetch.
- `ProfileClient` ([lib/auth/profile_client.dart](../presence_app/lib/auth/profile_client.dart))
  and `LinkedAccountsSheet` ([lib/auth/linked_accounts_sheet.dart](../presence_app/lib/auth/linked_accounts_sheet.dart))
  handle linking. After a link or unlink, `RolesService.refresh()` checks
  again, and `CloudSync.reconnect()` drops the credentials and starts over,
  as for a new user. A link refused for the account's own data throws
  `LinkHasOwnData`; `ProfileClient.join` sends the choice (`LinkData`) and
  asks again while the answer is 202; `ProfileClient.listing` gives the
  join under way (`PendingJoin`).

## Verified

- `ProfilesTest` (JUnit, 13 tests):
  - a first sign-in creates a profile and the next finds it;
  - the subject, not the email, finds it, and a linked subject shares it;
  - a race keeps the first link;
  - a link whose profile is missing gets it back;
  - taken IDs are skipped, and the sign-in fails after 10;
  - a requested ID (which no route sends any more) is used when valid
    and free; a linked subject keeps its own whatever is sent;
  - the ID format and word lists;
  - no subject, no profile;
  - a sign-in finds or makes the profile (users without roles too), and
    the anonymous route makes none;
  - only a verified email is kept as the owner's (with its `hd`), an
    unverified one never replaces it, and one kept unverified before is
    dropped.
- `ProfileTest` (JUnit, 37 tests):
  - an existing user keeps the identity they have; a profile without one
    gets one made for it;
  - credentials need `presence_user`;
  - a linked subject gets the same identity and the owner's membership
    only, and the listing says what it shares (`shared`), nothing for the
    owner; the listing makes the profile at the first sign-in;
  - only membership and premium are shared (an admin owner's too), from a
    verified caller, and not from an owner rbacr gives nothing;
  - the owner's new email is kept;
  - a refused link leaves the code usable;
  - codes are single-use, expire, are well-formed, and are stored only as
    hashes;
  - only members make codes;
  - a subject with its own data isn't linked without a choice, and the
    refusal says how many events it has;
  - merging moves its folder, Feedback and labels into the target and
    deletes its profile and identity, signing nobody out; pruning deletes
    them;
  - a big merge carries on over requests, without the code, the listing
    saying so and no code made meanwhile; a join whose target went ends
    and keeps what's left; `data` is only merge or prune; an account
    without data joins whatever it says;
  - a profile with linked subjects can't join another, but a linked
    subject can move;
  - unlinking never removes the owner, and an unlinked subject gets a new
    profile;
  - the listing, 503 without cloud sync, and unverified emails.
- `ProfileBackendTest`: a move copies every object into the target and
  deletes it, keeps the target's settings and marker, drops `ingest/`,
  copies a missing marker first, stops when its time is up, and only
  between identities' folders; events are counted up to a maximum; a
  merged profile's Feedback and labels move.
- Flutter:
  - `roles_test.dart`: no profile signed out or in DEV; a sign-in gets the
    account's (without access too), with nothing sent; two devices of the
    same account get the same one; a failed check keeps it, and another
    account drops it at once;
  - `add_device_test.dart`: Settings shows the profile, or *none until
    signed in*;
  - `persistence_test.dart`: events recorded signed out get the profile
    at sign-in and upload with it; after a sign-out new events have none
    and stay local until the next sign-in; another profile's or user's
    events aren't taken;
  - `cloud_sync_test.dart`: nothing syncs until the API answers with a
    profile; only its events go up; fetched events become its;
  - `profile_test.dart`:
    - the credentials exchange, reused while valid, and 401 versus 403;
    - `reconnect` switches folders;
    - linking with a code, making a code, unlinking, and a refused link;
  - `link_own_data_test.dart`: the refusal's count, the choice sent and
    asked again while 202, the listing's join under way;
    `Persistence.moveProfile`; in the app, Merge brings this device's
    events along, Prune deletes them, Cancel links nothing, and a join
    not finished offers Finish linking (also when the sheet opens).
- Floci: the stack deploys with the tables, the function and its routes.

## Known limitations

- **Locally, no Cognito:** Floci (the local AWS) has no Cognito
  Identity, so the local auth API runs `LocalCloudBackend`: made-up
  identities and credentials for Floci's bucket (see [Local
  cloud](local-cloud.md)). Production calls AWS.

- **A merge isn't atomic.** Until it's done the account's data is split
  between the two folders; the target's members see what has moved. Another
  device of the account still in the old profile can upload into its folder
  until its credentials (an hour) end; what comes after the last request's
  check stays there, with no profile, until the bucket's 365 days.
- **Only an owner with no linked accounts merges or prunes:** a profile
  others are linked to is still refused (unlink them first).
- A merged profile's streamers stop: their stream keys go with it. Add
  them again to the profile joined.
- Roles are still per email (in rbacr), and so are subscriptions
  (at nu01.com). Linked subjects share the owner's membership and premium only.
- Google stays a login provider of the pool. An account can therefore
  still get credentials straight from Cognito for its own Google
  identity's folder, without the roles check, as before profiles. Remove
  it once every account has a profile with an identity.
- Events recorded signed out on a shared device go to whoever signs in
  next, not necessarily who recorded them.
- With the auth API unreachable at launch, a restored session has no
  profile until it answers: events recorded meanwhile wait, and get it
  then.
- Any Google account or Apple ID can create a profile by signing in (one per subject;
  `GET /api/auth/profile` is throttled to 20 requests/s, burst 50). A lost race
  leaves one unused profile row. Profiles are deleted only by their
  owner's [account deletion](account-deletion.md); unused rows stay.
- A linked subject's email in the links table is the one it had when it
  linked.
