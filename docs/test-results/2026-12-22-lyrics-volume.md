# Phone volume, lyrics and iPhone layout

22 December 2026, Hong Kong time. Companion 128 and Remote 79 were built from `6adb3b23ecc4f7a086b70a8e1e42d5dc61c049d4`. Remote 80 was built from `327202c5e7d95532913c24a1cd1e3f46de81e461`. These numbers identify development installs in these notes. The package versions remain 0.1.0 and 0.2.0.

## Physical observations

The DX340 ran Android 13 and the Pixel 9a ran Android 17. On both devices Bluetooth and Wi-Fi were on and the screens were awake. Both music apps were paused through a wired headset at level 36. The observed level supersedes earlier desk numbers for this session only. No playback or volume command was used for these checks.

| Device | Before | Installed with matching signer and checked after update |
| --- | --- | --- |
| DX340 Companion | 127 · `73ae2ec186fce2ae5158ac6ee11cfa77a7528d068f889060cf60fccb1f2cfb8a` | 128 · `77e08be402a4619955d0b7f0fff5a40b6b07e63085095c501716d3ce4472eb98` |
| Pixel Remote | 78 · `9ef1c870276de09240eacbe90ed073d60e05da4940c889d2fdc75e128f3f7d41` | 79 · `42c48c5bfeb734031cb98c9fc321edfff8422478f628b94dd1683ccb1a0a3718` |
| Pixel Remote | 79 as above | 80 · `46245892f43f0f3496b5a387846369b5ade8b050248e0d97c7f9e8b41fb2c9c7` |

