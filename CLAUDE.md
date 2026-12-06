@AGENTS.md

## Keep the specification up to date

After every user request, update the [specs/](specs/) folder in the same
change:

- Add a dated entry to [specs/requests.md](specs/requests.md) that says what
  was asked and what changed.
- Revise the feature specs the request touches, one file per feature (the
  index is [specs/README.md](specs/README.md)), so they describe the
  software as it is now. Add a feature file, and list it in the index, when a
  request adds a feature. Rewrite or delete statements the request made
  obsolete; don't just append.

## One pull request per change

Every new feature or bug fix starts on a **new branch from `main`**, with its
own pull request:

- Never commit or push directly to `main`.
- Don't bundle unrelated requests into one PR.
- Start from an up-to-date `main` (`git checkout main && git pull`). Stack on
  an unmerged branch only when the new work truly depends on it, and then
  target that branch.
- Always merge: once a PR is ready (tests pass, code reviewed), merge it into
  `main` without asking. If it conflicts, merge `origin/main` into its branch
  in your own worktree, resolve, rerun the tests, push, then merge.
- Include the matching `specs/` update in the same PR as the change.

## Do a barrel roll

"Do a barrel roll" (also written "barrell roll") means: run a complete
cycle, in this order, stopping to report if any step fails:

1. **Commit** the pending changes (each on its own branch and PR, as above,
   with their `specs/` updates).
2. **Rebuild** the app and **run the tests** (`flutter analyze` and
   `flutter test` in `presence_app/`).
3. **Merge** the open PRs into `main`.
4. **Cut the RC and GA releases**: signed tags on the merge commit at the
   tip of `main` (see [specs/release.md](specs/release.md)), pushed so the
   Release and Deploy workflows run.
5. **Check the live version**: wait for the Deploy and Deploy RC runs to
   finish, then confirm https://presence.nu01.com/app/version.json and
   https://rc.presence.nu01.com/app/version.json report the new tags'
   version. Report it updated live, or report the failure (the failing
   run, or the version still live).
6. **Deploy locally**: start the dev servers (`devbox services up`) and
   check they come up healthy.
7. **Redeploy and restart on the Android phone** connected by USB, as a
   release build (`bash scripts/android-install.sh`, or
   `devbox run android-release`): it builds, installs over the app and
   starts it, then checks it runs. The unattended phone runs release,
   which takes half the memory of a debug build.

## What "subject" means

When the user says **subject**, they mean the subject of an event, which
is either:

- a **named subject**: a person or pet someone named, such as Julio or
  Suerte (in the code, the names tagged on a clip: `Subject`,
  `annotations.tags`); or
- a **general subject**: what the event shows in general, such as Human
  or Black Cat (in the code, recognition's person and animal object tags:
  `ObjectTag`s whose label `isPersonOrAnimal`).

Other things recognition sees (a bottle, a car) are **tags**, not
subjects.
