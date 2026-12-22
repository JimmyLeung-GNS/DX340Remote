# 23 December 2026 · Returning to the same Music folder

Windows, Hong Kong time. [Results by build](2026-12-23-music-return.json) · [Earlier reconnect and volume trials](2026-12-23-saved-player-return.md) · [Physical test procedure](../phone-reliability-runbook.md).

**Verified in the shared UI and on Android emulators.** An open local Music list now holds its position while Bluetooth returns. In all three foreground interruptions on the latest tested build, the same rows stayed in place before, during and after each outage. Each tap on an unavailable row was ignored. A later deliberate first-row tap in each of two different folders resolved to the correct folder even though the filenames were identical. The virtual player stayed asleep. In three other runs with both screens off, the same folder returned on the phone. For the longest outage, the connection recovered on opening Remote.

**Still open on physical hardware.** The test player used a silent catalog. It cannot establish that Mango played, that any song was audible, that a real audio accessory recovered or that an iPhone retained a Bluetooth session.

## What changed

A saved native page alone was insufficient to rebuild a folder. In a 62-file example, after two reads Remote could lose the first 25 rows, the Back path and Search. Even after restoring the right list on authorization, there was a second problem. During the interruption the display could jump to the final page. A tap that started on the old list also needed to be retired.

* Keep the completed, direct Music listing in memory only during an automatic return on the Library tab. Keep the scroll position separate from the identity of a tap. Show the list as unavailable with a compact Cancel action.
* Compare the saved player identity after authorization, the active source and its revision, folder, collection, page, total and ordered live items before restoring the earlier rows. The same player must still allow direct Music access. This compares the completed page held by the native bridge. It does not rescan storage or establish that a file still exists. The player still validates its identifier when chosen.
* Retain this inactive list through an expired retry only while the app is in the background. Stop showing a retry on failure. The native service can make a fresh automatic attempt when Remote opens. This adds no retry, timer or storage on the phone. An explicit connection starts fresh.
* Clear old actions and searches. No deferred play, folder navigation or volume command. Cancel, Disconnect, an intervening source or player change, a different folder, a pending request or a changed grant prevents reusing that history. Assisted lists and Apple Music have separate handling.
* If only a later page survives a restart, **Show entire folder** reads from the beginning of that folder. **Open Music folders** offers a way back from an empty list. Retapping Library can reopen the root after an interrupted initial read. Neither action starts playback.

## Evidence by Android build

All virtual Bluetooth runs used two separate Android 15 API 35 x86_64 emulators with virtual Bluetooth, Wi-Fi off and no audio. Remote was 0.2.0 (2). The ordinary Companion was 0.1.0. The [JSON record](2026-12-23-music-return.json) identifies each APK by SHA-256 because the version labels can repeat.

| Run | Remote | Player | Outcome |
| --- | --- | --- | --- |
| 106 | `40be35f7…` | Ordinary `0a9d9070…` | Strict uninterrupted deep-idle assertion failed at scheduled maintenance. Retained separately. |
| 108 | `40be35f7…` | Ordinary | Passed a new 30-minute trial allowing Android maintenance with the displays asleep. |
| 111 | `904d65af…` | Ordinary | Three radio returns. Advertising to controller approval took 206, 212 and 197 ms. Each deliberate state read returned in 83–89 ms. |
| 112 | `904d65af…` | Separate catalog `a1bebb0f…` | **Failed during retry.** The visible list moved from row 20 to 51, then returned to 20 on authorization. |
| 113 | `f0441780…` | Separate catalog | Passed three foreground radio interruptions with disabled row taps, a partial folder reopening, a search and two first-row selections. |
| 114 | `f0441780…` | Separate catalog | Thirty minutes of simulated deep idle with a folder open. |
| 115 | `f0441780…` | Separate catalog | Seven and 25 seconds offline passed. At 104 seconds the link returned on open but the list **failed**. Row 22 became row 51 and Back and Search were missing. |
| 117 | `a7276d0b…` | Separate catalog | All three background and three foreground interruptions passed. The folder returned on open even after a background attempt expired. Both first-row selections resolved to the intended folder. |
| 118 | `a7276d0b…` | Separate catalog | Thirty minutes of simulated deep idle with a folder open. |
| 119 | `a7276d0b…` | Ordinary | After removing the test catalog, the sleeping player returned in all three radio trials. Advertising to approval took 261, 372 and 364 ms. Each deliberate state read returned in 85–87 ms. |

**Test setup and earlier failures.** The initial default signing candidate did not match. It was rejected before installation. A redirected APK read was inconclusive and a later pull needed a retry. On-device hashes and successful independent pulls agreed. The build script used the project signing configuration and `scripts/verify-android-signing.ps1` verified the matching signer before each upgrade of the virtual phone. No personal app was replaced. The first run 111 comparison rejected a new no-source playback baseline on authorization. Reviewing the retained report showed only the expected baseline with state `none`, no playback action. The second and third trials checked that baseline explicitly.

### Local Music over virtual Bluetooth

