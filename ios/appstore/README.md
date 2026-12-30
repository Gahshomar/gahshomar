# The App Store page of the iPhone app

This folder is what `.github/workflows/ios-submit.yml` sends to Apple for the iPhone app, with its
iPad and Apple Watch parts. It is kept here because a store reads it from here (decided 2026-12-30,
rule `store-materials-not-on-github` in `qa/decisions.yml`); nothing else belongs in it, and no
picture. The Mac app is another version at Apple and has no workflow yet, so its texts are not here:
a folder for them would be read as a language of this page.

| File | What it is |
| --- | --- |
| `settings.json` | The name, category, URLs, age rating answers, price and availability. The support URL is the website's Support page (`site/support/`, rule `support-page`), not a person's address. |
| `en-US/subtitle.txt`, `keywords.txt`, `promotional_text.txt`, `description.txt` | The English texts of the page. Apple takes 30 characters for the subtitle, 100 bytes of keywords, 170 characters of promotional text and 4000 of description; a longer text stops the run before anything is sent. |
| `en-US/whats_new.txt` | "What's New in This Version". Apple takes none for an app's first version and asks for one from the second on, so the file is added with the second version. |
| `en-US/pictures.json` | The store pictures: which there are, in which order, each one's headline and the screenshot it shows. See below. |
| `submit.txt` | Names the version to prepare and hand in. Not there until a version is to be handed in. See below. |

Apple's App Store has no Persian listing, so there is only `en-US`.

## What a push to master does

A change in this folder (or to the scripts that read it) starts the workflow; a change to the apps
does not, and nothing here starts the Mac tests.

1. Always: `status`. It reads what Apple has, prints it, and ends with what still blocks a
   submission. It changes nothing.
2. If `submit.txt` exists: the pictures are made (see below), and then `prepare` makes the version
   at Apple (or renames the one that is open), attaches the build, and sets the release type, the
   settings, the texts and the pictures. Only what differs is sent, so running it twice changes
   nothing. A version that is in review or further is left alone. It never writes the copyright
   line, the review contact details or the App Privacy answers.
3. If the push changed what `submit.txt` says: `submit`. It hands exactly that version and build to
   App Review.

## `submit.txt`

Like `ios/testflight-version.txt` for TestFlight, merging a change to this file is the decision:
there is no second confirmation unless the GitHub environment `app-store` has required reviewers
(Settings > Environments), in which case the submit job waits for one of them.

```
6.0.0
12
manual
```

- Line 1: the App Store version, two or three numbers with dots. Not the TestFlight name with
  `-beta.8`.
- Line 2: the number of a build of that version that is already in TestFlight and valid. `status`
  lists the builds Apple has. A build's number is the run number of `ios-release.yml`.
- Line 3: `manual` or `after-approval`: what happens once Apple approves. `manual` means the app
  goes on the App Store only when it is released on Apple's website; `after-approval` means
  Apple's approval publishes it. Without a third line it is `manual`.
- Line 4, only to hand the same version and build in once more: `attempt 2`, then `attempt 3` and
  so on. See "Handing in once more" below.

Nothing else may be in the file: no comment, no fifth line, no empty line between the others. A
file that cannot be read stops the run before Apple is asked anything.

A push changed the file when it says another version, build, release type or attempt than before.
An empty line at the end, other line ends, spaces, or `manual` written out where there was no third
line change nothing that it says, so tidying the file hands nothing in.

`submit` hands nothing in, and says why, when

- Apple has no such version, or the build attached to it is not the one on line 2;
- the build is not valid, or has expired;
- the release type at Apple is not the one on line 3;
- `status` still lists anything that blocks (a missing text, picture, copyright line, age rating,
  price, review contact detail, an unanswered export compliance question, ...);
- Apple still has an earlier submission of the app, or a submission that was put together on
  Apple's website and never sent holds anything but this version.

Before that, the run stops without preparing or handing in anything when

