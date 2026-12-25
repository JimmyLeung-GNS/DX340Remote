# Windows follow-up · 26 December 2026 · 01:15 HKT

This continues the [Windows handoff](2026-12-25-windows-resume.md) at `c1b199f34ff76c993f1f5099a418c010bb3e9d08` on `codex/source-recovery-checkpoint`. The Android tests below used USB for diagnostics and the apps’ Bluetooth link for control. They establish phone display and source behavior. Wi-Fi was enabled on both devices and cellular data was enabled on the Pixel. No online lyric lookup or Apple Music screen read was requested. Strict network isolation, headphone audibility and audio quality remain separate.

## Installed and verified on this PC

| Device | Before | Installed at the end |
| --- | --- | --- |
| DX340, Android 13, Companion 0.1.0 (1) | `12f78fc3c5b3d60972f25e3d2eba2d0b155681f17a393cf234bc14cafddbe190` | `3aa83e1324036b9e8c3898c690f252bb6a5e01627c9b3b172490a3508ea22df6` |
| Pixel 9a, Android 17, Remote 0.2.0 (2) | `d095cc0326713bcef01a9375afd32e7fe8c8308b3729141d4d75568e845cc0ad` | `ab690fef30b77ab1bce22bbe8199250fdd01d67ae92f2588e4c97aee2383614d` |

Values are SHA-256 of installed base APKs. Before each in-place update, `scripts/verify-android-signing.ps1` verified the package and matching signer against the pulled installed APK. The previous package was retained locally. Each `adb install -r` was checked against the candidate bytes on device. No uninstall, data reset, pairing change or signing file was needed in the repository. Version labels alone cannot identify these builds.

The first Remote candidate `0ceff344d0d6a12c5e17c729d683e8ed1db98f5c206aa0bb1a0b69211937e607` added the Android timer and lyric following. The second kept the clock visible during local reads and after a miss, and kept observing later songs after incomplete metadata. The first Companion candidate `dd8cf51d3c72743478ff29d9815723e6110033f1d9811c01978dd7da6a3d3a17` addressed a competing recording. The second corrected the timing failure discovered on consecutive transitions. Both Companion updates restored the service and the existing Pixel subscription while the DX340 screen stayed off.

## Physical observations

### Earlier candidate and reproduced failures

* **Verified with the first Remote and original Companion.** Mango 4.1.37 (240) was initially stopped on item 21 of 35. The Pixel restarted it. A first observation stopped at 18,960 ms when the animated Mango screen did not yield a UI hierarchy. The repeat used simultaneous screen crops and local time recognition. During the natural 21 → 22 change, 46 of 70 pairs matched the same second, 18 showed the phone a second behind, five were unreadable and one straddled the boundary with 0:59 on the Pixel and 0:00 on Mango. The reader cleared the first song, loaded the next local file without a tap and selected its 34.100 s cue when paused at 36,655 ms. Neither exact frame alignment nor zero transition latency is claimed.
* **Verified.** Hiding Mango froze the Pixel at 0:40 with **last seen on Mango**. Foregrounding Mango restored readings. A manual **Find in Music** choice for item 22 was saved once on the Pixel. Restarting Remote matched ten visible cues, including the expected 54.780 s cue at 57,008 ms, with no new lyric read. A normal Home and return changed the Companion subscriber count from one to zero to one.
* **Interrupted.** A first sleep guard expected Android’s Asleep state and paused at 63,913 ms on Dozing. Repeats required the display OFF, the system noninteractive and both wake and sleep timestamps unchanged. Dozing and Asleep were both allowed. These were short USB-powered trials.
* **Failed, then fixed.** On the second Remote and original Companion, 22 → 23 cleared the words and requested the new file automatically. Both that read and a deliberate retry returned **No exact match**. The 65,000 ms concert FLAC had matching title, artist, album and sibling LRC. A different WAV ran about 254 seconds and a nested M4A ran 194.219 seconds. An unverified playback format had blocked the search before checking duration. The new code rechecks the provider entry and reads only the duration for such a candidate. It cannot become a playback target or supply lyrics. Unknown lengths and other plausible matches still block automatic selection.
* **Verified on first Companion candidate.** After the update interrupted Bluetooth, the old reader required a deliberate reopen for the new session. Ten visible lines matched item 23 and the selected cue was 28.762 s at 29,985 ms. A fresh natural 22 → 23 transition with the screen off then cleared the old words, read the correct file without a tap, advanced the highlight and selected 37.061 s at 37,765 ms. This verifies one corrected recording.
* **Failed on first Companion candidate.** During the next two automatic changes, the correct documents loaded but Mango published 64,403 ms and 57,353 ms at the starts of items 24 and 25. These were 597 and 647 ms short of the outgoing durations. The old lower cutoff was 650 ms. The first estimate stuck at 58,000 ms and the second began near 57.5 seconds. This left item 24 without a moving highlight. Both regression tests failed before the timing fix.

