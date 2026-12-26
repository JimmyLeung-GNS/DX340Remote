# 26 December 2026 · Returning to an interrupted offline read

[Redacted measurements](2026-12-26-interrupted-reader.json) · [Previous Home and wake tests](2026-12-26-mango-wake.md)

**Reproduced on Pixel build 10. Verified on Pixel build 11 for the cases below. Physical iPhone and Watch checks remain open.** The earlier Home test had started with words already on screen. Leaving while the file was still loading gave a different result.

## What failed and what changed

With Mango paused at 47,325 ms on item 21, the Pixel went Home 0.828 seconds after opening Lyrics. The same phone process and Bluetooth session survived. A fresh state arrived after return but no new file request followed. All seven checks from 4.58 through 39.44 seconds showed **Open lyrics again** without any lines. The DX340 display stayed off.

Android can interrupt a file request in `onPause` before Flutter receives its lifecycle event. The native phone bridges now distinguish a foreground interruption (`READER_INACTIVE`) from an invalid song or expired file. The shared reader remembers whether it was checking an ordinary offline file or settling the next recording. It discards the interrupted response and old words. On return it needs the same saved player, source, session and approval, a fresh state and a stable recording. No background lookup, screen read, import, translation, preview, old Watch offer or other action is replayed. An invalid or expired item does not authorize recovery.

## Android hardware

Pixel 9a, Android 17, Flutter Release **0.2.0 (11)**. Verified the original and installed signing identities, retained a private backup of build 10 and used `adb install -r`. The pulled installed APK matched SHA-256 `49f88d6ffc845cc389f7bd68dbbd65f711ab36170a86fcef3b4342d5328dad83`. First ready check at 1.984 seconds. iBasso DX340, Android 13, retained Companion 0.1.0 (1) `69510f37e005aae2c31c9e4436411995470e4b91d3b5487e766e6ba17afab634`, Mango 4.1.37 (240) and Apple Music 7.1.0 (1635).

Both devices had USB power and ADB for observation, input and restoration. The app used Bluetooth and local files. Wi-Fi was available and Pixel cellular enabled. This does not establish network isolation, hearing or audio quality. Times below are observation times. The first matching check is an upper bound, not a measured render latency.

| Case | Result on build 11 |
| --- | --- |
| Home during item 21 file transfer, twice | Home after 0.906 and 0.937 seconds. No hidden requests. One state and one local lyric request on each return. **Reading** at 5.22 and 5.28 seconds. Four correct timed lines at 11.16 and 11.11 seconds and again at 16.97 and 16.89. Same title and artist, 0:47 of 0:59, no tap. |
| Natural 21 → 22, then full restart | Four matching lines changed to five from the saved choice with no tap or further file request. Paused at 6,160 ms. A fresh phone process reconnected automatically, first ready check at 4.62 seconds. Reopening Lyrics showed the same five saved lines at 0:06 of 1:58 without another file request. |
| Home 1.125 seconds after opening on playing item 21 | Away for 11.38 seconds across the natural change. One fresh state on return, no further lyric request while away or after return. Five matching saved lines for 22 at 4.92 and 10.09 seconds. No old words or manual reopen. |

The DX340 display stayed off throughout these checks. On the same paused Apple Music song, the 270 × 270 cover crop matched before and after Home with 32,118 distinct colors. The reader returned to **No offline lyrics yet** by the first check at 3.95 seconds. **Find in Music** had no match and **Add from phone** was available. Three local queries covered initial open, return and the list, none hidden. The rolling log count for state was unchanged, but the time-filtered process trace showed one return state request.

