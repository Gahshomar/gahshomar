# Release review

Nothing is reported to the maintainer as done until a reviewer who did not build it has
checked the real release against `qa/decisions.yml` and written a passing verdict. CI
(`qa/check.py`, `qa/media.py`, the platform test suites) catches what a script can see; the
reviewer catches the rest: what the pictures and videos actually show.

## 0. Before every push

Every commit is checked before it is pushed, not after CI:

1. Commit, then run `qa/local-ci.sh` (compares with `origin/master`). It runs every check the
   change can break that runs on Linux, and lists those left to CI (macOS, Windows,
   emulators, secrets). Fix anything FAILED before pushing.
2. Run a fresh review agent on the commit's diff (correctness and `qa/decisions.yml`), and fix
   what it finds before pushing.
3. Push only when both are clean. Don't push to a pull request whose checks are running unless
   the push fixes one of them: each push restarts its CI.

A pull request merges as soon as the checks it needs (`qa/ci_paths.py`) have passed.

## 1. The builder prepares a review folder

After CI is green, the builder puts everything the maintainer would see into one folder,
`review/<date>-<platform-or-topic>/` in the shared project files (not the repository):

- `manifest.json`:
  ```json
  {
    "release": "android 6.0.0-rc3",
    "commit": "<sha>",
    "builder": "<thread or person that built it>",
    "touched": ["android", "wear"],
    "claims": ["Captions on every video", "Release-signed APK"],
    "artifacts": ["shots/", "videos/", "store/"]
  }
  ```
  `claims` lists every sentence the report to the maintainer will make. The reviewer checks
  each one.
- `shots/`: screenshots of every touched surface: Persian and English, light and dark,
  phone, tablet portrait and landscape, desktop; icons on the OS masks; every tour step.
- `videos/`: the interaction videos, captioned (`qa/caption_video.py`).
- `store/`: store packages, listings and their pictures, when the release ships to a store.
- `checks.txt`: the output of `python3 qa/check.py` and `python3 qa/media.py videos videos/`
  for this commit.

## 2. A fresh reviewer checks it

The reviewer starts with no history of the work: only this file, `qa/decisions.yml` and
the review folder. The builder must not brief it on what was built or what to look for, beyond
the folder path. A builder Claude starts it as a new agent with this prompt and nothing else:

> You are the release reviewer for Gahshomar. Read qa/review.md and qa/decisions.yml in the
> repository, then review the folder <path>. Follow section 2 of qa/review.md exactly and write
> verdict.json and verdict.md into that folder.

The reviewer:

1. Reads `manifest.json` and `checks.txt`. Any failing check blocks the release.
2. For every rule in `decisions.yml` whose `applies` covers a touched surface (or `all`),
   answers its `review` question by **looking** at the pictures and videos, not by reading
   code or trusting the manifest. A rule's `exceptions` say where it applies differently
   (watches, for example); follow them. Videos are watched as frame sheets (one frame per second
   at least) and with the caption band read on each frame.
3. Checks every sentence in `claims` against the artifacts. "Captioned" means the reviewer
   saw the captions; "same icon" means the reviewer saw the icon in place.
4. Opens every file that the report will attach. A file that is missing, empty, the wrong
   version or not what its name says blocks the release.
5. Writes `verdict.json`:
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

- `block`: fix every finding, rebuild the folder, and start a **new** reviewer. Do not
  argue the finding with the same reviewer.
- `pass`: report to the maintainer, attaching the pictures and videos from the folder (the
  same files the reviewer saw) and linking `verdict.md`.

A finding that the maintainer later catches, and the reviewer missed, becomes a new rule or a
sharper `review` question in `decisions.yml` in the same change that fixes it.
