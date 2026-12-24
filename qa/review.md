# Review

Every finished change is reviewed **once, before it merges**, by someone who did not write it,
against `qa/decisions.yml` (decided 2026-12-23, to keep usage low; before, it was every commit).
A second review happens only when the first one blocks, and it is a short one when only the
folder was at fault (section 3). Commits on the way there need the local
checks, not a reviewer. Only evidence produced by CI can remain pending until after the merge; the
builder checks it before reporting completion to the maintainer (section 4).

CI (`qa/check.py`, `qa/media.py`, the platform test suites) catches what a script can see; the
reviewer catches the rest: what the change and its pictures and videos actually show.

## 1. The builder runs the checks and prepares a review folder

Before **every** `git push`, the builder runs the fast checks. When the change is finished, it
also produces the evidence locally, for the one review:

- `qa/local-ci.sh`: the Linux-runnable checks of every CI workflow the commit can break
  (picked by `qa/ci_paths.py`, same commands as CI; it lists what only CI can run), and, for
  any recorded video, `python3 qa/media.py videos DIR`. Fix what fails before going on.
  Checks it lists as CI ONLY (macOS, Windows, emulators, secrets, and the web pixel baselines
  of `web/e2e/visual.spec.ts`, which differ on another machine unless it draws text as
  GitHub's runner does, see TESTING.md) don't run here and don't block the push; CI runs them after the merge.
  Don't push to a pull request whose checks are running unless the push fixes one of them.
- The pictures and videos of every surface the commit touches, made on this machine with the
  platform's own tools: the web e2e/flows (`npm run e2e`, `npm run videos`), Robolectric
  screenshot tests on Android, the Linux and KDE headless UI tests, the Garmin simulator script,
  `site/tools/capture-web.mjs`. Surfaces that only CI can build (iOS, Mac, Windows, emulator
  videos, Garmin SDK builds, store packages) are listed in `manifest.json` under `"pending"`
  (what CI will make, and for which claims); add the latest CI run that already has them, if
  any, as context (`evidence_run`). Pending evidence never blocks the merge: section 4 reviews
  it once CI has made it, before reporting completion.

A change that touches no app surface (documents, qa/, CI) or only the core still gets a
folder with `diff.patch`, `manifest.json` and `checks.txt`; for a core change, add the
pictures of one surface that shows the changed behaviour (usually the web app).

Everything goes in one folder per finished change in the shared project files (not the repository):
`review/<date>-<topic>-<short sha>/`:

- `manifest.json`, written by the builder:
  ```json
  {
    "release": "android: captions on every video",
    "commit": "<sha>",
    "base": "<sha of the master commit the change is based on>",
    "fixed_by": ["<owner>/<repo>#<n>: the master fault it fixes (optional)"],
    "builder": "<thread or person that built it>",
    "touched": ["android", "wear"],
    "claims": ["Captions on every video", "Release-signed APK"],
    "evidence_run": "local, plus the CI run URL of any CI-made files",
    "evidence_commit": "<sha the pictures and films were made at (needed when there are any)>",
    "pending": ["iOS screenshots and videos (ios.yml), for the claim 'Captions on every video'"]
  }
  ```
  `claims` lists every sentence the commit message, the pull request and any report to the
  maintainer will make. The reviewer checks each one. `pending` names every workflow that
  `qa/local-ci.sh` lists as CI ONLY or SKIPPED. The script below fills in `commit`, `base` and
  `recheck`.
- `shots/`: screenshots of every touched surface: Persian and English, light and dark,
  phone, tablet portrait and landscape, desktop; icons on the OS masks; every tour step.
- `videos/`: the interaction videos, captioned (`qa/caption_video.py`).
- `store/`: store packages, listings and their pictures, when the commit ships to a store.

Then the builder runs `python3 qa/review_folder.py <folder>`, on the commit to be merged. It
writes `diff.patch`, `checks.txt` (the checks above, and the private-name check of the folder: a
diff can print a private name from old history) and `files.json`, and lists what is wrong with
the folder: a failed or old check, a wrong commit or base, a workflow missing from `pending`, a
file that a claim names and that is not there, evidence older than the change's last app edit.
**No reviewer starts before it prints `folder ok`.** Never edit the files it writes; run
it again after any change in the folder.

Before that, the builder goes through the claims once: a picture or film for each half of each
claim, and for each touched surface. A gap found by the builder costs nothing; found by a
reviewer, it costs a review. Then the builder starts the reviewer (section 2) and merges only
on a pass.

## 2. A fresh reviewer checks it

The reviewer starts with no history of the work: only this file, `qa/decisions.yml` and
the review folder. The builder must not brief it on what was built or what to look for, beyond
the folder path. A builder Claude starts it as a new agent with this prompt and nothing else:

> You are the reviewer for Gahshomar. Read qa/review.md and qa/decisions.yml in the
> repository, then review the folder <path>. Follow section 2 of qa/review.md exactly and write
> verdict.json and verdict.md into that folder.

The reviewer:

1. Runs `python3 qa/review_folder.py --check <folder>`. If it lists problems, the review has not
   begun: the reviewer writes no verdict and answers with that list. `folder ok` settles the checks, the commit, the base, the diff and the form of
   the manifest: the reviewer does not check those again and reads `checks.txt` only when a
   claim rests on it. Then it reads `manifest.json`. When `fixed_by_check` lists earlier
   `fixed_by` findings, it checks that their pull requests have merged, that master is merged
   into this commit, and, looking at the fresh pictures or videos of each named surface in
   the folder, that each defect is gone; a defect still there, or a surface without fresh
   evidence, blocks.
2. Reads `diff.patch` for anything that breaks a rule outright (a new colour, a notification
   API, a hard-coded "Solar Hijri", a year-long Coming up, a private name) and for surfaces the
   diff touches that have no picture or video in the folder. A touched surface that can be
   built locally and has no evidence blocks. A surface only CI can build must be listed under
   `pending` instead: that does not block, but the verdict lists it as
   `"pending"` so section 4 reviews it after the merge. A touched CI-only surface that is
   neither in the folder nor in `pending` is a note, and the reviewer adds it to the verdict's
   `pending` itself; section 4 covers that list too.
3. For every rule in `decisions.yml` whose `applies` covers a touched surface (or `all`),
   answers its `review` question by **looking** at the pictures and videos, not by reading
   code or trusting the manifest. A rule's `exceptions` say where it applies differently
   (watches, for example); follow them. Videos are watched as frame sheets (one frame per second
   at least) and with the caption band read on each frame.
4. Checks every sentence in `claims` against the artifacts. "Captioned" means the reviewer
   saw the captions; "same icon" means the reviewer saw the icon in place. A claim that rests
   only on `pending` evidence is not judged yet: the verdict lists it under `pending`, and
   section 4 judges it.
5. Opens every file that a report will attach. A file that is missing, empty, the wrong
   version or not what its name says blocks, unless it is CI-made and listed in `pending`.
6. Writes `verdict.json`:
   ```json
   {"verdict": "pass" | "block", "reviewer": "...", "commit": "<sha>",
    "pending": ["what section 4 must still review after the merge"],
    "findings": [{"rule": "<id or claim>", "severity": "block" | "note" | "pre-existing",
                  "about": "change" | "folder",
                  "file": "shots/x.png", "what": "one sentence",
                  "master": "for pre-existing: the master file (and its commit or CI run) that shows the same problem",
                  "owner": "for pre-existing: the surface or thread that owns it",
                  "fixed_by": "for a fixed_by finding: <owner>/<repo>#<n> @ <head sha read>"}]}
   ```
   and `verdict.md`, the same findings in plain sentences. Any `block` finding means
   `"verdict": "block"`. `about` is `folder` only when the evidence is missing, old or not what
   its name says, or does not show a claim, and the reviewer saw nothing wrong in the change
   itself. A fault in the app, the code or a claim is `change`, and so is anything in doubt.

After the first `block` the reviewer goes on to the end and lists everything it finds, so that one
fix answers all of it.

The reviewer does not fix anything and does not soften findings because a deadline is close.
When a rule is ambiguous the reviewer blocks and names the ambiguity.

**Problems already on master.** A finding is `pre-existing`,
not `block`, only when all of these hold:

- it is a defect the reviewer saw in this folder's own pictures or videos. Missing evidence
  (no dark, tablet or video, say) and a failing check are never pre-existing, even when master
  lacks them too;
- either the reviewer itself, from the repository or CI and not from a copy in the folder,
  has seen the same problem in master's own evidence made at the manifest's `base` commit or
  later: the artifacts of a master CI run at the base or later, or a `site/shots/` picture whose
  `site/tools/sources.json` commit is the base or later (not merely a picture present at that
  commit), and names that file with its commit or CI run under `master`. A master CI run on an
  older commit counts as one at the base when nothing it was built from has changed since. The
  reviewer checks that itself: the run is of the app's own workflow (not `devices.yml`,
  `linux-packages.yml` or `windows-widgets.yml`, whose map leaves the app's sources out), its
  commit is an ancestor of the base, `python3 qa/ci_paths.py --affected <workflow>.yml
  <run's commit> <base>` prints `run=false`, and `git diff --stat <run's commit> <base>` lists
  no file of that surface and no shared file it could use (icons, fonts, scripts, `core/`). It
  names both commits under `master`;
  or the cause is code already on master at `base` that the diff does not change, and an open
  pull request listed in the manifest's `fixed_by`, opened by another thread (its body links a
  different `thread=` in its "Requested by" project-thread link than this change's pull
  request or report), changes exactly that code to fix it: the
  reviewer reads that pull request's diff itself
  (`gh api repos/<owner>/<repo>/pulls/<n>/files`), names the master file and line, and records
  the pull request and its head sha under `fixed_by`; it blocks if the pull request does not
  fix it. Such a finding is `pre-existing` even when the diff newly reaches that code (a new
  app using shared code, say). The pull request under review then merges only after the
  `fixed_by` pull request has merged, master has been merged into it, and the builder has seen
  the defect gone (section 4). If the `fixed_by` pull request is closed unmerged, the finding becomes a `block`;
