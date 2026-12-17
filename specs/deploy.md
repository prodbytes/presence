# Production deploy

Pushing a **`*GA` tag** (`bash scripts/release-ga.sh`, `X.Y.Z-GA`) deploys
that version to **https://presence.nu01.com**. The
[Deploy workflow](../.github/workflows/deploy.yml) runs
[scripts/deploy.sh](../scripts/deploy.sh). The [Release
workflow](release.md) runs on the same tag and publishes the binaries.

## What runs where

One CloudFront distribution serves the whole site, laid out like the local
[Floci distribution](local-cdn.md):

| Path | Origin |
|---|---|
| `/` | S3 `index.html`, the [site index](site-index.md), which redirects to `/app/` |
| `/privacy`, `/tos`, `/delete-account` | S3 `privacy/index.html`, `tos/index.html` and `delete-account/index.html` (a CloudFront Function, `<stack>-pages`, maps them): the [legal pages](legal.md) |
| `/app/*`, `/app` | S3 `app/`: the Flutter web build (`--base-href /app/`). A CloudFront Function redirects `/app` to `/app/` and maps directory URIs to `index.html` |
| `/api/payments/*` | The [payments API](payments-api.md)'s own HTTP API (`presence_api_payments`, stack `presence-payments`; origin `payments`), matched before `/api/*`. Not cached, every viewer header but `Host` forwarded |
| `/api/*` | The [auth API](auth-api.md)'s HTTP API (no origin path). Not cached, with every viewer header but `Host` forwarded, `Authorization` included |
| `/health` | The [health check](health-check.md)'s own HTTP API (`presence_health`, stack `presence-health`; origin `health`), public, not cached |

