# 26 December 2026 · Mango time on two Bluetooth connections

[Redacted measurements](2026-12-26-two-reader-timing.json) · [Previous long run and interrupted reader](2026-12-26-interrupted-reader.md) · [Physical Apple checklist](#physical-apple-checks)

**Verified on the Pixel and DX340.** Mango and the Pixel both showed **06:50** on the 09:54 recording. The open reader followed two natural changes without a tap, including one with the player asleep. The second client was an approved Windows Bluetooth diagnostic. The Swift replay used its messages. A signed iPhone and Watch repeat is still needed.

## What went wrong

* The [previous run](2026-12-26-interrupted-reader.md#long-mango-run-with-two-bluetooth-clients) delivered no clock updates to Windows during 19.015 seconds of file fragments. The other reader's waiting timer could take every eligible gap. Three tests reproduced that scheduling issue. After a confirmed fragment the queue can now finish a waiting timer first, then check whether a fresh observation is still allowed for this file. A control action still takes priority. No old reading waits for the file.
* The first update exposed a different failure on a natural change. A zero for the next recording reached the diagnostic before the matching song state. The host groups state changes over 150 ms. A timer could run in that interval. Four additional tests caught the missing checks. The second update checks the active Mango recording for each authorized connection before and after observing the timer. It cannot send the new second ahead of that connection's new song state. See the [protocol](../../protocol/specification.md#visible-mango-timer-optional-v1).

## Android installations and failed attempts

The DX340 runs Android 13, Companion 0.1.0 (1), Mango 4.1.37 (240) and Apple Music 7.1.0 (1635). Pixel 9a runs Android 17 and Flutter Remote Release 0.2.0 (11), unchanged at `49f88d6ffc845cc389f7bd68dbbd65f711ab36170a86fcef3b4342d5328dad83`.

Verified the original, installed and candidate signing identities before each `adb install -r`. Kept backups private. Pulled the installed APKs and checked the hashes. Only the Companion APK changed in the installation inventories. The display stayed off. The Pixel reconnected on its existing approval.

| Companion change | Installed SHA-256 | First ready check |
| --- | --- | ---: |
| Timer opportunities | `61ccc0225614040caa8cbd4001e1abb9fe185fa8da56987e02eb4f50cc03cf3c` | 3.281 s |
| Per-connection recording check, current | `4fca35f74c85dc84cd3bced863fdb445ef16f83382acefb8c249181a19a9c0b3` | 2.813 s |

| Attempt | Observed outcome |
| --- | --- |
| 25A, first update | **Failed.** Windows stopped receiving after seven timers. Companion recorded a disconnection and later a bootstrap timeout. The Pixel remained within one second in six pairs. Paused item 7 at 66,567 ms. |
| 25B, first update | **Failed.** At 232.390 s the raw session changed to item 8 but reported 263,372 ms. At 232.515 s the diagnostic rejected the zero for the new recording. Swift accepted 196 timers and rejected one. Item 8 paused at 3,534 ms. The Pixel showed the new title, then four correct lines with a 0:03 paused reading. Restored item 21 before updating. |
| 26A, second update | **Failed.** The Windows observer disconnected after seven timers. DX340 Bluetooth logged reason `0x0013`. The Pixel and Mango showed 00:07 and then 00:08 on pause. The underlying cause of these Windows disconnects is unresolved. |
| 26B, second update | **Completed.** Resumed item 7 from 8,937 ms. Both connections lasted through 7 → 8 → 9. The Windows diagnostic closed after the final state read. One Pixel subscription remained. |

## Physical Pixel and DX340, attempt 26B

* **Time.** Of 80 paired captures, 54 matched exactly, 25 showed the Pixel one second behind and one had no readable Pixel time during loading. Reviewed five flagged pairs using only timer crops. At 01:30 the digit recognizer misread the Mango time as 01:00. Both screens showed 01:30. All ten pairs around 06:50 and ten after wake were within one second. The first pair after wake showed 08:17 on both. The maximum difference between paired capture midpoints in these two groups was 148.5 ms. Slower UI inspections were excluded from the timer count.
* **Lyrics.** All 42 inspections matched title and artist. Two showed **Reading** and a dash before any words. The remaining 40 had matching lines with no distinct line from either other file. None asked to reopen. At the two changes Android was still reporting 263,242 and 593,311 ms respectively. First matching inspections came 11.958 and 12.402 seconds after the observed changes. These are sampling times, not exact load latencies.
* **Sleep.** The phone kept **Last 6:52** and **Timed** through seven state checks with moving highlights. After a separate sleep at 09:04 the DX340 stayed off through item 9. All six item 9 inspections showed a dash for the missing direct time. The new file showed an instrumental rest and then highlighted words. The prior 09:04 never appeared on item 9 in those checks.

Control and file reads used Bluetooth and local storage. USB supplied power and ADB access for UI actions, observations, comparison to public Music files and restoration. Wi-Fi was available and Pixel cellular enabled. No radio isolation, headphone audibility or audio quality claim.

## Windows Bluetooth observer and Swift replay

**Windows over BLE.** The existing authenticated encrypted link used MTU 517 with the Watch state and lyric options. It made read requests only. All three files matched the originals byte for byte. Item 8 state arrived at 289.516 s and the first matching timer at 289.875 s. The 18,066-byte file used 7,388 compressed bytes and 21 fragments. Total request time was 27.110 seconds. Four readings at 8, 11, 16 and 21 seconds arrived between the first and last fragments over 24.234 seconds. There was still an **8.750-second gap** before the next 30-second reading. The 30-second request deadline is unchanged. This test demonstrates progress during transfer and leaves little margin on a slow link.

**Portable Swift.** On Windows the replay accepted 673 timer messages with zero rejected, cleared the previous document twice, decoded 49, 188 and 42 timed rows and ended at 00:50 paused. At the paired 06:50 capture midpoint its most recent reading was 06:49. The 06:50 message followed about 71 ms later. During seven sleeping item 8 checks, Swift marked **Last 06:52** and matched the highlighted line at all seven UI inspection midpoints. The measurements include five samples through each 2.39–3.25 s inspection. The [earlier two mismatches](2026-12-26-interrupted-reader.md#long-mango-run-with-two-bluetooth-clients) remain part of the record.

**Timing limit.** On item 9 two later rest checks agreed. At one 2.484 s inspection the Pixel selected the 35,762 ms line. Swift was still on the 31,731 ms line at an estimated 35,599 ms, 163 ms before the boundary. Later the line repeated and only one of three possible timestamps matched. These observations cannot establish simultaneous cue alignment. The diagnostic replay's file arrival event carries the last raw timer. Use age-checked samples to assess staleness.

## Restoration and coverage

Restored Mango paused on item 21 at 47,485 ms, 128 ms later than before the second update. Apple Music stayed paused at 33,185 ms and was selected again. Verified the player display was off and compared package identities, permissions, preferences, approvals, pairings, storage mounts, route and radio settings. No volume tests, Apple Music screen reads, network lyric lookups, FLAC writes, private downloads or storage changes. The last verified Apple Music destination is SD Card.

The [build 11 interrupted transfer and saved choice after restart](2026-12-26-interrupted-reader.md#android-hardware) were tested earlier on the Pixel. The previously checked Apple Music recording still lacks a matching local lyric file. [Local coverage](2026-12-26-music-results.md#what-the-local-library-can-provide) and artwork availability are separate issues.

## Automated checks

* With JBR 21 and Gradle offline, 159 protocol, 242 host, 363 source adapter, 26 controller and seven library tests passed, 797 total in the selected scope. The Companion debug build passed. Lint reported no errors, 41 host warnings, one source adapter warning and none in the controller and BLE modules.
* Swift 6.4.4 on Windows parsed 28 files and passed 41 portable tests with `scripts/test-swift-protocol.ps1 -LyricsOnly` and local zlib. The new synthetic test interleaves four clocks with 188 timed markers, checks both 512- and 182-byte capacities and rejects stale reuse on a second recording.
* The [parent checkpoint](https://github.com/JimmyLeung-GNS/DX340Remote/commit/d9937d0e29c427a768456019e41822fbf980c0e9) passed [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51957467658), [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51957467672) and [Apple preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51957467650). Verified archive digests. Both hosted phone runs showed the same simulator process resuming on a different song. The saved choice and matching-song Watch simulator offer shared the same digest. No signed device job ran. Verify each newer SHA separately.

## Physical Apple checks

**Blocked on Windows.** Last confirmed physical builds were 2 on Recover.Me (iPhone 15 Pro, iOS 27.4) and 6 on Series 8 (watchOS 26.6.1). No change to Apple binaries in this update.

1. On the authorized Mac [verify installed versions](../mac-iphone-quickstart.md#check-the-installed-builds-first). Retain the signing team, bundle IDs, approvals and data. Update the normal iPhone Release from `lib/main.dart` and LyricsLive to **0.2.0 (11)** and the [Watch and launcher](../apple-watch.md) to **0.2.0 (10)** in place. Verify the read-back and build provenance. Keep credentials local. No store upload.
2. Repeat 7 → 8 → 9 with both readers open. Compare 06:50, time expiry during the long transfer, moving highlights through sleep and wake, and the first label and words after each change. Check the actual Watch and iPhone separately. Repeat the [interruption and missing-file checks](2026-12-26-interrupted-reader.md#physical-apple-checks).
3. Pick a matching local version in **Find in Music**, restart and confirm it reopens offline. Explicitly **Send to Apple Watch** with both awake on the same recording. Check acknowledgement, Watch **iPhone** label, words and timing. Reject a changed song or a dimmed Watch. The simulator and Windows observer cannot confirm WatchConnectivity delivery.

Keep the original street accessory, walking, range, bag, battery, calls, strict cellular-off and continuous unplugged sleep open as separate tests.