- the diff neither causes it, touches the code or pictures behind it, nor makes it worse. A
  diff that newly reaches faulty master code causes the defect, unless the fault is covered by
  `fixed_by` as above;
- no `claim` says it is fixed or absent ("captions on every video" while a video has none);
- the change does not release that surface (a store package, a published site page or a
  report of it as new work).

**A change without app files** (only tests, the scripts and workflow lines that run them, or
documents) cannot cause or worsen a fault in an app. For such a change a fault is `pre-existing`
with a master run or picture of any age that shows it, named under `master` with its commit, when
the manifest says that the fault is open, and no edit skips, weakens or hides a check that would
catch it. The reviewer sees in `diff.patch` that nothing in it goes into an app or changes how one
is built. The fault is filed like the others and still blocks the next change that releases the
surface.

When in doubt, or without a master file that counts as above (or a `fixed_by` pull
request the reviewer checked) to point to, it is a `block`. A `pre-existing` finding never
blocks; it holds the merge only as section 4 says (`filed.md`, and the `fixed_by`
steps). After a pass, the builder files every `pre-existing` finding
with the thread that owns that surface, or with the `fixed_by` pull request's thread (with the
master file and the verdict link), and lists where in `filed.md` in the folder. A pull request merges only when `filed.md`
covers every `pre-existing` finding of its verdicts.

