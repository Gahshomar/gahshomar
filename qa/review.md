# Review

Every commit is reviewed by someone who did not write it, against `qa/decisions.yml`,
**before it is pushed**. CI then confirms what the reviewer saw instead of finding it, so
fewer broken pushes restart CI. Nothing is reported to the maintainer, and no pull request
is merged, without a passing verdict for its last commit that leaves nothing `pending`
(section 4).

CI (`qa/check.py`, `qa/media.py`, the platform test suites) catches what a script can see; the
reviewer catches the rest: what the change and its pictures and videos actually show.

## 1. Before each push: the builder prepares a review folder

After committing and before `git push`, the builder runs the fast checks and produces the
evidence locally:

- `qa/local-ci.sh`: the Linux-runnable checks of every CI workflow the commit can break
  (picked by `qa/ci_paths.py`, same commands as CI; it lists what only CI can run), and, for
  any recorded video, `python3 qa/media.py videos DIR`. Fix what fails before going on.
  Checks it lists as CI ONLY (macOS, Windows, emulators, secrets, and the web pixel baselines
  of `web/e2e/visual.spec.ts`, which are rendered on GitHub's runner and always differ on
  another machine) don't run here and don't block the push; CI runs them before the merge.
  Don't push to a pull request whose checks are running unless the push fixes one of them.
- The pictures and videos of every surface the commit touches, made on this machine with the
  platform's own tools: the web e2e/flows (`npm run e2e`, `npm run videos`), Robolectric
  screenshot tests on Android, the Linux and KDE headless UI tests, the Garmin simulator script,
  `site/tools/capture-web.mjs`. Surfaces that only CI can build (iOS, Mac, Windows, emulator
  videos, Garmin SDK builds, store packages) are listed in `manifest.json` under `"pending"`
  (what CI will make, and for which claims); add the latest CI run that already has them, if
  any, as context (`evidence_run`). Pending evidence never blocks the push: section 4 reviews
  it once CI has made it, and it blocks the merge until that review passes.

A commit that touches no app surface (documents, qa/, CI) or only the core still gets a
folder with `diff.patch`, `manifest.json` and `checks.txt`; for a core change, add the
pictures of one surface that shows the changed behaviour (usually the web app).

Everything goes in one folder per commit in the shared project files (not the repository):
`review/<date>-<topic>-<short sha>/`:

- `diff.patch`: `git show <sha>` (or `git diff origin/<base>...HEAD` for several commits).
- `manifest.json`:
  ```json
  {
    "release": "android: captions on every video",
    "commit": "<sha>",
    "base": "<sha of the master commit the change is based on>",
    "fixed_by": ["<owner>/<repo>#<n>: the master fault it fixes (optional)"],
    "builder": "<thread or person that built it>",
    "touched": ["android", "wear"],
    "claims": ["Captions on every video", "Release-signed APK"],
    "evidence_run": "local, plus the CI run URL of any CI-made files added by a recheck",
    "recheck": [],
    "pending": ["iOS screenshots and videos (ios.yml), for the claim 'Captions on every video'"]
  }
  ```
  `claims` lists every sentence the commit message, the pull request and any report to the
  maintainer will make. The reviewer checks each one.
- `shots/`: screenshots of every touched surface: Persian and English, light and dark,
  phone, tablet portrait and landscape, desktop; icons on the OS masks; every tour step.
- `videos/`: the interaction videos, captioned (`qa/caption_video.py`).
- `store/`: store packages, listings and their pictures, when the commit ships to a store.
- `checks.txt`: the output of the two commands above for this commit, and of
  `python3 qa/check.py --private <review folder>`, which must pass before anyone else opens
  the folder (a diff can print a private name from old history).

Then the builder starts the reviewer (section 2) and pushes only on a pass.

## 2. A fresh reviewer checks it

The reviewer starts with no history of the work: only this file, `qa/decisions.yml` and
the review folder. The builder must not brief it on what was built or what to look for, beyond
the folder path. A builder Claude starts it as a new agent with this prompt and nothing else:

> You are the reviewer for Gahshomar. Read qa/review.md and qa/decisions.yml in the
> repository, then review the folder <path>. Follow section 2 of qa/review.md exactly and write
> verdict.json and verdict.md into that folder.

The reviewer:

1. Reads `manifest.json` and `checks.txt`. Any failing check blocks. When `recheck` lists
   files, reviews those files and the claims they bear on, reads the previous `verdict.json`
   in the folder, and carries its other findings forward. When `fixed_by_check` lists earlier
   `fixed_by` findings, it checks that their pull requests have merged, that master is merged
   into this commit, and, looking at the fresh pictures or videos of each named surface in
   the folder, that each defect is gone; a defect still there, or a surface without fresh
   evidence, blocks.