- **Infrastructure as code:**
  - [presence_infra/user-data.yaml](../presence_infra/user-data.yaml) and
    [identity.yaml](../presence_infra/identity.yaml), stacks
    `presence-user-data` and `presence-identity`: the bucket and identity
    pool for [cloud sync](cloud-sync.md), and the IoT policy for [live
    sync](live-sync.md) (`presence-live-sync`).
  - [presence_infra/site.yaml](../presence_infra/site.yaml), stack
    `presence-web`: an ACM certificate for `presence.nu01.com`
    (DNS-validated in the `nu01.com` zone), a private S3 bucket readable
    only by the distribution (OAC), the distribution (HTTP/2 and HTTP/3,
    HTTPS only, TLS 1.2+, its own [response headers
    policies](#response-headers) with a Content Security Policy), Route
    53 A/AAAA aliases. `/health` ([health check](health-check.md)) is
    monitored by the central `nu01-monitor` stack (nu01 repo), which
    emails `julio+health@nu01.com` when it fails; the site stack no
    longer has a Route 53 health check, alarm or email topic. The
    certificate and distribution carry the tag `presence:stage` (`Stage`:
    `prod`), which the deploy role is scoped by.
  - [presence_api_auth/template.yaml](../presence_api_auth/template.yaml)
    and [presence_health/template.yaml](../presence_health/template.yaml)
    (SAM), stacks `presence-auth-api` and `presence-health`: the
    [auth API](auth-api.md) and the [health check](health-check.md),
    which imports the auth API's table exports.
  - [presence_api_payments/template.yaml](../presence_api_payments/template.yaml)
    (SAM), stack `presence-payments`: the [payments API](payments-api.md)
    (the Premium plans' Stripe Payment Links, and App Store and Google
    Play purchases) and its table.
  - [presence_ingest/template.yaml](../presence_ingest/template.yaml)
    (SAM), stack `presence-ingest`: the [streamer](streamer.md#cloud-detection)'s
    cloud detector, a Python Lambda the user-data bucket notifies of each
    job (`IngestFunctionArn` on `user-data.yaml`).
  - [presence_sh/template.yaml](../presence_sh/template.yaml), stack
    `presence-sh`: https://sh.presence.nu01.com, the
    [install URL](install-url.md), deployed after the site by
    [scripts/deploy-sh.sh](../scripts/deploy-sh.sh).
  - Everything is in `us-east-1`, in the account recorded in the private
    repo (`setec-astronomy`, `presence.nu01/README.md`).
  - **Cost-allocation tags:** every stack is deployed with the stack tags
    `project=presence` and `tenancy=GA` (`presence-github-deploy`:
    `tenancy=shared`), which
    CloudFormation copies to each taggable resource, so Cost Explorer
    splits costs by project and tenancy. They're in addition to
    `presence:stage`. Both keys are **active cost-allocation tags** (Billing,
    activated 2026-10-15 with `aws ce update-cost-allocation-tags-status`,
    and backfilled from 2025-11-01 with `aws ce
    start-cost-allocation-tag-backfill`): Cost Explorer only splits by a tag
    once it's active. Other projects in the account use the same keys, each
    with its own `project`. Usage no resource carries (IoT messages, data
    transfer, DNS queries) stays untagged. See [Cost report](cost-report.md).
  - **Log retention: 30 days.** Each Lambda function of the auth API
    (auth, session, profile, the three recognition ones), payments,
    health and ingest stacks logs to a log group its stack declares
    (`<Function>Logs`, `AWS::Logs::LogGroup`, `RetentionInDays: 30`),
    named `/aws/lambda/<stack>-<Function>` and set as the function's
    `LoggingConfig.LogGroup`. Not `/aws/lambda/<function name>`: Lambda
    made those on first run, so they exist, and a LogGroup with an
    existing group's name fails to create (and so the deploy). The new
    names have no random suffix, so they're new. The old implicit groups
    get no new logs; they keep what they had, with no retention, until an
    administrator deletes them or sets theirs (`aws logs
    put-retention-policy --retention-in-days 30`, a one-time step). The
    names are under `/aws/lambda/<prefix>-*`, which the stage's
    permissions boundary already lets the functions write.
- **Content:** files are uploaded with `Cache-Control: no-cache`, because
  Flutter's web files aren't content-hashed, and every deploy invalidates
  `/*`. Unknown paths return 404 (the bucket policy allows `ListBucket` for
  the distribution).
- **`scripts/deploy.sh`** first checks that the stage's permissions
  boundary and SAM artifact bucket exist (from `presence-github-deploy`,
  see [GitHub access](#github-access)), then deploys `user-data.yaml` and
  `identity.yaml` ([cloud sync](cloud-sync.md), with `Stage` for [live
  sync](live-sync.md)'s topics), and looks up the account's AWS IoT data
  endpoint (`aws iot describe-endpoint --endpoint-type iot:Data-ATS`). It
  then builds the web app for `/app/` (`make web` with
  `WEB_BASE_HREF=/app/`), with the version from the tag, the identity pool
  and bucket IDs, the IoT endpoint (`IOT_ENDPOINT`) and the stage's
  rbacr (`RBACR_URL`, `RBACR_SYSTEM`, which it exports for
  `scripts/dart-defines.sh`; never the token: the app asks rbacr with the
  user's own token, see [Configuration](configuration.md)). After that it
  deploys the [auth API](auth-api.md) with SAM (with `IotPolicyName`, the
  live-sync policy it attaches to each identity; `DomainName`, which makes
  the [session](sessions.md) issuer `https://<site>`, checked
  against the stack's `SessionIssuer` output; on a stage whose site
  doesn't serve that issuer's `/.well-known/openid-configuration` yet, it
  deploys first with `SessionAuthorizer=bootstrap`, copies the auth API's
  issuer documents to the site's bucket (every deploy does), and deploys
  again with `on` once they're served, see
  [Sessions](sessions.md#the-authorizers); and Sign in with Apple's
  `APPLE_CLIENT_IDS` and, when set, its key: `APPLE_TEAM_ID`,
  `APPLE_SIGNIN_KEY_ID`, `APPLE_SIGNIN_KEY_PARAMETER`, also repository
  variables in CI; the parameter must be under `/presence/`) and the
  [health check](health-check.md) (`presence_health`, stack
  `<prefix>-health`, with `AuthStackName`, the release as `Version`, the
  same OIDC client, pool and bucket, rbacr's URL but not its token, and
  the stage's boundary). The health check imports the auth API's table
  exports, so an existing health stack is deployed **before** the auth
  API (it stops importing what the auth API drops; CloudFormation refuses
  to remove an imported export) and a new stage's **after** it; once per
  run. Before them, after the user-data and identity stacks, the
  streamer's cloud detector: its model (`scripts/models.sh`, checked by
  SHA-256), the `<prefix>-ingest` stack (with the bucket and the
  boundary), then the user-data stack again with its function as
  `IngestFunctionArn` (the bucket's notification, which needs the
  function's permission first) when that changed. Then the [payments API](payments-api.md) (`presence_api_payments`,
  stack `<prefix>-payments`, with the session issuer (its JWT
  authorizer's), the boundary, rbacr's
  URL, token and system, and `STRIPE_MONTHLY_LINK` and
  `STRIPE_YEARLY_LINK` as its default links: from the environment, else
  `.env`, else the links in `deploy.sh`; each must be empty or an HTTPS
  link on stripe.com; and for store purchases `RBACR_GRANT_TOKEN`,
  `GOOGLE_PLAY_SECRET` and `STORE_ALLOW_SANDBOX`, off while the grant
  token is unset; see [Payments API](payments-api.md#deploying)). Then `site.yaml` (with the three APIs' domains), uploads, invalidates, and **smoke-tests the live site**:
  `/app/version.json` must report the tag's version, `/` must be the index
  page, `/app/` must answer, `/privacy`, `/tos` and `/delete-account`
  must be the [legal pages](legal.md) (by their titles), and `/api/auth/profile` and
  `/api/payments/links` must refuse a request without a token (401), and `/api/auth/anonymous` must answer exactly
  `{"mode":"RBAC","roles":["presence_anonymous"],"settings":{"oidc":true,"aws":true,"rbacr":true}}`,
  `/.well-known/openid-configuration` must name the issuer
  `https://<site>` (and its `jwks_uri`) and `jwks.json` hold an
  RSA key,
  and `/health` must answer `"status":"ok"` with this release's
  `"version"` (see [Health check](health-check.md)); and, once the APIs
  enforce the origin secret, the auth API's and the health check's own
  `execute-api` hosts must answer 403 ([Origin check](origin-check.md)).
  It retries for up to 10 minutes. A page's text is looked for in the
  whole page (`page_has`: `grep` without `-q`): one that stops at the
  first match closes the pipe while `curl` still writes ("Failed writing
  body"), and under `pipefail` a page that's fine then fails, whenever it
  arrives in more than one piece.
- **The origin secret** (`ORIGIN_SECRET`, or derived from `RBACR_TOKEN`
  and the stage) goes to `site.yaml` every deploy, and to the three API
  stacks only once the site already sends it (its `OriginVerified`
  output), so the APIs enforce it from the deploy after it's first sent
  ([Origin check](origin-check.md)).
- **On failure** (any step, the smoke test included), `deploy.sh` prints
  the version that was live before it started (read from
  `/app/version.json` at the start), the version live now, and how to put
  the previous one back: re-running the Deploy workflow for its tag
  (`gh run list --workflow deploy.yml --branch <X.Y.Z-GA>`, then `gh run
  rerun`), or by hand `git checkout <tag> && TAG=<tag> bash scripts/deploy.sh`. A
  failed stack update rolls itself back; the content upload isn't undone,
  so the redeploy is what restores it.

## GitHub access

- The workflow has no AWS keys. It exchanges GitHub's OIDC token for
  the `presence-github-deploy` role, from
  [presence_infra/github-deploy.yaml](../presence_infra/github-deploy.yaml),
  whose ARN is the repository variable `AWS_DEPLOY_ROLE_ARN`.
- The role trusts only `*GA` tag runs, so the job has no `environment:`,
  which would change that subject. The repository uses GitHub's **immutable
  OIDC subject claims** (`use_immutable_subject`), so tokens identify it
  as `repo:prodbytes@<owner id>/presence@<repo id>:ref:…` rather than
  `repo:prodbytes/presence:ref:…`; the role trusts both forms
  (`GitHubImmutableRepository` and `GitHubRepository`).
- Before deploying, the workflow checks out full history and refuses a
  commit that isn't on `main` (`git merge-base --is-ancestor <commit>
  origin/main`); see [Release builds](release.md#release-trust).

### Permissions, per stage, from one definition

`github-deploy.yaml` uses `Fn::ForEach` (the `AWS::LanguageExtensions`
transform) over the stage prefixes, of which there's one, `presence`
(prod): the policies differ by stage only in prefix, `presence:stage` tag
value and domain. For the stage it makes:

- **`<prefix>-github-deploy-stacks`** (managed policy): CloudFormation on
  `<prefix>-*` stacks and the `Serverless` and `LanguageExtensions`
  transforms; S3 on `<prefix>-*` buckets; the Lambda actions
  CloudFormation's function and permission handlers call (no `lambda:*`,
  no `InvokeFunction`) on `<prefix>-*` functions; the EventBridge rules
  of the recognition functions' warm-up schedules (`<prefix>-*` rules:
  put, delete, describe, enable, disable, targets, tags); the HTTP API; DynamoDB
  `<prefix>-*` tables (TTL included); `<prefix>-*` IoT policies and the IoT
  endpoint lookup ([live sync](live-sync.md)); and IAM on `<prefix>-*`
  roles:
  - `CreateRole`, `PutRolePolicy`, `PutRolePermissionsBoundary`,
    `UpdateRole`, `UpdateRoleDescription` and `AttachRolePolicy` only when
    `iam:PermissionsBoundary` is the stage's boundary, and
    `AttachRolePolicy` only for `AWSLambdaBasicExecutionRole`
    (`iam:PolicyARN`), the one managed policy the stacks attach;
  - `PassRole` only to `lambda.amazonaws.com` and
    `cognito-identity.amazonaws.com`;
  - denied: anything on the `presence-github-deploy*` roles or the
    `presence-github-deploy` stack, `DeleteRolePermissionsBoundary`
    anywhere, and changing the artifact buckets' settings.
- **`<prefix>-github-deploy-logs`**: the functions' log groups:
  create, delete, retention and tags on `/aws/lambda/<prefix>-*`, and
  `logs:DescribeLogGroups` (read-only, any group, as CloudFormation's
  handler lists them). Its own policy since the other two are near IAM's
  6,144-character limit. **An administrator deploys the updated
  `presence-github-deploy` stack before the next release** (as for any
  change to it); without it, the stacks' new log groups fail to create.
- **`<prefix>-github-deploy-edge`**: the former [health check](health-check.md)'s
  Route 53 health checks, `<prefix>-*` alarms and SNS topics (kept only
  so the next deploy can delete them; to be dropped after it); DNS records
  only for the stage's domain and names under it
  (`route53:ChangeResourceRecordSetsNormalizedRecordNames`: prod
  `presence.nu01.com` and `*.presence.nu01.com`, which covers
  `sh.presence.nu01.com` and validation records); and the resources
  that have no name to scope by, through their **`presence:stage` tag**:
  - CloudFront distributions (update, delete, invalidate) and ACM
    certificates (delete, update options) only with the stage's tag;
    Cognito identity pools (update, delete) likewise;
  - tagging only with the stage's tag and only resources with that tag or
    none yet (a new one), or only the cost-allocation tags (`project`,
    `tenancy`) on the stage's own (one `CostTags` statement for the
    distribution, certificate and pool, on `*` scoped by those
    conditions); untagging never removes `presence:stage`;
  - CloudFront functions by name (`<prefix>-*`), tagging them too (the
    cost-allocation tags);
  - creating distributions, functions, certificates, pools, origin access
    controls and response headers policies, and reading CloudFront, ACM
    and pools, stay account-wide (nothing existing is changed by them).
- **`<prefix>-app-boundary`**, the **permissions boundary** every role the
  stage's stacks create must carry (the auth API's function roles, the
  identity pool's authenticated role): the functions' logs
  (`/aws/lambda/<prefix>-*`), the `<prefix>-*` tables, the
  `<prefix>-user-data-*` bucket, the stage's identity pool (by tag;
  `IfExists`, so it can't break sign-in if Cognito leaves the key out),
  `GetId`, `iot:AttachPolicy` and `iot:DetachPolicy`, deleting an
  identity of the stage's pool (`cognito-identity:DeleteIdentities`, for
  [account deletion](account-deletion.md)), live sync on
  `presence/<stage>/*` topics, and reading the stage's own Secrets Manager
  secrets, named `<prefix>/…` (`StageSecrets`: the Google Play service
  account's key for [store purchases](payments-api.md#store-purchases)).
  Changing it means updating the
  `presence-github-deploy` stack by hand. `scripts/deploy.sh` passes it to `identity.yaml` and the auth API
  (`PermissionsBoundary`; SAM's `Globals.Function.PermissionsBoundary`).
  So a deploy can't create a role reaching past the stage's own
  resources.
- **`<prefix>-sam-artifacts-<account>`**, the stage's **SAM artifact
  bucket** (private, encrypted, objects expire after 30 days).
  `scripts/deploy.sh` runs `sam deploy --s3-bucket <it> --s3-prefix
  <stack>`; `samconfig.toml` no longer sets `resolve_s3`, so SAM's shared
  `aws-sam-cli-managed-default` bucket, which other roles could write, is
  no longer used (or allowed). Its settings are the administrator's.

The role's `presence-*` prefix also covers `presence-sh`.

### What the role can't be scoped to

What the deploy role can still reach beyond Presence's own resources, in
the shared account:

- **HTTP APIs:** API Gateway HTTP APIs have only IDs; `/apis/*` stays
  account-wide, so the role could change another project's API (routes,
  integrations). Tag-based conditions on API Gateway's sub-resources
  weren't adopted (they'd need every route and integration tagged).
- **Origin access controls and response headers policies:** only IDs and
  no tags, so the role could update or delete any in the account.
- **`cognito-identity:SetIdentityPoolRoles`** has no resource to scope:
  the role could set any pool's roles, though only to `presence-*` roles
  (`PassRole`).
- **Route 53 health checks** have no names: the role can change any
  (until those permissions are dropped).
- `iot:DescribeEndpoint`, `cloudformation:ListExports` and creating the
  untaggable CloudFront resources are account-wide (read-only or new
  resources).
- The account also holds other projects' stacks; the role is kept to
  Presence's names, tags and records.

### Setting it up, and updating it

An administrator deploys the stack (it creates IAM resources and uses
`Fn::ForEach`); the commands are in
[presence_infra/README.md](../presence_infra/README.md). Run it again
whenever `github-deploy.yaml` changes, before the next deploy.

**Moving to sessions** (once, in this order; see
[Sessions](sessions.md#deploy)):

1. With admin credentials, update `presence-github-deploy` (the boundary
   allows the session KMS keys, `/<prefix>/*` SSM parameters and SSM's
   decryption; the deploy role may create and manage KMS keys tagged
   `presence:stack=<prefix>-*`). For Apple's revocation, put the Sign in
   with Apple key in SSM and set `APPLE_SIGNIN_KEY_ID`,
   `APPLE_SIGNIN_KEY_PARAMETER` and `APPLE_TEAM_ID` (repository
   variables).
2. Configure rbacr's `RBACR_TRUSTED_ISSUERS` with the stage's issuer.
3. Deploy GA (backends, then the web app, in one `deploy.sh`).
4. Install the new Android and iOS builds: older ones send Google ID
   tokens, which every API now refuses.

**Moving to the boundaries and tags** (an earlier change; once, in this
order):

1. With admin credentials, tag the existing resources:
   `bash scripts/tag-stage-resources.sh prod` (the distributions and
   certificates of `presence-web` and `presence-sh`, and the identity
   pool; `DRY_RUN=1` lists them).
   Without the tags, the new policies refuse to update them.
2. Merge the change to `main`.
3. With admin credentials, update `presence-github-deploy` (the command in
   `presence_infra/README.md`, now with `CAPABILITY_AUTO_EXPAND`). From
   here, deploys from before this change fail (SAM's shared bucket is no
   longer allowed); deploys from `main` work.
4. Cut the GA release as usual. Its deploy adds the tags to the
   templates and attach the boundary to the existing roles
   (`PutRolePermissionsBoundary`; the roles' policies are unchanged, so no
   `PutRolePolicy` runs on a role without one). If one fails on IAM, run
   it once by hand with admin credentials (`TAG=<tag> bash
   scripts/deploy.sh`), then go back to the workflow.

### Settings

- The Google web client ID comes from the repository variable
  `GOOGLE_WEB_CLIENT_ID`, and rbacr's from the repository secret
  `RBACR_TOKEN` (a root's token) and the variables `RBACR_URL` and
  `RBACR_SYSTEM` (unset: `https://rbacr.nu01.com`, GA rbacr, and
  `presence`). Presence uses GA rbacr unless `RBACR_URL` says otherwise,
  and prod accepts only GA rbacr; local development uses GA rbacr too
  ([Local CDN](local-cdn.md)). The same URL and system go to the auth
  API, the health check and the app's build. GA rbacr's CORS allows
  https://presence.nu01.com, and
  its `RBACR_GOOGLE_AUDIENCES` lists Presence's Google web, Android and
  iOS client IDs, so the app can ask it as the user; see
  [Auth API](auth-api.md). Who is a root is rbacr's root list, not a
  deploy setting (the old `PRESENCE_ROOT_DOMAINS` and
  `PRESENCE_ROOT_EMAILS` variables are unused and can be deleted).
- **Local development syncs with the prod bucket and pool:** the prod
  user-data bucket's CORS allows `https://local.presence.nu01.com:8443` and
  `http://localhost:8080`, and the dev app uses prod's
  `USER_DATA_BUCKET`/`COGNITO_IDENTITY_POOL_ID` from `.env` (see [Cloud
  sync](cloud-sync.md)). A development build (or a bug in one) can write
  real users' prod data, under the developer's own identity. Recommended:
  a separate `presence-dev` stage (its own user-data and identity stacks,
  CORS for the local origins only), and dropping the local origins from
  prod's CORS. Not done yet.

## Response headers

`site.yaml` has two CloudFront response headers policies instead of AWS's
managed security-headers one. Both keep its headers (HSTS one year,
`X-Content-Type-Options: nosniff`, `Referrer-Policy:
strict-origin-when-cross-origin`, `X-XSS-Protection: 1; mode=block`), with
`X-Frame-Options: DENY` instead of `SAMEORIGIN`:

- **`<stack>-app`** (`/app/*`, `/app`): a Content Security Policy for what the web
  app loads, and `Permissions-Policy: camera=(self), microphone=(self),
  geolocation=(self)`:
  - `default-src 'self'`; `object-src 'none'`; `base-uri 'self'`;
    `form-action 'self'`; `frame-ancestors 'none'` (nothing may frame it);
    `manifest-src 'self'`; `worker-src 'self' blob:`.
  - `script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'
    https://www.gstatic.com/flutter-canvaskit/
    https://accounts.google.com/gsi/`: CanvasKit, which Flutter loads from
    gstatic, and Google Identity Services. `'wasm-unsafe-eval'` compiles
    CanvasKit's and TensorFlow Lite's WebAssembly. **`'unsafe-eval'`** is
    needed by TensorFlow Lite's Emscripten glue (`tflite_web_api_cc.js`:
    embind builds its bindings with `new Function()`), which [subject
    recognition](recognition.md) loads from `tfjs/`; without it loading a
    model fails with an `EvalError`. Dropping it would need a
    TensorFlow Lite build without dynamic execution.
  - `style-src 'self' 'unsafe-inline' https://accounts.google.com/gsi/`:
    **`'unsafe-inline'`** because Flutter's web engine injects `<style>`
    elements and `style` attributes; there's no nonce support for those.
  - `connect-src 'self' blob: data: https://www.gstatic.com
    https://fonts.gstatic.com https://accounts.google.com
    https://tile.openstreetmap.org https://*.amazonaws.com
    wss://*.amazonaws.com <RbacrUrl>`: the auth API, CanvasKit and
    Flutter's fallback fonts, Google sign-in, map tiles, rbacr (the
    stage's `RBACR_URL`, the site stack's `RbacrUrl` parameter: the app
    asks it for the user's roles, maintenance mode and vouchers), and AWS (Cognito
    `cognito-identity.<region>.amazonaws.com`, the user-data bucket
    `<bucket>.s3.<region>.amazonaws.com`, and live sync's MQTT over
    `wss://<id>-ats.iot.<region>.amazonaws.com`). `blob:`: the app reads
    back the clips and frames it recorded with `fetch()`.
  - `img-src 'self' data: blob: https://tile.openstreetmap.org
    https://*.googleusercontent.com https://*.amazonaws.com`;
    `media-src 'self' data: blob: https://*.amazonaws.com`; `font-src
    'self' data: https://fonts.gstatic.com`; `frame-src
    https://accounts.google.com`.
- **`<stack>-index`** (`/`, and the [legal pages](legal.md) `/privacy`,
  `/tos` and `/delete-account`): `default-src 'none'`, the redirect script
  allowed by its SHA-256 hash, `style-src 'self'` (the legal pages'
  stylesheet), `img-src 'self'`, `base-uri`/`form-action
  'none'`, `frame-ancestors 'none'`, and camera, microphone and location
  off. If `presence_index/site/index.html`'s `<script>` changes, update the
  hash in `site.yaml` (the page's meta refresh still redirects meanwhile).
- `/api/*` and `/health` (JSON) have no headers policy, as before; the
  install URL keeps the managed one.

## Verified

- The boundaries and tag scoping (2026-10-07): `github-deploy.yaml`
  passes `aws cloudformation validate-template` and cfn-lint; its
  `Fn::ForEach` expansion, with each stage's values filled in, passes IAM
  Access Analyzer's `validate-policy` (only "redundant resource"
  suggestions), and `aws iam simulate-custom-policy` on one stage's
  generated policies allows creating a `<prefix>-*` role only with that
  stage's boundary, attaching only `AWSLambdaBasicExecutionRole`,
  updating a distribution, certificate or pool only when tagged with its
  stage, tagging one tagged with another stage never, writing only its own
  SAM bucket, and changing records only under its domain; and refuses the
  role its own role,
  its stack, and `DeleteRolePermissionsBoundary`. Every managed policy is
  under IAM's 6,144-character limit (the largest, the edge policy, about
  5,930 with `CostTags`: three separate statements took it over, and
  that update failed and rolled back on 2026-10-14). SAM
  translates `Globals.Function.PermissionsBoundary` onto all six function
  roles. Not yet deployed (see the steps above).
- The app's CSP (2026-10-07), injected into the live
  https://presence.nu01.com/app/ in headless Chrome (Playwright, fake
  camera): the consent screen, the camera after **I agree**, the Google
  button, a startup clip, and a TensorFlow Lite model loaded through
  `tfjs/` all worked with no CSP violations (removing `'unsafe-eval'`
  made the model fail; without `blob:` in `connect-src` reading back a
  clip was refused, so it's there). The index policy still redirects `/`
  to `/app/` with the meta refresh removed.
- `TAG=0.1.0-GA bash scripts/deploy.sh`, run by hand with admin
  credentials, created both stacks, uploaded, and passed its smoke test.
- On the live site:
  - `/`, `/app/`, `/app/version.json` (`0.1.0`) and `/api/events` (since
    removed)
    (`{"events":[]}`) return 200;
  - `/app` returns 301 to `/app/`, `http://` redirects to `https://`, and
    unknown paths return 404;
  - responses carry HSTS, `X-Frame-Options`, `X-Content-Type-Options` and
    `Referrer-Policy`;
  - headless Chrome opening https://presence.nu01.com/ ended on `/app/`,
    with the app rendered (camera view, Clip, Ready) and no failed requests.

## Known limitations

- Google sign-in on the live site needs `https://presence.nu01.com` among
  the web OAuth client's authorized JavaScript origins.
