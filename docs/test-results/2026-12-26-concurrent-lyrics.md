# 26 December 2026 · Two readers, Mango time and offline lyrics

**Updated in place and verified on the DX340 and Pixel 9a.** The old combination could report that a file was missing when two readers requested it together. With the updated Companion and Remote, both request orders returned the same file. The Pixel followed four natural track changes without a tap for the next lyrics. A separate Apple Music song had no matching local lyrics. The last confirmed physical iPhone and Watch still run the older builds.

[Redacted measurements](2026-12-26-concurrent-lyrics.json) · [Previous Pixel run](2026-12-26-lyrics-followup.md) · [Apple device checks still needed](#apple-devices)

## Installed versions and limits

| Physical device | Starting build | Verified installed APK SHA-256 |
| --- | --- | --- |
| DX340, Android 13 | Companion 0.1.0 (1), `3aa83e13…` | `4b238f85f5174a92e1bbe32aa18c4658a1416002e97a0f6641cf749eae5dc765` |
| Pixel 9a, Android 17 | Flutter Remote 0.2.0 (3), `b85e00da…` | 0.2.0 (4), `7a85e969120e8ff04df5a1114f40a291d11c4c11a24e7bc7b8246942ae5fd254` |

* Starting source was `449f5ff0d792b6c161ae401bd1cc8b757ca1a72f` on `codex/source-recovery-checkpoint`. Preserve descendants. The Companion version label is unchanged. Compare the installed APK digest before deciding whether to install anything.
* Before each `adb install -r`, the installed and candidate APKs passed `scripts/verify-android-signing.ps1` and matched the previously verified original signer. Each installed APK was checked again. The Pixel reconnected under its existing approval.
* Both Android devices had USB power. Playback control and lyric file requests used Bluetooth and local storage. Wi-Fi was enabled and Pixel cellular data was enabled. This checks the offline data path with networks available. Strict radio isolation needs a separate run.
* Mango 4.1.37 (240) and Apple Music 7.1.0 (1635) were preserved. Checked app UIDs, permissions, access, approval records, bonds, Music grant, mounts, audio route, radio settings and tracked preferences agreed before and after. Apple Music was selected again and stayed paused at 33,185 ms. Mango finished paused on the same item 21 at 46,014 ms, 1,120 ms earlier than the initial 47,134 ms. The DX340 display was off. No volume tests, listening claims, online lyric searches, Apple Music screen reads, storage changes, pairing or approval changes. We did not reopen Apple Music to recheck its SD Card setting or verify every download.

## Reproduced failure and fix

The Pixel and a previously approved Windows BLE diagnostic requested the **same** automatic Music file on paused item 21 with the player asleep. The PC used its own identity on an authenticated, encrypted link with ATT MTU 517. Each controller had its own request ID. The control channel stayed separate from ADB observations.

| Companion and Pixel | Observed order | Windows BLE result | Pixel result from the request journal |
| --- | --- | --- | --- |
| Previous and 3 | Pixel first | Error 8.157 s after first indication. Error code unavailable | Correct lines in 5,815 ms |
| Previous and 3 | Windows first | Exact file | `LYRICS_UNAVAILABLE` in 8,219 ms, accepted in 71 ms |
| Updated and 3 | Pixel first | Exact file | Correct lines in 6,004 ms |
| Updated and 3 | Near simultaneous | Exact file | Correct lines in 6,635 ms |
| Updated and 4 | Windows accepted before Pixel request | Exact file | Correct lines in 4,952 ms |
| Updated and 4 | Pixel write before Windows started | Exact file | Correct lines in 5,205 ms |

An exact file means 730 bytes compared in memory with the matching local LRC. The Pixel checks used the current title, artist and four visible matching lines. Every completed pair left the player asleep. The two builds had different background subscriber counts. The original had two before the PC joined, the updated one had one. No unknown controller was probed or removed. The measurements are outcomes on these inputs, not comparative speed benchmarks. The JSON uses run-relative seconds for Windows timestamps and elapsed milliseconds for the Pixel request.

* **Cause.** Independent tag scans queued on one worker. The second request could exhaust its eight-second scan budget before identifying the same file. Expiry could be returned as a missing file.
* **Change.** Share only a pending automatic lookup with the same full recording binding and standalone-file rule. Check each controller's lease and current song again on delivery. Cancel the scan after the last reader leaves or the lookup becomes invalid. Keep version picks, phone saves and screen reads separate. Discard stale results. A scan that exhausts its time reports a timeout.
* **Phone and Watch.** A timeout, busy player, changed song or lost Music access has its own message. On the phone, **Try again** for a local check retries Music without opening Apple Music. On the Pixel, the paused 0:47 / 0:59 reading was present in all six build 4 samples, including all four loading samples. It was absent during loading on build 3. Compact layouts can omit this line.
* **Excluded attempts.** A dozing precondition stopped the first setup. A separate Windows authorization attempt timed out before a lyric request after the Companion update. Retrying with a 28-second diagnostic wait instead of 12 seconds worked under the existing approvals. Product timeouts were unchanged. Neither attempt counts as a file read.

## Physical Pixel reader

1. **21 → 22, screen off.** Leave Lyrics open. All 14 stable samples matched the expected title, artist and local file. One sample spanning the change already showed the next saved lyrics. The highlight advanced during playback. A rolling log count initially failed a check as entries aged out. The phone's retained request journal showed three reads before starting playback and none after it in this segment.
2. **Restart.** Stopped the Remote process without clearing data. The new process rejoined and opened item 22 at 1:03 / 1:58 with the saved file, eight matching lines and the 60,480 ms cue selected. The new journal began with handshake, authorization and the next play command. No file request was needed to reopen that copy. This verifies reuse of an existing save. It does not verify a new iPhone save.
3. **22 → 23 → 24, screen off.** Across about 159 seconds the Pixel stayed in Lyrics. All 43 stable captures matched the current title, artist and file (16, 18 and 9 respectively). Both captures straddling a change showed the new title and a reading state with zero old lines. No **Open current lyrics** tap. On item 24 the source briefly reported the previous 64,403 ms tail. No direct screen timer was available while playing asleep. The elapsed field showed a dash and the timed lines followed the playback estimate. At pause it showed 0:36 with the 32,057 ms cue selected.
4. **24 → 25, Mango visible.** An initial keyguard precondition stopped the first attempt before playback. On the repeat the source initially reported a 57,296 ms tail. Mango then showed 0:00. The next readable Lyrics check showed the right recording at 0:08. Pixel request journals for items 23, 24 and 25 show successful file reads in 3,780, 3,851 and 4,762 ms. These are request durations, not total time from each change.
5. **Visible timer and stale state.** Of 23 paired captures, 14 matched the Mango second exactly and seven differed by one second. Two were incomplete, one at rollover and one with an unreadable Mango number. Hiding Mango during playback held 0:29 with **last seen on Mango** at measured ages 9,517 and 13,417 ms. Returning to Mango recovered live readings without pausing. The paused endpoint was 1:09. This comparison used different capture instants and does not establish subsecond precision or reproduce the owner's exact 06:50 example.

An earlier extra replay on the previous builds covered 21 → 22 → 23 → 24 with 86 layout samples and five file checks. The title and ordinal could update at different instants. The next text was first observed by 2.129, 5.523 and 5.126 seconds in that run. Keep the [older outgoing-title capture](2026-12-26-lyrics-followup.md) separate. Sampled results cannot rule out every transient frame.

## Apple Music file coverage

**Unresolved for the checked recording.** On Pixel build 3 the selected paused Apple Music track returned no offline copy and **Find in Music** offered no version. No title match was found among 1,481 public LRC paths. A similar audio file lacked a sibling LRC, differed in metadata and was 267.1 seconds compared with the selected recording's 253.031 seconds. Substituting that recording could give the wrong words or timing. No private downloads or Apple Music screen content were accessed. This is one checked case, not a catalogue-wide count.

For a recording missing a file, use **Lyrics → Add lyrics → Open LRC or TXT file** with a copy you have and **Save offline**. A timed LRC is needed for moving lines. Another option for Apple Music is an exact-title LRC under the shared `Music/<Artist>/<Album>/` folder. Nothing was added to the owner's library. Broader [Apple Music playback and artwork coverage](2026-12-25-pixel-offline-apple.md) remains distinct.

## Windows BLE and Swift model

**Verified separately from physical Apple devices.** A Windows central used the existing approval and requested the Watch update, lyric and Mango timer capabilities. It sent only handshake, authorization, state and local file requests. The diagnostic scheduled each read after checking the incoming recording. It fed real BLE fragments and receipt times into the portable Swift reassembler, state refresh, reader identity, lyric parser, timer and display formatter. This did not run SwiftUI, CoreBluetooth on Apple hardware or WatchConnectivity.

| Segment | Fragments / messages | Portable model result |
| --- | --- | --- |
| Asleep, items 22–24 | 33 / 14 | Three exact files, 20 / 17 / 8 timed rows. Two clears. No direct timer. The paused labels and cues agreed with the Pixel. |
| Visible, items 24–25 | 104 / 87 | Two exact files, 8 / 28 timed rows. One clear. All 75 timer readings accepted. The predicted labels agreed with the Pixel at the comparison points, including **Last 00:29** when stale. |

After the asleep run, the subscription count took time to fall. A single subscriber was confirmed before continuing. No app approval was reset.

## Windows verification

* **Passed.** Flutter 3.41.4 / Dart 3.11.1. Six new regressions failed before the change and passed afterward. Locked offline dependencies, formatting, analysis, 187 focused tests and 1,571 broader filtered tests passed. The two sets overlap. Use the [filtered commands](2026-12-26-windows-mango.md#repeat-the-filtered-windows-checks). The signed local Android release built with `flutter build apk --release --no-pub`.
* **Fixed and rechecked.** Flutter-generated Windows SDK paths triggered two `PropertyEscape` errors in release lint. A first retry reused old findings. The Windows build script escapes only raw drive colons and refreshes the app lint analysis and report. Its lint section passed against the real project and the path rewrite was tested twice on temporary fixtures. Zero errors and five warnings. The complete wrapper was not rerun.
* **Passed.** JDK 21. 146 focused Gradle results, zero skipped or failed. Some tasks reused up-to-date results. Companion debug assembled. Host and source lint had zero errors, 41 and one warnings respectively.
* **Passed.** `scripts/test-swift-protocol.ps1 -LyricsOnly` parsed 27 files and passed 32 portable Swift tests on Swift 6.4.4. Apple SDK and CryptoKit-dependent coverage remain separate. `python -m unittest scripts.test_mac_iphone_tests scripts.test_iphone_transfer` passed 14 fixtures.
* **Synthetic.** Two independent Flutter test processes at an iPhone-like 390 × 844 layout wrote and reopened a real file-backed test store. Four widget cases checked Mango and Apple Music version choice, automatic first save, offline reuse and the explicit send payload. Swift accepted the matching three-cue bilingual fixture and rejected the stale clock. No real Watch transfer occurred.
* **GitHub.** Verify all three push workflows and their artifacts for the exact commit containing this report. Keep the optional signed-device job separate. This update targets only the checkpoint branch.

To repeat the focused Android suites, run these commands in PowerShell with the local SDK and JDK ready.

```powershell
Push-Location android
.\gradlew.bat --offline --max-workers=3 :source-adapters:testDebugUnitTest --tests '*MangoLyricMatchTest' --tests '*MangoPlaybackClockTest' --tests '*MangoTimeTest' --tests '*MusicCatalogTest' --tests '*MusicLyricReadsTest' --tests '*MusicLyricsTest' --tests '*MusicLyricVersionsTest' --tests '*PlaybackPositionTest' --tests '*SourceCallbackGuardTest' --tests '*SourceRequestTest' --tests '*StateChangesTest' :host-app:testDebugUnitTest --tests '*LyricClockTest' --tests '*MangoTimeFeedTest' :controller-core:testDebugUnitTest --tests '*MangoTimerTest'
.\gradlew.bat --offline --max-workers=3 :core-protocol:test --tests '*AuthorizationSessionTest' --tests '*HostReplyGateTest' --tests '*PeerIndicationQueueTest' --tests '*ReplyBudgetTest' --tests '*RequestJournalTest'
Pop-Location
```

## Apple devices

**Pending direct installation and testing on an authorized Mac.** Recover.Me (iPhone 15 Pro, iOS 27.4) was last verified on the earlier build 2. The Series 8 (watchOS 26.6.1) was on build 6. Neither device is confirmed to contain this update. Windows cannot sign or install these Apple targets in this setup.

1. Fetch the verified checkpoint or a newer descendant and preserve local changes. Follow the [Mac steps](2026-12-25-windows-resume.md#finish-on-the-apple-build-host) and [Watch setup](../apple-watch.md#developer-setup-on-mac). Use the same team, profiles, device identities and launcher. Build normal Flutter Release from `lib/main.dart` with Runner and LyricsLive **0.2.0 (4)**, and the native Watch **build 7** with its launcher. Verify signatures and install in place. Preserve app data and approvals. No store upload.
2. Connect both remotes to the updated Companion. Open **Player → Mango Player → Lyrics** on both for the same song, first phone then Watch, and repeat in reverse. Compare each live elapsed time with Mango, including the former 06:50 versus 09:54 case if available. Hide Mango for more than three seconds and verify a stale label or a dash. Restore it during playback.
3. Keep the Watch awake and both readers open through at least two natural changes. Verify the outgoing text clears, the next title and correct local lyrics load without an extra tap and an unavailable file never reuses the last words. Include a slow file, a quick skip and a missing file followed by a match.
4. On iPhone choose a known version in **Find in Music** without overwriting an existing save. Restart Remote and verify that version offline. Open the same reader on Watch and use **Send to Apple Watch** once. Verify the response on iPhone, **iPhone** as the Watch source, and the actual selected lines. A delayed transfer must not replace the next song.
5. Keep physical hearing, the original outdoor accessory, walking, range, bag, calls, battery, strict offline and uninterrupted unplugged 30-minute sleep checks separate. No volume tests, online searches or automatic Apple Music screen reads.