### Final installed builds

| Check | Observed result |
| --- | --- |
| Two natural changes, 23 → 24 → 25, with Lyrics open and DX340 screen off | **Passed.** No taps between songs. Raw new positions were 64,358 and 57,308 ms. The first corrected snapshots were 120 and 105 ms. Item 24 showed six distinct timed lines. Selected cues included 14.742, 19.630, 24.507, 32.057 and 42.747 seconds in sequence. |
| Clearing, first verse and silence | **Passed within sampling limits.** All 26 samples taken entirely within one queue item showed its title and no lines from the other songs. One additional hierarchy read crossed the 24 → 25 boundary and is excluded. Item 25 had no active words through 29.940 s, then a selected line after the 34.270 s start. The line repeats, so text alone cannot distinguish every occurrence. A checker which ignored blank cues initially reported a failure at 63,501 ms. A fresh read of the local file confirmed a blank cue from 61,895 to 65,040 ms. No highlight there was correct. |
| Timer visible, hidden, visible again | **Passed.** After the screen-off trial the tester intentionally woke Mango. Both screens showed 1:03 of 3:39 paused and 1:05 playing. On Home, the Pixel held 1:06 and labelled the reading old at ages 8.623 and 12.179 s. Visible again, the paired readings were 1:24 / 1:23, then 1:25 / 1:24. Paused at 86,930 ms, both showed 1:26. One initial OCR crop missed the paused phone clock and the check was restarted with the correct crop. |
| Saved file after restart | **Passed.** The Pixel selected queue item 22, paused it, displayed **Saved offline**, and showed five matching cues with no neighboring-song matches. A force-stop and normal launch changed the phone process, reconnected to the existing player and showed the same saved result. No GET_LYRICS was logged on either open. The timer subscription was still present two seconds after force-stop. Immediate removal on process death was not established. |
| Player tab and final pause | **Passed.** On item 21 the two Player clocks matched in 11 of 15 paired samples. Four showed the phone one second behind. Both showed 0:47 of 0:59 after pausing. |

Companion now considers samples from the last 1,350 ms of an outgoing recording, including the final partial second. It still needs a fresh 1× callback, sequential queue items, distinct track identities, the same source session and a previous clock independently at its boundary. A different sample or a pause takes precedence. The rendered Mango timer only uses visible readings while playing. With the screen off, a dash or labelled last reading is expected even while timed lyrics advance. No time correction sends a playback command.

**Final state.** Apple Music 7.1.0 (1635) remained paused at 33,185 ms. Its source selection was restored from the Pixel. Mango was left paused on the original item 21 at 47,454 of 59,999 ms, about 12 seconds before the next change. The player display was switched off. The headset route, both devices’ permission and access snapshots, radio settings, eight DX340 and one Pixel masked bond entries, all six Companion preference hashes including controller approvals, Music grant and mounted storage inventory matched their baselines. The saved song choice remains on the Pixel. No volume commands, Apple Music storage changes, Music file or concert backup writes were made. The earlier SD Card destination evidence still applies historically. Download integrity was not retested.

## Local checks and known failures

The [prior Apple verification](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51803796578) passed at the incoming SHA. [Shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51803796535) and [Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51803796620) failed there. Local Flutter analysis reproduced three findings. Added braces in two places and removed a redundant import. A separate phone test simulated an absent music key as a null field. It now omits the field just as Companion does.

