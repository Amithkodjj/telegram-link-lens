# Link Lens - see where a link really goes before it opens (iOS)

Tap a link that only looks like a site you know, and Telegram stops it before it opens. A magnifying lens sweeps
across the address and stops on the letter that gives it away: a Cyrillic "а" in place of a Latin "a", the number "1"
in place of an "l", a famous name in front of someone else's site. The real address is shown beside it, in green.
Everything is checked on the phone; nothing is sent anywhere.

[![A fake telegram.org caught by a Cyrillic letter, reporting it, a famous name in front of another site, the number 1 in place of an l, a short link, and where it really goes](Media/preview.jpg)](Media/link-lens.mp4)

▶︎ [Media/link-lens.mp4](Media/link-lens.mp4) - the feature in the iOS Simulator (2160×2160, 60 fps, 26 s, with sound).

Pure UIKit and Telegram's own components, no new dependencies, no server changes.
11 files, +2198: two new modules, `LinkLens` (the check, with unit tests) and `LinkLensScreen` (the sheet), and hooks
in 5 existing files. Builds with the project's own Bazel setup (`-c dbg`, `sim_arm64`).

## How it works

- **When it appears.** Every link opened from a message goes through the check first. A link with nothing wrong opens
  exactly as before, with no extra step. Only a link that looks wrong gets the sheet, instead of opening.
- **Three answers.** Red, "This link looks fake": the address imitates a known site. Orange, "Check this link first":
  something is worth a look (a short link, a bare number address, a throwaway ending). Green, "No warning signs".
  The header is Telegram's own: a coloured circle with a white animation that plays once (the stop hand from
  Telegram's new-login warning for red, Telegram's shield for orange and green).
- **The lens.** The address is written out letter by letter in a monospaced font. A round lens sweeps across it,
  magnifying what is under it; the letters that give the address away turn red as it passes, with a light tick on
  each. It springs back, parks on the first one, pulses, and lifts away so the whole address reads cleanly. Below:
  "Real address telegram.org" in green, and one plain line per marked letter ("Cyrillic а, not Latin a",
  "The number 1, not the letter l").
- **What it catches.** Letters from another alphabet that look Latin (also when the address is written in punycode,
  `xn--…`); a mix of alphabets in one name; digits and letter pairs that read as letters (`0`/`o`, `1`/`l`, `rn`/`m`,
  `vv`/`w`); one-letter typos of a known site (a swap, a missing or a doubled letter, a similar-looking letter); a known
  address in front of another site (`telegram.org.verify-login.ru`); a known name inside another site's name
  (`telegram-premium.app`) or with another ending (`telegram.cc`); text before an "@" that hides the real site;
  invisible and direction-changing characters; `javascript:` and `data:` links; short links; bare IP addresses; endings
  often used by throwaway sites. The known sites are Telegram's own (telegram.org, t.me, telegra.ph…), Fragment,
  wallets and exchanges, and large services, each with the addresses it really uses, so `google.de`,
  `lh3.googleusercontent.com` or `www.telegraph.co.uk` stay quiet.
- **Report.** On every sheet, beside Open Anyway. The site is remembered on the phone, and Link Lens always warns about
  it from then on ("You reported this site before", with a flag). A link that came in someone else's message also opens
  Telegram's own report form for that message. Telegram's own sites and short-link services are never flagged as a
  whole, so one report can't block every bit.ly link.
- **Show where it goes.** A short link (bit.ly, tinyurl, t.ly…) gets this button. One tap asks the short-link service
  for its redirect, without opening the page: a request with no cookies that does not follow the redirect, stopping at
  the first address that is not another short link. The sheet then swaps for a fresh check of the real address
  ("bit.ly/github leads to github.com"), lens and all. If the service doesn't answer, the button says so and shakes.
  This is the only part that uses the network, and only when tapped.
- **Check Link.** A new item in a link's long-press menu (Telegram's own search icon) opens the same sheet for any
  link, including safe ones: green, with Open Link and Copy Link.
- **Feel.** The card springs up from the bottom, can be pulled down to close, and its buttons sink under the finger.
  Day and night themes follow the app. With Reduce Motion the sheet fades in and the marks are shown at once, with no
  sweep; for VoiceOver the address panel reads out the address, every marked letter and the real address.

## Repository

| Path | What |
|---|---|
| `submodules/` | The changed and new files, at their paths in Telegram-iOS. Copy over the repository. |
| `link-lens.patch` | The same change as one patch. |
| `Media/link-lens.mp4` | Demo. |
| `Media/preview.jpg` | Stills from the demo. |

Where the code lives:

| File | What |
|---|---|
| `LinkLens/` | **New module**, Foundation only. |
| `…/Sources/LinkLens.swift` | The check: lookalike letters, punycode, alphabets, typos, the site's own name, known sites, the verdict, the notes, reported sites. |
| `…/Tests/LinkLensTests.swift` | 12 tests: fakes that must be caught, everyday links that must stay quiet. |
| `TelegramUI/Components/LinkLensScreen/` | **New module.** |
| `…/LinkLensScreen.swift` | The sheet: header, lens, address row, notes, buttons, motion, swapping in the revealed address. |
| `…/LinkLensUnshortener.swift` | Asks a short-link service where it leads, without opening it. |
| `OpenUserGeneratedUrl.swift` | Shows the sheet instead of opening a link that looks wrong; Report. |
| `ChatControllerOpenLinkContextMenu.swift` | "Check Link" in the link menu. |
| `ChatController.swift` | Passes the message a link came from, for Report. |
| `TelegramUI/BUILD`, `OpenUserGeneratedUrl/BUILD` | The new modules and their dependencies. |

## Apply

Applies cleanly to [TelegramMessenger/Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS) `master`
(`24638bc69bd083981b178dd1e7f921eebbf7fc46`):

```sh
git apply link-lens.patch
```

or copy `submodules/` over the repository. Then build as described in the Telegram-iOS README, with your own API id.

The check runs as a host test, no simulator needed:

```sh
./build-input/bazel-<version>-darwin-arm64 test //submodules/LinkLens:LinkLensTests
```

## Notes and limits

- The video was recorded in the iOS Simulator on a real account, with test links sent to Saved Messages. The status bar
  was set to 9:41, and the take was cut, framed and given its camera moves for the video. The touch markers, the music
  and the click sounds were added in the edit (the music is generated for this video); everything on the phone is the
  app running this code.
- In Saved Messages, Report only flags the site on the phone: Telegram can't take a report of your own message.
- The list of known sites is written in the code; a server-side list would keep it current.
- Only English strings are used (written in the code); other languages show English.
- Checked in the simulator: the red, orange and green sheets, the lens, Report and the toast, a reported site warning
  again, Show where it goes with a live short link and a dead one, Check Link from the menu, Copy Link, night theme.
  Not checked: VoiceOver and Reduce Motion in use, a report of someone else's message, a device, or a release build.

## License

An unofficial change to [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS), not affiliated with Telegram,
published openly so that it can be used under the terms of the original project.