A separate, disposable Android package used the Companion transport and Music catalog with synthetic directory entries. It ran instead of the ordinary service on the player emulator. The two test folders each contained 62 files in pages of 25, including the same first filename. The sample adapter recorded the selected path and returned sample metadata. There were no real files or music apps. The phone used the ordinary Remote APK.

After the virtual phone app restarted, Library showed the stored last page starting at row 51. Opening Library sent no extra browse. **Show entire folder** requested page zero of that folder and showed row 1. Search later found one match among 62 rows. Back reached the parent, where a different folder could be opened.

| Run | Player radio off | Rows on screen throughout | Unavailable tap | Enable to observed authorization write |
| --- | --- | --- | --- | --- |
| 113 | 9.078 s | 22–32 | 23 | 1.250 s |
| 113 | 14.000 s | 53–62 | 54 | 3.422 s |
| 113 | 25.000 s | 14–24 | 15 | 1.532 s |
| 117 | 9.000 s | 22–32 | 23 | 1.219 s |
| 117 | 14.000 s | 52–62 | 53 | 3.359 s |
| 117 | 25.000 s | 20–30 | 21 | 1.203 s |

These timings include polling and stop at a phone write, before the response. The test separately checked the applied results, enabled controls, Back, Search and every visible row's bounds. The 1,080 × 1,385 pixel list area matched before and after each return. While disconnected, the rows changed to their unavailable appearance. No tap triggered a selection or browse. Each return sent only HELLO and AUTHORIZE.

A fresh first-row tap in **Harbor sessions** and another in **Evening recordings** each resolved `01 - Sea study.flac` to the intended folder. Each submitted one PLAY_ITEM and one GET_STATE. In 113, through the second selection the connection report contained all 21 applied results, including four handshakes, nine directory reads, two selections and two state reads. In 117 the order was reversed. Even when the displayed filename already matched, the test required the selection event from the correct directory. Through reopening the first folder, all 31 requests were applied, with seven HELLO, seven AUTHORIZE, eleven BROWSE, two PLAY_ITEM and four GET_STATE. Neither report had errors or evictions. These are synthetic routing results only.

### Return after the phone app goes into the background

Both screens slept and Remote was behind Home in **Evening recordings**. The test switched the virtual player's Bluetooth off and back on. This was a separate experiment from a headphone route change. It checked the phone's writes, requests, connection phases and the visible folder before and after. The music and volume controls were untouched.

**115 exposed a further failure.** Following a 104-second outage, the phone returned to a connected state when reopened. The displayed rows changed from 22–32 to 51–59. Back and Search disappeared. The original test checked the connection alone and missed the lost rows. The phone had discarded the list when the last background attempt failed. One model test failed and two widget checks timed out before the correction. All eleven targeted tests passed after the change.

| Player radio off in 117 | Writes observed after enabling and before reopening | On opening Remote | Returned rows |
| --- | --- | --- | --- |
| 7.000 s | HELLO and AUTHORIZE, latter observed at 1.328 s | GET_STATE applied in 102 ms | 22–32 |
| 25.000 s | HELLO and AUTHORIZE, latter observed at 1.328 s | GET_STATE applied in 95 ms | 22–32 |
| 104.015 s | None in 15.656 s | HELLO and AUTHORIZE only | 22–32 |

All three returns restored the same bounds, Back and Search, with no new selection or directory request. For the longest outage, the [report summary](../connection-reports.md) separates the failed attempt, the 33,528 ms gap and the next 483 ms from connecting to connected. Run 115 had a 33,477 ms gap followed by 510 ms to connected. These are phone phase intervals. Only the independent test sequence establishes that the phone reopened without a manual Connect.