* **Passed on Windows.** Flutter 3.41.4, Dart 3.11.1. Offline locked dependency resolution, analysis, 164 focused tests and 1,548 in the broader filtered set. The focused set overlaps the broader set. The release APK built with `flutter build apk --release --no-pub`. An earlier batch invocation lost the regex anchor and included synthetic volume cases. The final runs used the Dart executable directly and their logs contained no volume test names. No physical volume testing.
* **Passed.** JDK 21 and Gradle 8.14. 65 source, 9 host, 25 protocol and 25 controller tests passed with no failures or skips. Debug assembly passed for Companion and the native reference app. Lint reported no errors. Existing warnings remained in source adapters (1), host (41) and native reference (6). Core BLE and controller lint were clean.
* **Passed on Windows, limited scope.** Swift 6.4.4 syntax parsing of the client sources and ten portable framing and timer XCTests. Swift and Kotlin each consumed [the same 24 timer cases](../../protocol/fixtures/mango-time.json), including the 6:50 versus 9:54 discrepancy. A Draft 2020-12 check of [the request schema](../../protocol/schemas/request.schema.json) accepted 18 valid examples and rejected 35 invalid examples. No Apple SDKs, direct installs or physical Apple claims from these checks.

### Repeat the filtered Windows checks

Run from the repository with the pinned Flutter root in `FLUTTER_ROOT`, JDK 21 and the Android SDK configured. The direct Dart invocation keeps PowerShell’s test-name anchor intact.

```powershell
Push-Location phone
flutter pub get --offline --enforce-lockfile
flutter analyze --no-pub
$dart = Join-Path $env:FLUTTER_ROOT 'bin/cache/dart-sdk/bin/dart.exe'
$runner = @("--packages=$env:FLUTTER_ROOT/packages/flutter_tools/.dart_tool/package_config.json",
            "$env:FLUTTER_ROOT/bin/cache/flutter_tools.snapshot", 'test', '--no-pub',
            '--reporter', 'expanded', '--name', '^(?!.*[Vv]olume).*')
& $dart @runner --concurrency=1 test/lyric_reader_test.dart test/lyrics_test.dart test/playback_progress_test.dart
$files = Get-ChildItem test -File -Filter '*_test.dart' | Where-Object Name -NotMatch 'volume' | ForEach-Object FullName
& $dart @runner --concurrency=3 @files
Pop-Location
Push-Location android
.\gradlew.bat --offline --max-workers=3 :core-protocol:test --tests '*TimedReassemblyTest' --tests '*ProtocolTest' --tests '*HostReplyGateTest' --tests '*PlayerStateCheckTest' :controller-core:testDebugUnitTest :core-ble:lintDebug :controller-core:lintDebug
.\gradlew.bat --offline --max-workers=3 :source-adapters:testDebugUnitTest --tests '*MangoLyricMatchTest' --tests '*MangoPlaybackClockTest' --tests '*MangoTimeTest' --tests '*MusicCatalogTest' --tests '*MusicLyricVersionsTest' --tests '*MusicLyricsTest' --tests '*PlaybackPositionTest' :host-app:testDebugUnitTest --tests '*MangoTimeFeedTest' --tests '*LyricClockTest' :host-app:assembleDebug :host-app:lintDebug :source-adapters:lintDebug
.\gradlew.bat --offline --max-workers=3 :remote-app:assembleDebug :remote-app:lintDebug
Pop-Location
```

### Remaining evidence

1. **GitHub.** Check the three workflows at the exact pushed checkpoint SHA. Record simulator verification separately from physical phones and signed uploads. This checkpoint does not update `main`.
2. **Physical iPhone and Watch pending.** Last verified on Mac were the earlier iPhone 15 Pro build 2 and Series 8 build 6. Follow the [authorized Xcode steps](2026-12-25-windows-resume.md#finish-on-the-apple-build-host) for a direct iPhone update and Watch build 7. Recheck actual devices, identifiers, signers and approvals first. Use **Player → Mango Player** on the remote before testing. Check direct seconds on Player and Lyrics, hiding and restoring Mango, simultaneous open readers across the natural 21 → 22 change or a new known pair, rapid skips, a missing file followed by recovery, saved manual choice after restart and **Send to Apple Watch**. Confirm both the phone response and the Watch’s **iPhone** source. Leave volume alone. No store upload.
3. **Still open.** Strict offline repetition on the latest builds, the original street audio accessory, continuous unplugged sleep, range, walking, bag, battery and calls remain independent gates. Retain the [earlier Apple Music artwork and offline evidence](2026-12-25-pixel-offline-apple.md). This run covers selected recordings. It establishes no library-wide artwork or lyric completeness.
