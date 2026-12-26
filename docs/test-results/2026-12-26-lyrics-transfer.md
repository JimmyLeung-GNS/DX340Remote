# Mango time during a local lyric transfer

**26 December 2026 · Windows, DX340 and Pixel 9a.** The owner saw the wrong elapsed time and old lyrics or a request to reopen them. The last confirmed installations on the iPhone 15 Pro and Series 8 were builds **2 and 6**. They predate these fixes. Neither Apple device was installed or observed from Windows. See [the physical Apple checklist](#physical-apple-checks).

## What changed

An approved reader used to miss every Mango timer tick while its own file was in flight. In the [previous run](2026-12-26-lyrics-sleep.md) the Windows reader received 00:04 at 298.266 s. That was still the last direct reading at file completion at 318.547 s. A subsequent check at 319.813 s showed 00:25. The 21 fragments occupied 18.109 s. That gap can leave a display stale during a transfer. It does not establish the cause of every reported discrepancy.

Companion can now send a new observation between confirmed local file fragments on the interested link. It gives waiting controls priority, never queues a history of readings and skips short, narrow or late transfers. [The limits](../../protocol/specification.md#visible-mango-timer-optional-v1) preserve the original timeout. No player wake, automatic Apple Music screen read or network request was added.

## Saved choice on Pixel before the Companion update

The DX340 remained asleep throughout this check. Pixel build 6 made one local read on item 21. On the natural switch to 22 it showed the saved copy without another tap or lyric request. Mango paused at 6,771 ms. After stopping and relaunching the Pixel process without clearing data, the saved link was ready at the first check 4.12 s later. Opening Lyrics once in that new process showed **Saved offline**, elapsed 0:06 of 1:58 and the same five matching visible lines, with zero lyric requests in the new process. No line was highlighted at that position. The check used Companion `b391220a…`. Mango was returned to item 21, paused at 41,275 ms.

## Android and Bluetooth

The original Companion certificate, installed APK and candidate were checked before an in-place update on Android 13. Companion 0.1.0 (1) now has SHA-256 `83342745d14aa954dd3019498016657cba354150ccdb5e66d3ff098e735b0acd`. The Pixel 9a on Android 17 retained Remote 0.2.0 (6) `1b175886f8906b03327fea8ce939c8fdc60fca04161caeaaaadb987aa0dbd237`. Mango was 4.1.37 and Apple Music 7.1.0. Phone control resumed with the DX340 screen still off. The first ready check was at 2.98 s. Two controllers were connected before the update with one timer subscriber. At the first post-install check one controller and one timer subscriber were connected.

USB supplied power and observation. Control and the Music file transfer used authenticated Bluetooth. Wi-Fi was available and Pixel cellular was enabled. This run cannot establish radio isolation, street performance, unplugged endurance, hearing or physical Watch delivery.

### Measurements

[Numeric evidence](2026-12-26-lyrics-transfer.json) excludes lyrics, device identifiers, pairing data and media paths.

* **First attempt stopped.** The read-only Windows controller received the first file. The following combined connection and paused-session check failed before playback. The diagnostic did not distinguish a closed Windows link from a changed session snapshot. Both players stayed paused. The repeat recorded those conditions separately.
* **Verified on the repeat.** The Pixel and the already approved Windows diagnostic connected with one clock subscription each. The Windows controller loaded all three public files byte-for-byte in 6.578, 9.422 and 4.313 s. On item 8, the 18,066-byte file compressed to 7,388 bytes. The first to last of its 21 fragments took 5.281 s. The controller received fresh, matching 00:10 and 00:13 observations after fragments 9 and 18. The earlier run used a third connection. This comparison establishes that timing can arrive during a file, without isolating a transfer speed change.
* **Pixel and Mango.** Across 83 paired captures, 56 elapsed times were equal and 26 differed by one second. The Pixel digits were outside the sampled area during one loading transition. Two other incomplete OCR results were read directly from the clock images. Around the reported error both devices showed 06:49 and then 06:50. When Mango reached 06:51 the Pixel still showed 06:50. The first pair on wake read 07:36 on both devices. All ten wake pairs were within one second. Keep the [earlier first-wake discrepancy](2026-12-26-clock-refresh.md) separate.
* **Lyrics open throughout 7 → 8 → 9.** All 38 successful reader observations matched title and artist. One separate UI hierarchy read timed out. Two samples showed the new title and a loading state with no previous words. The other 36 contained the correct lines. The first matching samples were 12.52 and 11.89 s after the respective observed changes. These are sample times, not the exact load durations. No tap to reopen was needed.
* **DX340 display off.** Three Windows state reads returned advancing positions while the Pixel kept **Last 6:52** and **Timed**. Its highlighted line advanced to cues at 422,330, 431,760 and 446,220 ms. After a second sleep with a last reading of 09:03, the screen stayed off across 8 → 9. The Pixel discarded both the old time and the previous words. Six samples of item 9 showed no direct reading. A matching file and moving highlights appeared without waking the DX340.
* **Portable Swift replay.** The Swift model processed 848 fragments, 786 messages and 760 timer readings, cleared two previous documents, loaded files with 49, 188 and 42 timed rows and agreed with the three highlighted cue times after the first sleep. After pausing the last song the label read 00:49. This was a Windows test of the model.
* **Restored.** The Windows reader disconnected. Mango returned to item 21 at 40,154 ms, 1,121 ms earlier than its starting position. Apple Music was reselected on the Pixel and stayed paused at 33,185 ms. The DX340 display was off. The inventories matched for app identities, permissions, approved controllers, bonds, preferences, headset route and storage mounts. No volume tests, online lyric searches, Apple Music screen reads, download changes, backup edits or store uploads.

### Local checks

The Android debug build and 131 scoped Kotlin tests passed on JBR 21. Companion debug lint reported zero errors and 41 warnings. The tests include a fragmented 10,292-byte reply interleaved with timers at payload capacities 112, 182, 207, 208 and 512. They cover queued controls, closed links, timeouts, lost authorization and invalid readings. Windows passed 36 Mac preparation Python tests, 117 screenshot matcher cases and four status bar cases. The latter used text inputs without Apple Vision.

The Watch reader now uses a white close icon on a dark circle. The previous simulator screenshots showed a pale blue icon on a similar blue background. The Watch simulator check now requires the expired reading on screen and a missing song between the iPhone choice and the next local file. It must clear the previous words, reject the late offer and load the next file without an extra tap.

## Hosted checks at the preceding checkpoint

The [previous shared iPhone and staged failures](2026-12-26-lyrics-sleep.md#other-readers) remain recorded. On [de474860](https://github.com/JimmyLeung-GNS/DX340Remote/commit/de474860c62bfa0eecd6096087aebaae1c4a7056) all three runs and artifact hashes were verified.

* [Native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51900828419) passed 109 Swift tests and built the unsigned Watch app.
* [Shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51900828424) passed 1,722 Flutter tests. The ordinary arm64 iPhoneOS Release used `lib/main.dart`, with Runner and LyricsLive 0.2.0 (6), unsigned. The simulator reopened six saved rows. Its explicit Watch offer hash matched the input to the watchOS 26.5 Series 11 simulator. The four Watch images showed two simulated song changes, **Last 06:50**, the chosen bilingual line and then the next song. This used synthetic bytes through the runner. It did not exercise WatchConnectivity.
* [Staged Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51900828368) passed preflight and simulator checks with 109 Swift and 1,722 Flutter tests. It independently reopened the saved file.

## Hosted checks for this transfer change

All three GitHub runs and their artifact digests matched [532ae310](https://github.com/JimmyLeung-GNS/DX340Remote/commit/532ae3100fdaeca4d55ead12a89b6566e858caec). These checks cover the previous phone 6 and Watch 7 source.

* [Native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51906679961) passed 109 Swift tests and the unsigned Watch and launcher build.
* [Shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51906679882) passed 1,722 Flutter tests. The ordinary iPhoneOS Release and LyricsLive were unsigned 0.2.0 (6). The synthetic six-row choice reopened after relaunch. Its offer hash matched the Watch simulator input. Five Series 11 watchOS 26.5 screenshots showed the first song, corrected cue and **Last 06:50**, the iPhone version, the missing-file screen without the old words, then the next song. The runner supplied the bytes. WatchConnectivity and physical delivery remain untested.
* [Staged Mac](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51906679975) passed preflight and simulator checks with 109 Swift and 1,722 Flutter tests. It separately reopened six rows.

## Physical Apple checks

**Superseded build numbers.** Use the [newer phone 7 and Watch 8 checklist](2026-12-26-file-before-clock.md#physical-apple-checks) for a new installation. The following steps describe this earlier checkpoint.

On the authorized Mac, follow the [device build steps](../mac-iphone-quickstart.md) and [Watch notes](../apple-watch.md). Verify an in-place install of the ordinary personally signed iPhone Release with LyricsLive **0.2.0 (6)** and Watch **7** with its launcher. Keep the existing signing identities, app data, approvals and pairings. Do not use simulator capture targets for personal installations.

1. With both screens on Lyrics, observe a new long recording around 06:50. Observe time during a large file read. Check that a screen sleep ages the last direct reading and a later visible reading replaces it. Briefly interrupt the iPhone during a pending refresh and check that the timer resumes.
2. Follow two natural changes with the readers open, including one while the DX340 sleeps. Check that old words clear and a matching local file opens automatically. Include a miss followed by a match. Keep the Watch awake. Record which devices actually show the expected words.
3. On the iPhone, choose a local version, relaunch and verify the saved choice. Send it once to the awake Watch on the same recording. Verify the acknowledgement and actual Watch text, then verify a late offer cannot replace the following song. Keep the [unmatched Apple Music case](2026-12-26-concurrent-lyrics.md#apple-music-file-coverage) separate. A recording without a matching local or saved file cannot supply offline lyrics.