## 3. The builder acts on the verdict

- `block`: fix every finding and look for the same gap elsewhere in the folder. Do not argue the
  finding with the same reviewer. If every `block` is about the `folder` and the change's app
  files stay as they were, fix the same folder, run `qa/review_folder.py` again, and when it says
  `short recheck`, start a new reviewer with the recheck prompt below. Otherwise build a new
  folder and start a **new** reviewer as in section 2. When the fix is only to take the blocked part out of the
  change, the verdict on the rest stands: write that in `filed.md`, without a new reviewer.
- `pass` (with or without `pending`): file any `pre-existing` findings with their owners (or
  the `fixed_by` pull request's thread), then merge. Link `verdict.md` in the pull request
  description. Notes may be fixed before the merge without another review, as long as the local
  checks pass and the fix stays within what the note names; a bigger change is a new change.

**The short recheck.** The prompt, and nothing else:

> You recheck a review folder for Gahshomar: <path>. Read only "The short recheck" in section 3
> of qa/review.md in the repository and follow it exactly.

The reviewer runs `python3 qa/review_folder.py --check <folder>` (if it lists problems or
does not say `short recheck`, answer with that and stop), and reads `verdict.json` and the manifest's `claims`, `pending` and
`recheck`, which lists the files that are new, changed or gone since the first review, the
claims that are new, and edits to tests, scripts and documents. It checks each listed claim, reads
each listed edit as in section 2, step 2, opens each listed file that exists and answers two
questions about it: does it settle the finding it was made for, and does it show anything
wrong with the app itself, judged by the rules in `qa/decisions.yml` that apply to its surface
(read those, not the whole file)? A film is watched as in section 2, step 3. It does not repeat
the rest of the review. It renames `verdict.json` and `verdict.md` to `verdict-first.*` and
writes new ones as in section 2, step 6, with the first review's notes, `pre-existing` findings
and `pending` carried over. A finding not settled blocks again; a fault seen in the app blocks
as `change`, and the next review is a full one.

## 4. After CI, for what only CI makes

Before merging, require a passing verdict for the change, `filed.md` covering every
`pre-existing` finding and, for each `fixed_by` finding, that pull request merged, master
merged in and the defect seen gone.

After merging, use the master run covering the change. Add the `pending` pictures, videos
or packages to the same folder. The builder opens every one of them and checks it against the
claims and the `review` questions, and writes what it saw, file by file, in `after-merge.md` in
the folder. A serious problem found there is fixed in a new change, with its own review.

For a `fixed_by` finding: once that pull request has merged, merge master into the branch,
make fresh pictures or videos of each surface the finding names (locally, or from CI after the
merge), put them in the folder, and note in `after-merge.md` that the defect is gone. If a new
reviewer is started anyway (after a block), list them in the manifest as
`"fixed_by_check": [{"what": "<the finding>", "surface": "<surface>", "fixed_by": "<pr>",
"verdict": "<path of the earlier verdict.md>"}]`; those surfaces count as touched.

## 5. Reporting to the maintainer

Report only with a passing verdict and with everything `pending` checked in `after-merge.md`,
attaching the pictures and videos from the folder and linking `verdict.md`. The report
lists every `pre-existing` finding on what it reports, and who owns it.

A finding that the maintainer later catches, and the reviewer missed, becomes a new rule or a
sharper `review` question in `decisions.yml` in the same change that fixes it.
