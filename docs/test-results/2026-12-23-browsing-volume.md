# 23 December 2026 · Player volume while browsing

Windows, Hong Kong time. [Measurements and build hashes](2026-12-23-browsing-volume.json) · [Connection guide](../connection-guide.md#control-the-player-volume) · [Test procedure](../phone-reliability-runbook.md#player-volume-without-leaving-library) · [Previous physical installation](2026-12-22-player-volume.md).

**Verified in Flutter and Android emulators.** Tap the speaker beside Play on Library or Queue to adjust a supported player. Close the panel to return to the same songs. The app uses the same player scale, one-step buttons and release-to-send slider as Player and Lyrics. A tap on the track leaves the level unchanged. Increasing more than five steps needs confirmation. Phone hardware keys retain their normal behavior. No new Bluetooth command, permission or setup step.

## Shared interface

* An adjustment belongs to one visible control and one player, source, level, range and output. Closing the panel or switching tabs retires the touch. A wheel update refreshes the number and cancels an old confirmation. An output change, a lost permission, Home or a disconnect closes the panel. Returning never submits an old choice.
* Opening the panel sends nothing. A stale reading offers a read-only refresh. Until the player returns a fresh state, the phone keeps the last confirmed number and disables changes. The speaker needs a supported device scale and enough room. With optional limits, use the step controls in Player. Keep output warnings visible.
* **Failed in the first layout.** Eight of 64 cases had no visible shortcut. Stacking the speaker above Play in the existing toolbar on narrow large-text screens fixed those cases without moving the song rows.
* **Verified after the change.** All 64 combinations of platform style, size and page opened silently with reachable controls. The check covered a local Music folder, Apple songs, expired Apple downloads and Queue across eight sizes and text scales up to 320%. The 128 closed and open frames had no reported target-size or label failures. Flutter flagged 36 contrast estimates on bottom navigation across 28 frames. Sampling the text portion of each highlighted area gave ratios from 6.36 to 9.61 against its background. This check uses Windows fonts and is not a physical accessibility review.
* **Verified on Windows.** Formatting and analysis passed. All 1,481 Flutter tests passed, including 30 [browsing volume tests](../../phone/test/browsing_volume_test.dart). An extra 528 layout cases and 348 Python tests passed. The release APK built with zero lint errors and five warnings about resources, the launcher icon and a Kotlin convenience method. [GitHub runs](../continuous-verification.md) and simulator checks are separate.

## Silent Android Bluetooth trial

The two headless Android 15 API 35 emulators used simulated Bluetooth. Wi-Fi was off. Airplane mode was on but the mobile data setting remained on. The signed Remote 0.2.0 (2) update matched the installed certificate on the virtual phone. Hashes in the native reports matched the APK. The player was a separate temporary test application with a fictional folder and an in-memory level. It kept the actual audio service out of this test. The 24 approval-required replies before local authorization belong to this virtual controller setup. They are excluded from the adjustment results.

| Action in the open Music folder | Observed response | Phone report |
| --- | --- | --- |
| Tap − and + | 30 → 29 → 30 | 570 and 576 ms |
| Tap the track, then drag down | Tap left 30. Release set 25 once. | 587 ms |
| Cancel 25 → 36, then confirm a new drag | Cancel kept 25. Confirmation applied 36 once. | 572 ms |
| Interrupt Bluetooth during 36 → 50 | The panel closed. Rows became inactive. Reconnection restored the list at 36. | Automatic HELLO and AUTHORIZE only |
| Send Remote Home and simulate a wheel turn to 30 | The closed panel stayed closed. Reopening it showed 30. | One GET_STATE in 114 ms |
| Switch simulated wired ports without notifying the phone, then tap − | OUTPUT_CHANGED. No change. The warning remained in Library. | 90 ms |
| Reopen on the new output and tap − and + | 30 → 29 → 30 | 582 and 569 ms |

The native report, synthetic output log and phone UI agreed on six applied adjustments and one refusal. The level ended at 30 and the emulator's system media setting read 5. The same eleven rows, 07 through 17, occupied identical bounds in seven samples through panel use, interruption, reconnection, resume and recovery. No new browse on return. The virtual display was asleep at samples. No track selection or audio was involved.

## Ordinary Android pair after cleanup

**Verified on emulators.** Removed only the temporary test player. Opened the ordinary Companion 0.1.0 and sent it Home. The phone connected with its existing approval. No music app was enabled on this virtual player. Its display remained asleep and the processes stayed alive through three six-second player Bluetooth interruptions.

| Trial | Return observed from enable request | Advertising to authorization | Deliberate state read |
| --- | --- | --- | --- |
| 1 | 1.281 s | 194 ms | 87 ms |
| 2 | 1.219 s | 183 ms | 80 ms |
| 3 | 1.250 s | 184 ms | 81 ms |

Each return submitted HELLO and AUTHORIZE only. Tapping Refresh player afterward added one successful GET_STATE. No output write or playback command. Both emulators were shut down. These figures do not predict street performance.

## Physical status and open tests

**Read-only observation at 06:22 HKT.** ADB listed the DX340 alone. Android 13, Companion 0.1.0, installed APK beginning `0487c979`, service running, Bluetooth and Wi-Fi on. The wired headset route read 30. Mango 4.1.37 remained paused at 79,253 ms and Apple Music 7.1.0 at 15,601 ms. The card was mounted. No player or phone install, media request, volume command, approval or storage change. Mount status does not verify every Apple Music download.

**Not tested on physical hardware.** The last personally signed iPhone build predates the regular slider. Recheck the signed phone, direct level display, original Bluetooth accessory, output changes, offline song selection, unplugged sleep, street and strict cellular-off tests separately. Verify a physical change only during a dedicated volume trial. No hearing or audio quality claim.
