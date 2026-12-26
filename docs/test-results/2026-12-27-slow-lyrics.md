# 27 December 2026 · Offline lyrics across natural song changes

[Measurements without song text](2026-12-27-slow-lyrics.json) · [Earlier two-reader run](2026-12-26-two-reader-timing.md) · [Physical Apple checks](#physical-apple-checks)

The owner still saw the wrong time and a request to reopen Lyrics on both Pixel and Apple devices. **Reproduced an elapsed-time error that survived a correct 06:50 display.** The next song could have the correct file but no moving highlight. A separate interrupted-reader case and a slow Bluetooth transfer also needed fixes.

**Verified on the updated Pixel and DX340.** Both screens showed 06:50 on the 09:54 recording. The Pixel followed 7 → 8 → 9 and then 21 → 22 → 23 → 24 → 25 with no reopen tap. The latter sequence ran entirely with the DX340 display off. The new Apple builds still need signed installation and the same checks on an iPhone and Watch. Queue item numbers below refer only to this test.

## What changed

* **Mango position.** On run 33B all 81 readable time pairs agreed within a second. Yet the first playback callbacks for items 8 and 9 carried **263,310** and **593,379 ms** from the preceding recordings. The host sent **263,529** and **192,999 ms**, the latter already the end of item 9. Correct words appeared but the opening instrumental section and the first sung cue were missed. This explains why verifying only the visible timer or file name is insufficient.
* **Companion correction.** A resume can leave the old playback estimate far from the actual end. For the existing narrow rollover check, Companion can now use two recent, independently advancing seconds it already read from the visible Mango timer. The recording, normal speed, consecutive queue item, adjacent end sample and boundary must all match. A duplicate cannot extend the evidence. A pause or new seek invalidates the old estimate. No extra screen read, wake, playback command or seek is issued for this correction. In run 35B the new callbacks still contained **263,241** and **593,311 ms**, but the host sent **243** and **200 ms** on the incoming recordings. Three regression tests failed on the earlier implementation and passed with the fix.
* **Phone reader.** On Android and iOS the reader stops an outstanding song-change timer when covered by a dialog and rechecks the latest recording on dismissal. Old words are cleared even while covered. Metadata gaps show **Waiting for song details**. A fresh state from the saved connection is still required after Home. No lookup while hidden, replay of an edit or automatic opening of an Apple Music panel.
* **Transfer.** A long local file can compete with two timer streams. Companion now accounts for lookup time, recent confirmation speed and each reader's last timer. A timer with the full recording key fits one 182-byte indication. Controls keep priority. Kotlin and Swift can wait beyond 30 seconds for a progressing file only when at least two fragments match the active request, host and exact Music key. Ten seconds of inactivity or 45 seconds total ends the wait. No unfinished lyrics are displayed. The Flutter bridge allows two further seconds for the callback. See the [protocol](../../protocol/specification.md#visible-mango-timer-optional-v1).
* **Watch cue timing.** Repeated state projections from one confirmed source observation could overwrite a known cue correction when the screen slept. The Watch now checks the current grant, revision, recording, positive rate and direction. A projection cannot make an expired second look fresh. An actual seek, pause or changed recording supersedes it.

## Android devices and controls

| Device | Verified in place |
| --- | --- |
| DX340, Android 13 | Companion 0.1.0 (1), installed APK SHA-256 `85168a3404633e1d751d6898902dabeb56eb7f5bb1f0eb12d6aa779d3ba87573`. Mango 4.1.37 (240) and Apple Music 7.1.0 (1635) retained. |
| Pixel 9a, Android 17 | Flutter Remote 0.2.0 (13), release APK SHA-256 `388e24598d3507b8f4ae314a325c15b591467c379d592e1d28ef0aa507a638fc`. Build 12 covered dialog return, build 13 added the progressing-file wait. |

Checked the original signer against the installed package before each replacement, used in-place updates and verified the installed APKs. Updates addressed the reproduced timing, reader and transfer failures. First ready checks for phone 13 and the final Companion were at 2.032 and 2.906 seconds respectively, with the player display off. Keep these installations unless a further fix requires replacement.

Bluetooth carried the requests. Tests used local files, saved versions and a wired headset route, with USB connected. Network interfaces were available. **Strict cellular-off and unplugged tests remain open.** Measurements used the Mango display, Android playback session, Companion state and Pixel accessibility tree or cropped digits. These are visual and state observations. No hearing or audio-quality result.

## Long recording and two connections

An existing approved, authenticated and encrypted Windows Bluetooth client requested only diagnostic state, timers and Music files using the Watch profile. It joined the actual Pixel as a second client, negotiated MTU 517 and disconnected after the run. One subscriber remained. The results for this client and for Swift replay are separate from the physical Pixel.

**35B, final Companion and phone 13.** Resumed item 7 at 10,410 ms. The open Pixel reader showed the right title and artist in **42/42** checks, with matching words in 40 and **Reading** in two. No distinct neighboring lyrics or manual reopen prompts were observed. First checks with words were 12.130 and 12.638 seconds after the observed changes. These are check times, not exact load latencies.

* Of 78 paired time captures, 46 matched exactly, 30 showed the Pixel one second behind and one showed it two seconds behind. A blank Pixel crop at 00:04 was excluded. Eleven uncertain or important pairs were checked visually. At 00:25 during the long file the Pixel showed 00:23. Both next showed 00:38. This leaves a real short lag under load.
* All ten pairs around 06:50 and all ten after waking were within one second. Mango/Pixel read 06:49/6:48, **06:50/6:50**, 06:51/6:51 and later 08:31/8:30, 08:32/8:32. The 06:50 captures were approximately 24 ms apart.
* Without a fresh visible Mango reading for three seconds, the phone marks the last observed time. Seven sleeping checks retained **Last 6:54** as highlights moved from 427,150 to 498,470 ms. Three later checks retained **Last 9:03**. On a new recording with no visible timer the playing display uses dashes. Only the lyric scheduler advances an estimate. When paused, the reported position is stationary.
* The player stayed asleep into item 9. At +3.598 seconds the old words were gone and **Reading** showed. At +12.638, +19.778 and +28.578 the first eight matching lines and the instrumental section were visible. The first nonblank cue was at 29,362 ms. At +37.108 the selected line matched 35,762 ms. At +46.128 it was consistent with 43,347 ms, but identical words recur twice so the exact cue is ambiguous. Paused at 51,017 ms.
* Windows received all three local files byte-for-byte in 8.656, 26.360 and 7.437 seconds. The middle file was 18,066 bytes, 7,388 after compression, in 21 fragments over 21.422 seconds between first and last. Timers at 10, 14, 17, 22 and 24 seconds arrived during the file. The gap from completion to the next timer was 6.906 seconds. No physical success over 30 seconds is claimed. The extended deadline was exercised in tests.

### Continuous run with the DX340 asleep

In **37D** the Pixel reader stayed open for all five recordings. The player sleep stamp stayed unchanged through the final pause on item 25 at 72,455 ms. No second client participated. The four phone inspections spanning a boundary were excluded. Before and after each accepted inspection the queue item and source identity had to agree. Of **46 stable checks**, 43 had matching words, three showed **Reading** and all 46 showed the expected song. No distinct neighboring words or reopen prompt appeared. No tap was needed between songs.

| Item | Stable checks | First observation with words after change | First host snapshot vs raw session |
| --- | ---: | ---: | ---: |
| 21 | 1 | Already open | 48,478 vs 48,326 ms |
| 22 | 17 | 2.672 s, saved choice | 156 vs 59,371 ms |
| 23 | 9 | 8.892 s | 153 vs 117,354 ms |
| 24 | 8 | 8.984 s | 112 vs 64,347 ms |
| 25 | 11 | 8.974 s | 165 vs 57,297 ms |

Host snapshots are sampled at the change. They are not a live reading of the later highlighted line. For example, item 24 showed six matches during its instrumental section, then the 14,742 ms cue. Item 25 showed the intro before the first words. Some words repeat. The measurement file retains all matching timestamps for each selection.

### Home, restart and missing files

* On build 13, Home interrupted a pending local read. On return one state read and one local request recovered the paused item. In 34B, Home came 1.141 seconds after opening Lyrics and covered 11.52 seconds including 21 → 22. No hidden lyric lookup occurred. The first return check at 4.98 seconds had five correct saved lines. An app restart at 19,959 ms reconnected and reused the saved copy.
* In 36A the player slept through 21 → 22. A fresh phone process reconnected at the first ready check of 4.75 seconds. At **56,682 ms** before and after restart the reader showed the same ten matches and 54,780 ms cue, **Saved offline**, with zero lyric requests after restart. The player stayed asleep. This proves reuse of that existing choice on this Pixel.
* The paused Apple Music recording on phone 13 had the same 270 × 270 artwork crop before and after Home, with 32,118 colors. One local read at opening, zero while hidden, one on return and one explicit **Find in Music** check. The result remained **No matching .lrc**. No automatic Apple Music screen read or online search. [Earlier recording comparison](2026-12-26-concurrent-lyrics.md#apple-music-file-coverage) and [Music inventory](2026-12-26-music-results.md#what-the-local-library-can-provide) distinguish incomplete coverage from a stalled transfer. One saved cover does not establish library coverage. A missing file still needs a matching local or phone copy.

## Failures and previous builds

The [measurement file](2026-12-27-slow-lyrics.json) preserves the earlier APK digests and checks separately. The final result does not erase failed or interrupted runs.

| Run | Observation |
| --- | --- |
| 28A | 71/74 readable pairs within one second, four expired labels and one blank crop. The gap after the file was 9.234 seconds. |
| 29A | 81/81 within one second, one blank. This was still phone 11. |
| 31A, 31B | The first attempt stopped after seven good pairs when ADB could not verify the route. The repeat on phone 12 had 71/71 within a second, one blank and one missed UI inspection. |
| 32A | The Windows client timed out and closed after receiving 17/21 fragments of item 8. Pixel lyrics continued. The external observer and the phone are separate links. |
| 33A, 34A | The LRC inventory command returned ADB 255 during preflight. No playback on those attempts. Subsequent checks ran separately. |
| 33B | All 81 time pairs within a second, item 9 cues **failed** as described above. |
| 35A | Windows link closed after 36.843 seconds and seven timers, cause unknown. The Pixel remained subscribed. Paused at 10,410 ms before 35B. |
| 36B, 36C | After 18 stable checks in 36B an inspection saw item 23 on the phone but the subsequent host diagnostic had changed. **Inconclusive**. Paused immediately and verified six item 24 matches at 1,007 ms. 36C separately followed 24 → 25 with 18 stable checks including one **Reading**. 37D repeated the entire sequence with both sides of each inspection guarded. |

## Automated checks

* **Android.** JBR 21 and Gradle offline. The selected 169 protocol, 250 host, 367 source, 27 controller and seven library tests passed, 820 total. Companion debug assembly passed. Lint had no errors, 41 host warnings, one source warning and none in BLE or controller. The fourteen Mango playback clock cases include the three regressions above.
* **Flutter 3.41.4 on Windows.** PowerShell 7 `./scripts/test-phone-lyrics.ps1` verified the SDK revision, locked offline dependencies and clean analysis. 403 selected tests and four iPhone presentation fixtures passed. Twelve focused slow-transfer tests also passed and overlap this count. Android Release assembly and lint passed with five warnings. An earlier broad run through `flutter.bat` stripped the regex anchor and included simulated volume widgets before it was stopped. The script calls the pinned Dart runner directly for the filter. No device volume command was issued.
* **Swift 6.4.4 on Windows.** Parsed 28 sources and passed 45 portable cases via `./scripts/test-swift-protocol.ps1 -LyricsOnly` with local zlib. The Mac helper suite passed 49 mocked checks. Two fresh Flutter iOS-layout processes saved and reloaded synthetic Mango and Apple Music choices. Swift accepted 188 bilingual timed markers per source, followed 06:50 and rejected a stale clock. No Apple device or WatchConnectivity delivery is implied.
* **Captured messages replayed in Swift.** In 33B, on the same frames, the old Watch logic matched three of the ten sleeping item 8 comparisons and the corrected logic matched all ten. Item 9 still failed for both. In 35B the portable reader processed 738 frames, 686 messages, 665 valid timers, zero invalid timers, two clears and files with 49, 188 and 42 timed rows. It read 06:50 and matched 14/14 sleeping cue comparisons at the capture midpoint. The earlier logic matched 10/14 at midpoint and 14/14 somewhere in the inspection windows. This comparison isolates refresh behavior, not simultaneous wrist timing.
* **Simulated delays.** In 4,356 zero-lookup scenarios the earlier queue had 1,364 transfers reaching 30 seconds and 75 reassembly failures. With the new pacing, 362 reached that threshold and no reassembly failed. The no-file-timer comparison also had 362. With a simulated six-second lookup, 888 reached 30 seconds and six other-reader gaps reached three seconds. See `simulatedDelays` in the measurement file. These are deterministic comparisons, not success rates in the street.
* **GitHub.** The [parent commit](https://github.com/JimmyLeung-GNS/DX340Remote/commit/30168a92286acbab3dba04959b4ec8eb9969ae9f) passed [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51964668158), [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51964695985) and [Apple preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51964698763). Check each newer SHA separately, including simulator evidence and archive digests. Hosted jobs do not install personal builds.

## Final device state

Rechecked the physical session and inventory after restoration. Mango paused on item 21 at **48,062 / 59,999 ms** (32 ms after the baseline for the final Companion). Apple Music stayed paused at **33,185 ms** and was selected again on the Pixel. One subscriber, player display off. Compared inventory, preferences, approvals, bonds, runtime grants, route, radio settings and mounts. No changes to the music, backups or storage destination. Apple Music's last verified destination remains SD Card. No check of private downloads or every track's integrity.

## Physical Apple checks

**Blocked on Windows.** Last physically confirmed were Recover.Me, iPhone 15 Pro on iOS 27.4 with build 2, and Series 8 on watchOS 26.6.1 with build 6. These are historical. Verify actual installations before changing anything.

1. On the authorized Mac [check versions and provenance](../mac-iphone-quickstart.md#check-the-installed-builds-first) before and after installation. Use `python3 scripts/mac-iphone-tests.py installed-versions --iphone "$IPHONE_ID" --watch "$WATCH_ID"`. Use the normal iPhone Release from `lib/main.dart` with LyricsLive **0.2.0 (13)** and the [Watch and launcher](../apple-watch.md) **0.2.0 (11)**. Keep team, IDs, data, approval and signing files local. No uninstall or store upload.
2. Leave Lyrics open on the two physical Apple devices. Compare 06:50 on the 09:54 recording to visible Mango, sleep past three seconds and check **Last**, then wake. Repeat 7 → 8 → 9 and the shorter 21 → 25 asleep. Require the old words to clear, dashes on a new song without a timer, the right file, the opening instrumental section and the first timed line. Include returning from a dialog or Home during the read. Log any timeout and each device separately.
3. Select a matching local version in **Find in Music**, restart and confirm offline reuse. On the same recording with both devices awake, explicitly **Send to Apple Watch**. Verify actual acknowledgement, the **iPhone** label and advancing correct highlights. Reject a changed recording or a dimmed wrist. Test a missing file separately. No online lookup, automatic Apple Music screen read, volume test or storage change.

Keep street accessory changes, walking, range, bag, battery, calls, strict cellular-off and uninterrupted unplugged sleep as separate open checks.