2. Reads `diff.patch` for anything that breaks a rule outright (a new colour, a notification
   API, a hard-coded "Solar Hijri", a year-long Coming up, a private name) and for surfaces the
   diff touches that have no picture or video in the folder. A touched surface that can be
   built locally and has no evidence blocks. A surface only CI can build must be listed under
   `pending` instead: that does not block (the push), but the verdict lists it as
   `"pending"` so section 4 reviews it before the merge; a touched CI-only surface that is
   neither in the folder nor in `pending` blocks.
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
    "pending": ["what section 4 must still review before the merge"],
    "findings": [{"rule": "<id or claim>", "severity": "block" | "note" | "pre-existing",
                  "file": "shots/x.png", "what": "one sentence",
                  "master": "for pre-existing: the master file (and its commit or CI run) that shows the same problem",
                  "owner": "for pre-existing: the surface or thread that owns it",
                  "fixed_by": "for a fixed_by finding: <owner>/<repo>#<n> @ <head sha read>"}]}
   ```
   and `verdict.md`, the same findings in plain sentences. Any `block` finding means
   `"verdict": "block"`.

The reviewer does not fix anything and does not soften findings because a deadline is close.
When a rule is ambiguous the reviewer blocks and names the ambiguity.

**Problems already on master.** First the reviewer checks that the manifest's `base` is
`git merge-base <commit> origin/master`; a wrong `base` blocks. A finding is `pre-existing`,
not `block`, only when all of these hold:

- it is a defect the reviewer saw in this folder's own pictures or videos. Missing evidence
  (no dark, tablet or video, say) and a failing check are never pre-existing, even when master
  lacks them too;
- either the reviewer itself, from the repository or CI and not from a copy in the folder,
  has seen the same problem in master's own evidence made at the manifest's `base` commit or
  later: the artifacts of a master CI run at the base or later, or a `site/shots/` picture whose
  `site/tools/sources.json` commit is the base or later (not merely a picture present at that
  commit), and names that file with its commit or CI run under `master`;
  or the cause is code already on master at `base` that the diff does not change, and an open
  pull request listed in the manifest's `fixed_by`, opened by another thread (its body links a
  different `thread=` in its "Requested by" project-thread link than this change's pull
  request or report), changes exactly that code to fix it: the
  reviewer reads that pull request's diff itself
  (`gh api repos/<owner>/<repo>/pulls/<n>/files`), names the master file and line, and records
  the pull request and its head sha under `fixed_by`; it blocks if the pull request does not
  fix it. Such a finding is `pre-existing` even when the diff newly reaches that code (a new
  app using shared code, say). The pull request under review then merges only after the
  `fixed_by` pull request has merged, master has been merged into it, and a fresh reviewer has
  passed that new last commit with `fixed_by_check` (section 4). If the `fixed_by` pull request is closed unmerged, the finding becomes a `block`;
- the diff neither causes it, touches the code or pictures behind it, nor makes it worse. A
  diff that newly reaches faulty master code causes the defect, unless the fault is covered by
  `fixed_by` as above;
- no `claim` says it is fixed or absent ("captions on every video" while a video has none);
- the change does not release that surface (a store package, a published site page or a
  report of it as new work).

When in doubt, or without a master file at least as new as the base (or a `fixed_by` pull
request the reviewer checked) to point to, it is a `block`. A `pre-existing` finding never
blocks the push; it holds the merge only as section 4 says (`filed.md`, and the `fixed_by`
steps). After a pass, the builder files every `pre-existing` finding
with the thread that owns that surface, or with the `fixed_by` pull request's thread (with the
master file and the verdict link), and lists where in `filed.md` in the folder, before pushing
(for a section 4 recheck, before the merge). A pull request merges only when `filed.md`
covers every `pre-existing` finding of its verdicts.

## 3. The builder acts on the verdict

- `block`: fix every finding (amending the unpushed commit is fine), rebuild the folder, and
  start a **new** reviewer. Do not argue the finding with the same reviewer.
- `pass` (with or without `pending`): file any `pre-existing` findings with their owners (or
  the `fixed_by` pull request's thread), then push. Link `verdict.md` in the pull request description.

## 4. After CI, for what only CI makes

When CI has made the `pending` pictures, videos or packages, add them to the same folder,
move them from `pending` to `recheck`, and start a fresh reviewer on those only. A pull
request merges only with CI green, a passing verdict that covers its last commit with
nothing left `pending`, `filed.md` covering every `pre-existing` finding, and, for each
`fixed_by` finding, that pull request merged, master merged in, and a fresh pass on the new
last commit showing the defect gone. Heavy CI (simulators, emulators, Mac) runs only once the pull request
is ready for review, so mark it ready to get the pending files. A recheck's `verdict.json`
lists under `pending` only what is still missing.

For a `fixed_by` finding: once that pull request has merged, merge master into the branch,
make fresh pictures or videos of each surface the finding names (locally, or from CI as
`pending`), put them in a new folder for the new last commit, and list in its manifest
`"fixed_by_check": [{"what": "<the finding>", "surface": "<surface>", "fixed_by": "<pr>",
"verdict": "<path of the earlier verdict.md>"}]`. Those surfaces count as touched. A fresh
reviewer then checks each one (section 2, step 1).

## 5. Reporting to the maintainer

Report only with a passing verdict that leaves nothing `pending`, attaching the pictures and
videos from the folder (the same files the reviewer saw) and linking `verdict.md`. The report
lists every `pre-existing` finding on what it reports, and who owns it.

A finding that the maintainer later catches, and the reviewer missed, becomes a new rule or a
sharper `review` question in `decisions.yml` in the same change that fixes it.