- no run of the iPhone tests showed the app that the build is, so that the pictures would be of
  another app (see "The pictures");
- master no longer has in this folder, or as `ios/scripts/asc-submit.py`, what the run's commit
  has: a newer change was merged while the run waited, or an old run was started again. The newer
  change's run prepares, and hands nothing in, because it did not change the file. The older run
  is red and says that the version was not handed in. The submit job asks this once more before
  it sends anything, because it may have waited for an approval.

Nothing is handed in twice, and nothing here ever cancels a review. If the version is in review
already, or further, `submit` says so and does nothing. If Apple gave the version back (it was taken
out of review on Apple's website, or rejected) and the run that handed it in is started again, it
finds its own submission in Apple's list, newer than its commit, and sends nothing.

### Handing in once more

After a rejection Apple gives the version back. Handing it in again is a new change to this file:

- with a new build: its number on line 2;
- with the same build (the answer to App Review was a text or a picture, or the run that was to
  hand it in was cancelled or came too late): a fourth line `attempt 2`, and a higher number each
  further time. The third line is then written out.

```
6.0.0
12
manual
attempt 2
```

A run that failed because something was missing at Apple (the copyright line, say) can also be
started again on GitHub once that is put right, as long as nothing in this folder was merged since.

## The pictures

They are not kept here or anywhere else on GitHub. `ios/scripts/appstore-pictures.py` makes them in
each run from the screenshots of a run of `ios.yml` on master whose `ui`, `ipad` and `watch` jobs
passed. They are sent to Apple and kept 14 days as the artifact `app-store-pictures` of the run, so
that they can be looked at before a version is handed in.

Which run: the newest that tested the app the build is. The build's commit seldom has a run of its
own (the commit that raises `ios/testflight-version.txt` starts no tests), so the script asks git
which files differ between the run's commit and the build's, and takes the run when none of them is
part of the app. Part of the app is what `ios.yml` runs for, without its tests and the tools around
the simulator. When no run fits, the newest run's screenshots are used and the run warns: the page
is then prepared with pictures of a newer or older app than the build. A push that hands the version
in fails instead, before anything is sent: make a build from a commit whose tests passed
(`ios/testflight-version.txt`), or wait until the tests of the build's commit have passed, and then
change `submit.txt`.

`en-US/pictures.json` has three lists, `iphone`, `ipad` and `apple-watch`. Each picture has

- `name`: its place and a word, like `1-calendar`; the pictures are shown in the order of their
  names;
- `screenshot`: the test's screenshot it shows, without `.png`. One that ends in `-dark` gets the
  dark ground;
- `headline`: its lines, one entry each (not for the watch, whose pictures are plain screens). A
  line that is too wide for the picture stops the run; it is never made smaller or cut;
- `layout`, when it is not the usual one with the headline above the device: `widgets` (the
  widgets without a device; `other-language` then names the widget screen in Persian) or, on the
  iPad, `beside` (the headline left of an upright iPad).

From `iphone` come the pictures of the 6.9-inch (1320 x 2868) and the 6.3-inch iPhone
(1206 x 2622), from `ipad` the 13-inch iPad's (2752 x 2064), and the watch's are 416 x 496.

`4-pinned` shows the Pinned tab with five dates, where the month is folded to a week
(`pinned-week-en-dark`). With three dates the month stays open, and on the tests' iPhone the table
then ends under the tab bar, with "Clear All" half hidden.

The watch's pictures show the time at which the tests ran: a watch simulator's clock cannot be set
(`simctl status_bar` answers that it is not supported there). So they are new pictures with every
run of the tests; `prepare` takes the ones they replace out of the app's library at Apple.

## What stays on Apple's website

- The copyright line (the version's page, General > Copyright): it names a person.
- The App Privacy answers, which Apple's API can neither read nor publish.
- The review contact details.
- Agreements, tax and banking forms, and the trader status the European Union asks for.