* **Verified preflight and preservation.** Used `scripts/verify-android-signing.ps1` for each installed and candidate pair, compared SHA-256 before `adb install -r` and read back each installed base APK. The new Companion provides the range check and clock. The Remote includes the phone reader, file picker, online search and offline storage. No uninstall, data reset or change to pairing. Compared controller and four other Companion preference files, notification and accessibility access, network settings, mounted storage list and the two media sessions. All matched the preflight after the checks. Mango stayed at 101,131 ms and Apple Music at 15,601 ms. The DX340 wake and sleep timestamps stayed unchanged during the initial upgrades. The separate display-off checks are below. No SD Card setting was touched. A mount check says nothing about the integrity of the downloads.
* **Automatic return unverified on 128/78.** Replacing Companion restarted the service. The preflight had a GATT connection and a previous controller-connected event. These alone do not identify the controlling phone. No new authorization appeared during the first 33.52 seconds. The older Remote displayed an expired switch-control offer. One tap on Connect restored the Pixel without changing approvals. A second transport’s bootstrap timeout followed the successful authorization. No takeover request was made. Keep this separate from successful returns.
* **Verified on 128/79.** The updated Pixel showed a fresh encrypted subscription and controller grant by the 2.25-second check after installation, with no manual reconnect. It showed the paused Mango track, cover, Lyrics and volume 36. Read only opened the wheel setup instructions. The hardware range check and actual output steps remain untested.
* **Verified on the Pixel with synthetic words.** Opened Android Files and cancelled. Entered three timed cues, with two languages at 100 seconds. Both matching lines appeared at the paused position. Saved the sample, closed and reopened Lyrics, then stopped and launched Remote again. The grant was visible by 1.09 seconds from the explicit activity launch. Both timed lines reopened with the Offline badge. Removed that sample and verified the empty reader. This exercised saved data with Wi-Fi enabled. The release app does not allow private-file inspection. The evidence is the UI before and after relaunch. The earlier generic launcher command failed before the timed launch.
* **Verified with a public query.** Replaced both search fields with the [LRCLIB example](https://lrclib.net/docs.txt) and checked their exact values before searching. The Pixel showed synced choices and warnings for a different duration. No personal track was submitted. No result was saved. A separate Windows Dart probe returned 20 timed results. Both are single examples. Catalog availability varies.

### Reader and connection checks

* **Verified 128/79.** From the sleeping DX340, a Pixel request opened the Apple Music panel and returned a plain-text excerpt. The player woke during the request. Leaving Remote removed the excerpt. The previous message said the track or connection had changed even when the recording was the same. This led to the change in 80.
* **Connection events on 128/79.** A second connection and encrypted subscription were followed by a disconnect event. The last diagnostic event said advertising. One GATT connection remained. The ongoing Companion notice showed Phone connected. The Pixel showed enabled Player controls and submitted one GET_STATE without recovery. Treat the event log as a history of transports. Use the active grant, controls and observed traffic to assess the current link.
* **Verified launch on 128/80.** After the second in-place phone upgrade an unrelated Android activity had focus. No Remote service or controller grant appeared in the first 31.83 seconds. Opening Remote by its launcher activity produced exactly HELLO and AUTHORIZE, an encrypted subscription and a grant in 1,485 ms. No recovery or pairing tap. The installed base APK matched the candidate hash. Setup showed 342 cover previews and **Set up phone volume**. The guide opened from Setup and returned to Player. No wheel range was configured.
* **Verified 128/80 on Pixel.** Opened Lyrics on paused Mango, returned from Home, tapped **Open lyrics again** and entered five timed sample groups. At 1:41 of 3:12 the correct 100-second line was highlighted with the second language underneath. The visible progress bar and the Find online, Add lyrics and Save actions appeared. The sample was closed without saving. In a separate test with Apple Music selected, the reader returned plain text. It cleared on Home and reopened the same song only on request. The panel offered no Save or Live Lyrics action. No panel text is included here. Switched back to Mango. Both positions, output, controller and source preferences, notification and accessibility access, network settings and storage mount matched the baseline.

### Saved phone returns

[Individual timings and APK hashes](2026-12-22-lyrics-volume.json)

Ran `scripts/verify-saved-player-return.py --phone <Pixel> --player <DX340> --rounds 10` with both devices USB powered, Bluetooth and Wi-Fi on, Mango selected, and the DX340 display off. Cold timing ends at observed player authorization. Warm timing ends at the phone's GET_STATE submission after Home. Controls, source state and foreground services are checked separately. The timings do not measure complete UI latency. The three display samples per trial are separate from an uninterrupted 30-minute sleep test.

| Pair | Mode | Verified | First attempt | Median | Maximum |
| --- | --- | --- | --- | --- | --- |
| 128/79 | Cold | 10/10 | 9/10 | 1,313 ms | 2,437 ms |
| 128/79 | Warm | 10/10 | 10/10 | 391 ms | 422 ms |
| 128/80 | Cold | 10/10 | 10/10 | 1,531 ms | 1,797 ms |
| 128/80 | Warm | 10/10 | 10/10 | 391 ms | 422 ms |

On 128/79 cold round seven needed one automatic recovery. All 60 display samples showed OFF and the wake and sleep timestamps matched across the series. The Apple Music panel check came afterward. On 128/80 all 20 exchanges succeeded on the first attempt. All 60 display samples showed OFF. The DX340 wake and sleep timestamps again matched before and after the series. Both foreground services, one GATT connection, the current grant, output, positions, preferences, storage mount and access were rechecked.

## Local builds and tests

* **Passed** `scripts/build-android.ps1` on Windows with the debug applications, instrumentation APK build, debug lint and 645 protocol, controller, cache, adapter and host unit tests. Lint retained warnings. Wheel endpoints, rejected stale presses and bounds, source isolation, silent pause, subscription identity, start position, teardown and expiry used simulated inputs. The instrumentation APK was not run.
* **Passed** `scripts/build-phone.ps1` with Flutter 3.41.4, clean analysis, 1,210 Flutter tests for 79 and 1,220 for 80, Android release builds and lint with five warnings. Earlier large-type testing exposed a shifting Mango row. A stable indicator slot fixed it. The suite covers search cancellation, corrupted or mismatched data, offline reading, picker interruption, high contrast, large type and both platform styles. Local previews used synthetic iPhone geometry.
* **Passed** `scripts/test-swift-protocol.ps1` with Swift 6.4.4 on Windows. All 51 protocol tests passed, including timed cues, rests, seeks, pause and matching the new start sample. Parsing Apple-only files here checks syntax. Hosted Xcode results must be checked separately for the exact pushed SHA.
* **Passed** a local Draft 2020-12 request schema check with five valid and six invalid lyric or subscription cases. The personal build and transfer tests exercise extension packaging with fixtures. The version, executable, platform and identifier must match the app.
* **Passed** 103 Python checks under `scripts` and 214 under `scripts/tests`. A Windows Swift harness exercised the updated screenshot matching rules on text inputs. All 36 screen cases and four status bar cases passed. Apple Vision itself runs on the hosted Mac.

## Hosted checks

At [fcf53ca](https://github.com/JimmyLeung-GNS/DX340Remote/commit/fcf53ca1089cc735b3454df80eadb7966f1528c6) the [native Apple run](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50862714807) passed with 57 Swift tests and six captures. Both the [shared phone run](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50862714724) and [Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50862714822) failed the player-detail capture after the simulator app built and launched. Both logs showed Vision read the small speaker and label together as `<)) volume`. The screenshot showed the expected track, artist, number and controls. The revised matcher accepts that specific observation or Volume and continues to require the expected title, artist, and all tabs. The two failed runs did not reach the ActivityKit check. Check the newer runs against their exact SHA.

## Remaining tests

* **Volume** requires a listener to choose and confirm the two wheel endpoints on the actual output. Check one step at a time, both boundaries and invalidation after an output change. Do not infer sound pressure or hearing from the number. Never send a compensating step after a timeout.
* **Physical iPhone** requires a personally signed Runner and LyricsLive, the same team and separate bundle IDs. Check Bluetooth, the file picker, installed translation pairs, timed lines, live pause/seek, background, Dynamic Island on supported hardware, interruption, transfer of control and dismissal. Record any delayed or stale lines. A simulator launch cannot establish background delivery on a sleeping iPhone.
* **Other gates** remain in the [21 December record](2026-12-21-output-recovery.md#open-physical-gates). The [118/65 desk acceptance](2026-12-19-apple-library.md) remains attached to those builds. There is no new hearing, original street accessory, unplugged hold, strict T01, walking, range, bag, call, battery, multi-DAP or Watch result here.

See [using lyrics](../connection-guide.md#read-lyrics-on-the-phone), [setting the range](../connection-guide.md#control-the-player-volume) and the [BLE clock contract](../../protocol/specification.md#optional-clock-for-live-lyrics). The [Dynamic Lyrics reference](https://musiclyrics.cn/?lang=zh-TW) informed the feature choices. The app uses [Apple Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) and [installed translation languages](https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:)). No web service is part of playback control.