An offline [screen comparison](../phone-reliability-runbook.md#compare-android-rows-privately) rejected both the moving list in 112 and the partial return in 115. It accepted the three foreground and three background cases on 117. Only foreground trials included disabled retry frames and test taps. The before and after captures alone cannot establish what the user might have seen between them.

### Simulated idle

Following [Android's Doze test procedure](https://developer.android.com/training/monitoring-device-state/doze-standby#testing_doze), the lab simulated loss of charging and forced deep idle on the two verified emulator targets. Remote was behind Home. Both displays were off. The activity log, screen wake and sleep timestamps, services, process IDs, radio state and GATT registration were checked. Each trial cleared forced idle and reset simulated battery state. No battery exemption was added.

**106 failed the original criterion.** Sample 31 at 901.297 seconds found both devices outside the exact `IDLE` state. The event logs recorded an alarm transition at the configured 15-minute interval. Both screens remained asleep. The run ended there. Subsequent runs allowed only `IDLE` and `IDLE_MAINTENANCE` during the hold, requiring a return to `IDLE` before waking the phone.

**108 passed on the preceding apps.** There were 61 samples spanning 1,802.000 seconds, including scheduled maintenance at 901.516 seconds. No application write was observed during the hold. Opening Remote sent a single GET_STATE. Its write was observed 407 ms after launch and the result was applied 105 ms after the request. The ordinary virtual player was still in deep idle. No source was installed.

**114 passed with a Music folder open.** On Remote `f0441780…` with the synthetic catalog, 61 samples spanned 1,801.703 seconds. The largest gap was 32.047 seconds. Both emulators entered maintenance at 901.453 seconds and were in deep idle again at the next observation. The logs recorded no application writes during the hold. Reopening Remote restored **Evening recordings** with rows 22–32 at the same bounds, Back and Search. The only new request was GET_STATE, observed 547 ms after launch, acknowledged in 56 ms and applied in 100 ms from the request. No new connection, playback or directory event occurred. The virtual player remained in deep idle until cleanup.

**118 passed on the latest virtual phone.** With Remote `a7276d0b…` behind Home and the separate catalog active, 61 samples spanned 1802.203 seconds. The longest interval was 32.281 seconds. Both emulators were in maintenance at 901.75 seconds and returned to idle by the next sample. Opening the phone restored **Evening recordings** with rows 25–34 at the same positions and both Back and Search available. No application write was observed during the hold. One GET_STATE write was observed 500 ms after opening Remote. It was acknowledged in 66 ms and applied in 125 ms from the request. The virtual player was still asleep in deep idle. The phone report recorded no new connection or playback event. The separate catalog recorded no selection or directory read. Both idle and battery overrides were cleared.

No virtual trial proves 30 uninterrupted minutes of sleep on an unplugged DX340, power consumption or background behavior on iOS.

## Local checks

| Check | Result |
| --- | --- |
| Flutter analysis and tests in `phone/` | No issues. 1,422 tests passed, including 82 Music return cases and three new presentation checks. |
| Additional model checks | Six synthetic folders with 26, 51, 62, 999, 9,999 and 10,000 items. Across 104 simulated interruptions, 676 stale row and folder actions were ignored. A fresh first-row action sent the expected file ID for each size. The committed 400-page test also checks the final file. No device, storage or radio timing claim. |
| Additional Windows layout checks | 504 screen combinations passed. 80 Music images across 16 layouts. All 16 before and returned pairs matched pixel for pixel. These were local exercises, separate from the committed tests. |
| Shared UI regressions | Earlier tests reproduced the lost page, stale controls and movement during retry. The first navigation guard also broke ordinary stale-layout cases. Tracking the connection at pointer down fixed the affected tests. |
| Swift capture checks on Windows | Parsed the Swift source. The portable portion passed 61 capture predicates and four status-bar cases. Replaying 29 previous volume text samples accepted all 29 and rejected 203 incomplete variants. Vision recognition on new screenshots requires macOS. |
| Python suites | 111 tests under `scripts` and 237 under `scripts/tests` passed. A separate comparison with `2c5300b` preserved earlier link-change results for 9,331 generated phase sequences. Earlier recovery fields matched across 151 local reports, excluding the updated scope description. |
| Android release | `scripts/build-phone.ps1 -WithoutTests` built the APK. Lint reported zero errors and five warnings, including older SDK checks, resources, the launcher icon and Kotlin extensions. Gradle deprecation warnings remain. |

**Layout review.** Flutter flagged 50 contrast estimates in navigation regions across 40 of the 80 Music images. Sampling the rendered text bands of the 35 Library, ten Player and five Setup labels gave 6.36–8.52 to 1. This narrower check does not establish whole-screen accessibility. The additional layouts included large text and landscape. Real VoiceOver, TalkBack and display checks are still needed.

The presentation bridge supplies three synthetic Music screens to the debug simulator target. It cannot access the library or issue real commands. Check the [three workflows](../continuous-verification.md) against the exact revision. The preceding [2c5300b](https://github.com/JimmyLeung-GNS/DX340Remote/commit/2c5300bc2ec3ca9c43ef3dcb2f06f63b3ac97df1) passed all three on their first attempts. Earlier failures and interrupted runs belong to their original revisions.

## Physical observations and next tests

**Read-only.** At 03:08 HKT the Android 13 DX340 still had Companion `0487c979…`. Wired output was 30. Mango 4.1.37 was paused at 79,253 ms and Apple Music 7.1.0 at 15,601 ms. The card was mounted. The previously checked Apple Music destination was SD Card. Mounting alone does not confirm download integrity. The service, link, stored controller and control preferences matched the earlier snapshot. At 05:03 HKT a further read confirmed the same APK, paused positions and wired level, a mounted card, the running foreground service and an awake screen. Bluetooth and Wi-Fi were on. Only the DX340 was visible as a physical Android device. No volume, approval, storage or installation changes on personal devices.

**Not tested in this round.** Use the [runbook](../phone-reliability-runbook.md) with an approved physical phone, original street accessory and sleeping DX340. Start with the current route and state before touching playback. Recheck direct Music return with repeated filenames, actual Mango playback and a downloaded Apple Music song outside the prior queue. Keep the unplugged 30-minute test, strict T01 with mobile data off, walking, range, bag, battery and calls separate. Personal iPhone signing, BLE, VoiceOver, Lock Screen updates, Watch and other Android DAPs remain open.
