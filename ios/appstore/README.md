# The App Store page of the iPhone app

This folder is what `.github/workflows/ios-submit.yml` sends to Apple for the iPhone app, with its
iPad and Apple Watch parts. It is kept here because a store reads it from here (decided 2026-12-30,
rule `store-materials-not-on-github` in `qa/decisions.yml`); nothing else belongs in it, and no
picture. The Mac app is another version at Apple and has no workflow yet, so its texts are not here.

| File | What it is |
| --- | --- |
| `settings.json` | The name, category, URLs, age rating answers, price and availability. |
| `en-US/subtitle.txt`, `keywords.txt`, `promotional_text.txt`, `description.txt` | The English texts of the page. Apple takes 30 characters for the subtitle, 100 bytes of keywords, 170 characters of promotional text and 4000 of description; a longer text stops the run before anything is sent. |
| `en-US/whats_new.txt` | "What's New in This Version". Apple takes none for an app's first version and asks for one from the second on, so the file is added with the second version. |
| `en-US/pictures.json` | The store pictures: which there are, in which order, each one's headline and the screenshot it shows. See below. |
| `submit.txt` | Names the version to prepare and hand in. Not there until a version is to be handed in. See below. |

Apple's App Store has no Persian listing, so there is only `en-US`; a `fa` folder is refused.

## What a push to master does

A change in this folder (or to the scripts that read it) starts the workflow; a change to the apps
does not, and nothing here starts the Mac tests.

1. Always: `status`. It reads what Apple has, prints it, and ends with what still blocks a
   submission. It changes nothing.
2. If `submit.txt` exists: `prepare`. It makes the version at Apple (or renames the one that is
   open), attaches the build, and sets the release type, the settings, the texts and the pictures.
   Only what differs is sent, so running it twice changes nothing. A version that is in review or
   further is left alone. It never writes the copyright line, the review contact details or the
   App Privacy answers.
3. If the push changed `submit.txt`: `submit`. It hands exactly that version and build to App
   Review.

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

Nothing else may be in the file: no comment, no fourth line, no empty line between the others. A
file that cannot be read stops the run before Apple is asked anything.

`submit` hands nothing in, and says why, when

- Apple has no such version, or the build attached to it is not the one on line 2;
- the build is not valid, or has expired;
- the release type at Apple is not the one on line 3;
- `status` still lists anything that blocks (a missing text, picture, copyright line, age rating,
  price, review contact detail, an unanswered export compliance question, ...);
- Apple still has an earlier submission of the app, or a submission that was put together on
  Apple's website and never sent holds anything but this version.

If the version is in review already, or further, it says so and does nothing: running a run again
never hands a version in twice, and nothing here ever cancels a review. A run whose commit no
longer has what master has in this folder prepares and hands in nothing; the newer change's run
does. Should a run that was to hand a version in be cancelled or skipped that way, merge a change
to the file again (adding or taking out the third line `manual` changes the file and not its
meaning).

After a rejection Apple gives the version back. Handing it in again is a new change to this file,
usually with a new build number.

## The pictures

They are not kept here or anywhere else on GitHub. `ios/scripts/appstore-pictures.py` makes them in
each run from the screenshots of the newest run of `ios.yml` on master whose `ui`, `ipad` and
`watch` jobs passed, and before that one the run of the commit the build was made from; it prints
both commits and warns when they differ. They are sent to Apple and kept 14 days as the artifact
`app-store-pictures` of the run, so that they can be looked at before a version is handed in.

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

## What stays on Apple's website

- The copyright line (the version's page, General > Copyright): it names a person.
- The App Privacy answers, which Apple's API can neither read nor publish.
- The review contact details.
- Agreements, tax and banking forms, and the trader status the European Union asks for.
