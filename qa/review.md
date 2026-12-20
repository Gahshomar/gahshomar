# Review

Every commit is reviewed by someone who did not write it, against `qa/decisions.yml`,
**before it is pushed**. CI then confirms what the reviewer saw instead of finding it, so
fewer broken pushes restart CI. Nothing is reported to the maintainer, and no pull request
is merged, without a passing verdict for its last commit.

CI (`qa/check.py`, `qa/media.py`, the platform test suites) catches what a script can see; the
reviewer catches the rest: what the change and its pictures and videos actually show.

## 1. Before each push: the builder prepares a review folder

After committing and before `git push`, the builder runs the fast checks and produces the
evidence locally:

- `qa/local-ci.sh`: the Linux-runnable checks of every CI workflow the commit can break
  (picked by `qa/ci_paths.py`, same commands as CI; it lists what only CI can run), and, for
  any recorded video, `python3 qa/media.py videos DIR`. Fix what fails before going on.
  Don't push to a pull request whose checks are running unless the push fixes one of them.
- The pictures and videos of every surface the commit touches, made on this machine with the
  platform's own tools: the web e2e/flows (`npm run e2e`, `npm run videos`), Robolectric
  screenshot tests on Android, the Linux and KDE headless UI tests, the Garmin simulator script,
  `site/tools/capture-web.mjs`. Surfaces that only CI can build (iOS, Mac, Windows, emulator
  videos) use the **latest CI run that has them** (the branch's, else master's); say so in
  `evidence_run`, and the CI-only review in section 4 covers what changes there.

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
    "builder": "<thread or person that built it>",
    "touched": ["android", "wear"],
    "claims": ["Captions on every video", "Release-signed APK"],
    "evidence_run": "local, or the CI run URL the CI-only pictures and videos come from",
    "recheck": []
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
   in the folder, and carries its other findings forward.
2. Reads `diff.patch` for anything that breaks a rule outright (a new colour, a notification
   API, a hard-coded "Solar Hijri", a year-long Coming up, a private name) and for surfaces the
   diff touches that have no picture or video in the folder; a touched surface without
   evidence blocks.
3. For every rule in `decisions.yml` whose `applies` covers a touched surface (or `all`),
   answers its `review` question by **looking** at the pictures and videos, not by reading
   code or trusting the manifest. A rule's `exceptions` say where it applies differently
   (watches, for example); follow them. Videos are watched as frame sheets (one frame per second
   at least) and with the caption band read on each frame.
4. Checks every sentence in `claims` against the artifacts. "Captioned" means the reviewer
   saw the captions; "same icon" means the reviewer saw the icon in place.
5. Opens every file that a report will attach. A file that is missing, empty, the wrong
   version or not what its name says blocks.
6. Writes `verdict.json`:
   ```json
   {"verdict": "pass" | "block", "reviewer": "...", "commit": "<sha>",
    "findings": [{"rule": "<id or claim>", "severity": "block" | "note",
                  "file": "shots/x.png", "what": "one sentence"}]}
   ```
   and `verdict.md`, the same findings in plain sentences. Any `block` finding means
   `"verdict": "block"`.

The reviewer does not fix anything and does not soften findings because a deadline is close.
When a rule is ambiguous the reviewer blocks and names the ambiguity.

## 3. The builder acts on the verdict

- `block`: fix every finding (amending the unpushed commit is fine), rebuild the folder, and
  start a **new** reviewer. Do not argue the finding with the same reviewer.
- `pass`: push. Link `verdict.md` in the pull request description.

## 4. After CI, for what only CI makes

When CI produces pictures or videos that were not in the local folder (iOS, Mac, Windows,
emulator videos, store packages), add them to the same folder, list them under `recheck`,
and start a fresh reviewer on those only. A pull request merges only with CI green and a
passing verdict that covers its last commit, CI-only evidence included.

## 5. Reporting to the maintainer

Report only with a passing verdict, attaching the pictures and videos from the folder (the
same files the reviewer saw) and linking `verdict.md`.

A finding that the maintainer later catches, and the reviewer missed, becomes a new rule or a
sharper `review` question in `decisions.yml` in the same change that fixes it.