**Content gap still open.** One repeated Apple Music cover does not establish library coverage. This title also had no match in the earlier 1,481-file LRC inventory. Separately, [the local library check](2026-12-26-music-results.md#what-the-local-library-can-provide) found 1,585 of 3,066 FLAC/WAV files without a same-name sidecar and no common embedded lyrics in the bounded header scan. No online search, automatic Apple Music screen read or private download access.

## Long Mango run with two Bluetooth clients

**Pixel and DX340.** Left Lyrics open across natural changes 7 → 8 → 9. Of 83 paired direct timer observations, 45 were equal, 37 showed Pixel one second behind, and one showed Mango 00:15 and Pixel 00:13. All ten around 06:50 and all ten after wake were within one second. Mango 06:50 paired with Pixel 06:49, then both showed 06:51. Maximum burst capture midpoint separation was 164 ms. Five OCR cases were checked visually using only timer crops. The slower reader inspections were excluded from paired timing.

At the first change the raw media session still said 263,342 ms. Pixel showed 0:01 of 9:54. During sleep the phone marked **Last 6:54**, with three distinct highlighted lines. The display stayed off through the second change. The raw session said zero and Pixel showed a dash for the unavailable Mango reading. All 40 reader checks had the correct title and artist, 38 showed matching lines and two were loading. No distinctive line from the other file appeared. First matching inspections after the changes were at 11.64 and 12.29 seconds. No manual reopen.

**Windows Bluetooth observer.** The existing authenticated second client received all three local files byte for byte. The long file was 18,066 bytes, compressed to 7,388 bytes in 21 fragments, with 24.812 seconds total request time. No clock indication reached this client during the 19.015 seconds between the first and last fragments. This interval needs investigation.

**Portable Swift replay.** The replay of that Windows trace accepted 723 direct timer indications, cleared two prior files, decoded 49, 188 and 42 timed rows and showed 06:49 at the comparison point. All three sleep checks showed **Last 06:54**. Only one of the three matched the exact Pixel cue. The checks were not simultaneous and the phone UI captures spanned 2.5 seconds. The cause remains unverified. This is not a physical Watch result.

**Restoration.** Mango paused on item 21 at 47,197 ms, 128 ms earlier than the first check. Apple Music remained paused at 33,185 ms and was selected again on the Pixel. The Windows client disconnected and one phone subscription remained. The display was off. Compared package identities, permissions, preferences, grants, approvals, bonds, storage mounts and radios. No volume test, storage change, FLAC write or download relocation. SD Card remains the previously confirmed Apple Music destination.

## Windows and hosted checks

* Flutter 3.41.4 with `flutter pub get --offline --enforce-lockfile`. Of 28 new interruption checks, 16 reproduced failures and 12 guards held before the fix. All 28 passed afterward. The earlier full run passed 1,885. After the last simulator fixture, 375 focused and 1,802 wider tests passed using `flutter test --no-pub --concurrency=1 --name '^(?!.*[Vv]olume).*'`. Analysis and the production Android Release build from `lib/main.dart` passed. Lint had zero errors and five warnings. Companion code did not change since its 601-test run.
* Swift 6.4.4 parsed 28 files. All 40 portable protocol tests, 135 screen matcher checks and four status bar checks passed. Shell syntax passed. Python passed 49 Mac preparation checks, four device checkpoint checks and eight transfer checks.
* [The parent commit](https://github.com/JimmyLeung-GNS/DX340Remote/commit/299c6dd563c03fc6d973a251ededb43872a8e7d8) passed [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51948603316), [Apple preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51948603309) and [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51948603311). Verify the new SHA independently.
* The new Debug-only simulator check uses [Flutter lifecycle events](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html) and [Apple simulator commands](https://developer.apple.com/documentation/xcode/interacting-with-devices-using-the-command-line). Switch to Settings during a pending synthetic Apple Music local read. Return to the same process after three seconds. Require a pause, cancellation, fresh song check and two captures of the next file with no previous words. Inspect `flutter-lyric-switch.json` and the away/back images on the hosted Mac runs. This checks the shared UI with synthetic data, not a physical Apple Music session or BLE.

## Physical Apple checks

**Pending.** Last confirmed Recover.Me iPhone 15 Pro (iOS 27.4) had build 2 and Series 8 (watchOS 26.6.1) had build 6. Windows cannot perform their signed installations.

1. On the authorized Mac, [read installed versions](../mac-iphone-quickstart.md#check-the-installed-builds-first). Preserve bundle IDs, signing team, approvals and data. Install the ordinary Flutter Release from `lib/main.dart` and LyricsLive **0.2.0 (11)**, plus [Watch and launcher](../apple-watch.md) **0.2.0 (10)** in place. Verify device versions and labels again. Keep credentials and receipts private. No store upload.
2. Compare the real phone and Watch against Mango around 06:50 and after wake. Record stale labels and highlighted cues separately. Observe a long file transfer on both clients.
3. Leave both readers open across 7 → 8 → 9, 21 → 22 and a miss followed by a match on 14 → 15. Expect the old words to clear and the next matching file to open without another tap. Repeat with Home immediately after opening Lyrics, across a song change and with a brief Watch dim. Test a short foreground link interruption separately.
4. Choose a local file in **Find in Music**, restart the phone app and verify that choice offline. With both awake on the same song, explicitly **Send to Apple Watch**. Confirm the acknowledgement, Watch **iPhone** heading, correct words and timing. Reject changed-song or dimmed offers. Never resend automatically.

Keep the original street accessory, walking, bag, range, battery, call, strict cellular-off and unplugged continuous sleep tests separate.
