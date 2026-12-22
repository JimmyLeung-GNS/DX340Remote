# Windows follow-up on 22 December 2026

The owner resumed development after the [Mac transfer](2026-12-22-player-volume.md). This checkout includes the [later handoff](https://github.com/JimmyLeung-GNS/DX340Remote/commit/457f35ae6cbda14dcd7ca057b5f6ce3b2e13c8b4) and its verified [shared phone build](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51051514851) from `07e798a`. The [sanitized measurements](2026-12-22-player-recovery.json) distinguish installed software, intermediate builds, the current pair and deliberately lost replies. Times below are UTC.

## Physical equipment

**Verified by read-only inspection.** The DX340 was available again on this Windows PC. At 12:21, 13:17, 14:19, 15:01 and 15:35 the player ran Android 13 with Companion 0.1.0 (1), APK `0487c979d79116f17a78843e9512cd9db08fdc86db42aabf33a028ef3abe58c9`. This is the build from the Mac. Wired media level stayed at 30. Mango Player 4.1.37 was paused at 79,253 ms and Apple Music 7.1.0 at 15,601 ms. The service and GATT connection were present. The card was mounted. The sampled controller and source preferences, notification and accessibility access and mount inventory matched. No test changed playback, volume, controller access, apps, settings or storage on this player.

**Previous evidence only.** The Mac recorded SD Card in Apple Music's own UI at 11:43. The Windows checks did not open Apple Music or verify its downloads. The last recorded personal iPhone 15 Pro installation was the shared 0.2.0 (2) app and extension from `20e57be` on iOS 27.4. The Pixel 9a last had Remote 84. See [the earlier Android checks](2026-12-22-lyrics-volume.md) for Remote 85.

**Blocked on this host.** No physical phone was available to the test commands. A connected controller on the DX340 is insufficient to identify a phone. No physical playback, hearing, volume adjustment, route change, sleep interval, personal iPhone update or physical Live Activity is attributed to these builds.

## What changed

* The shared Player waits for a fresh level on return and after a volume command. A late library event, busy indicator or bridge error cannot confirm a change. If the read stalls, **Last volume** offers a refresh. A missing first native event exposes that read after 13 seconds. This never issues a second adjustment.
* The reader's speaker opens the same slider without losing the active lyric. Close the panel to restore timing options. Larger increases still require confirmation. A wheel change, new song, route change, lost approval or leaving the foreground retires a pending gesture. Only the affected confirmation closes.
* Remote stops accepting commands as soon as Disconnect is tapped. It retains the saved player and reports a failure if native cleanup cannot be confirmed. Setup explains where to find a system pairing request. A connected player with no enabled source reports that condition and no longer implies Mango is active.
* The native clients distinguish a delivered command with a missing reply from an unfinished write. They read state or reset the saved link without repeating the request. On current Android versions Companion also checks the predicted media route during observations and before output-sensitive actions. A changed port can invalidate a target even if the connected device list and level stayed the same. See the [capability limits](../distribution-and-player-compatibility.md).
* An optional [request series](../../protocol/specification.md#request-ids-and-duplicate-delivery) keeps the last 32 request records plus a high-water mark for the approved connection. A discarded or skipped number cannot execute later. Older versions use their existing UUIDs. The existing bond, approval and controller ownership checks still apply.

## Simulated Android Bluetooth

Two isolated headless Android 15 API 35 emulators used Android Emulator 36.1.9 and its virtual Bluetooth transport. Both ran with airplane mode enabled, Wi-Fi off and Bluetooth on. The mobile data flag remained set, so this cannot establish strict T01. Emulator audio output was disabled. The ordinary apps used the shared Flutter entry point and normal Companion package. The development certificate matched the earlier APKs. Each installation was scoped to a verified virtual device with matching package, AVD name and Android emulator property. Installed APK hashes were read back.

The phone builds in runs 20 through 67 predate the final Flutter changes. The labels in the JSON refer to archived APK pairs. `previous` means Remote 85 and Companion 128. `before-pairing-ui` predates the revised setup instructions. `pre-reset` includes those instructions and predates the final Flutter bridge and Disconnect guards. The Companion is identical between `pre-reset` and `current`.

| Run | Remote / Companion | State reads applied | Median | Max | IDs |
| --- | --- | ---: | ---: | ---: | --- |
| 20 | f2baa542 / 83653d86 | 44/44 | 87 ms | 97 ms | Ordered 2–45 |
| 60 | 06366c38 / d1e52978 | 52/52 | 84 ms | 94 ms | Ordered 1–52 |
| 65 | 85 / d1e52978 | 4/4 | 87.5 ms | 95 ms | UUID |
| 66 | 06366c38 / 128 | 3/3 | 86 ms | 90 ms | UUID |
| 67 | 06366c38 / d1e52978 | 3/3 | 83 ms | 87 ms | New ordered series |
| 74 | f317f79b / d1e52978 | 68/68 | 83.5 ms | 115 ms | Ordered 1–68 |

The virtual player was asleep during the reads. Each report passed `scripts/summarize-connection-reports.py` validation. Run 20 excluded the preceding baseline. These are native request-to-reply times with no reported connection transitions during the counted reads. They do not measure tapping, audio or a real radio.

* **Failed first pairing.** The virtual devices left the system request in notifications. An unattended attempt expired. **Verified on retry** by opening the pairing requests, comparing the codes and approving the intended virtual controller. Contact sharing was unnecessary. This failure led to the new instructions.
* **Verified in simulation on f2baa542 / 83653d86.** Returning to Remote issued a single state read. After cycling the virtual phone radio, the app reauthorized automatically. After cycling the player radio, the first check still showed a disconnected phone. A subsequent saved-player attempt reauthorized without user input. The phone also returned after process termination. After force-stopping Companion, opening Companion once was sufficient for a new handshake. A force-stopped service cannot receive remote commands until it runs again.
* **Verified on 06366c38 / d1e52978.** Updating in place retained approval. Disconnect persisted through a cold phone launch. No write was submitted in the eight-second observation. One deliberate Connect tap restored control with the virtual player still asleep. Exchanging builds in both directions required no repeat pairing.
* **Verified on f317f79b / d1e52978.** The in-place Remote update kept the saved player. Disconnect survived a cold launch. The phone submitted no write during the nine-second observation. A single Connect tap sent HELLO and AUTHORIZE without new pairing. All 68 subsequent state reads applied while the virtual player slept.

### Background and return, runs 68–69 and 75–76

**Passed in simulation on 06366c38 / d1e52978.** With the virtual player already asleep, the phone exported an idle baseline and went Home. Both displays then slept. The host monotonic clock measured 1,800.02 seconds over 61 samples, 30 seconds apart. Rounded wall-clock time on Windows went from 14:32:43 to 15:02:41. Both Android sleep and wake counters, process IDs and foreground services stayed unchanged. The virtual GATT server reported a connection at every sample. On waking only the virtual phone and reopening Remote, the player stayed asleep. The comparison against the baseline had no connection phase changes and one new request, GET_STATE, applied in 118 ms. No playback, selection or volume command appeared. This is a sampled emulator result with a virtual radio. It cannot close the unplugged physical gate or establish a real battery drain.

**Passed in simulation on the final Remote and Companion, f317f79b / d1e52978.** The 61 samples spanned 1800.05 seconds between the first and last checks. Another check after the 30-minute mark and before waking the phone confirmed the same sleep and wake counters, virtual GATT connection, foreground services and processes. The baseline from run 74 and the report after the phone returned show zero connection transitions. The single new request was the next GET_STATE in the same series, applied in 298 ms. The virtual player remained asleep. No volume or playback command occurred.

## Intentional faults and local gestures

**Separate synthetic host.** The unmodified f2baa542 phone connected to an isolated emulator package with its own paused media session, test source and fault injection. This package used its own identity, no Apple Music or Mango installation, and no real headphones. The test-only package was removed from the virtual player afterward. The phone's report kept the preliminary LOCAL_APPROVAL_REQUIRED replies separate from the fault interval. The following action timeouts remain timeouts.

| Injected failure | Result observed |
| --- | --- |
| Suppress volume RESULT after ACCEPTED | One level write, 5 to 4. A push did not re-enable the buttons. Action timed out at 12,007 ms. One GET_STATE returned in 132 ms. |
| Suppress NEXT RESULT | One skip, synthetic item 1 to 2. Action timed out at 12,007 ms. One GET_STATE returned in 118 ms. |
| Suppress volume ACCEPTED, RESULT, pushes and follow-up GET_STATE reply | One write, 4 to 5. Timeouts at 12,004 and 12,003 ms. The phone sent HELLO and AUTHORIZE and read 5. No second adjustment. |

**More simulated checks.** On the emulator's 0–15 scale the reader sent one drag from 5 to 3. Two individual taps restored 4 then 5. A pending increase to 13 disappeared after Settings changed media level to 4. No remote write followed. Settings restored 5. An earlier shell attempt and volume-key inputs did not move the level and were excluded. In a separate delayed UI fixture, two quick taps sent one 30 to 29 step, a drag sent 30 to 18, Home cancelled a pending increase and a bilingual cue remained visible with the slider open. These values were test data.

## Automated verification

| Check | Result |
| --- | --- |
| `scripts/build-android.ps1` | **Passed.** 672 unit tests, including 130 protocol, 16 controller, 7 cache, 295 source and 224 host. No failures or skips. Debug lint had 42 Companion, 6 native Remote and 1 UI probe warnings, zero errors. |
| Flutter 3.41.4, `flutter test --no-pub --reporter expanded --concurrency=4` in `phone/` | **Passed.** 1,321 tests. After an initial UI test missed a button behind the tab bar, the connection help was shortened and the test required a tappable button. The bridge interruption, delayed Disconnect and missing first event regressions failed before their fixes. |
| `scripts/build-phone.ps1 -WithoutTests` after the full suite | **Passed.** Locked packages, analysis, release APK and lint. Five warnings and zero errors. The signed development APK is for local testing. The checksum script tests passed. |
| `scripts/test-swift-protocol.ps1` and local Swift checks | **Passed on Windows.** 55 portable tests. 27 shared delivery decisions, 17 negotiation vectors, 10,000 ordered operations in Kotlin and Swift and checks for late and duplicate replies. The portable capture predicates passed 42 readiness and 4 status-bar cases. Syntax checks cannot test CoreBluetooth or Apple Vision. |
| Python script suites | **Passed.** `python -m unittest discover` with `-p 'test_*.py'` and `-s scripts` then `-s scripts/tests` ran 103 and 214 cases respectively. |
| Additional local layout exercises | **Passed with contrast warnings.** 432 cases across both platforms, compact, landscape, tablet and up to 3.2× text. Two separate 60-capture sets had no tap-size or label warning. The first font fixture lacked CJK glyphs. The Microsoft JhengHei repeat showed the bilingual cues. Flutter estimated low contrast on 29 and 34 label regions respectively. Sampling the most contrasting repeated text color against the dominant background in those regions gave 6.36–8.88 and 6.36–9.61 to 1. These samples cannot certify device accessibility. |

**Supplementary Flutter rendering.** The lyrics controls and file, search, timing and Live Lyrics panels were checked at eight layouts each. All nine sample cues were checked just before, at and just after the timestamp, including a silent section. The volume fixture rendered the reported values 0 through 100 and matched each displayed number to the slider. These checks used test data and a local Windows font. They cannot establish that the player applies every requested value.

## Additional Windows checks on the application source at b30e39a

* **Verified by read-only inspection at 15:21 UTC.** `scripts/android-player-inventory.py` queried Mango and Apple Music separately over USB. Both apps matched the versions recognized by the adapters. Each exposed one framework media browser service. Apple Music advertised selection by media ID and queue item. Mango advertised toggle, next and previous. These declarations alone cannot establish that a service accepts this client or plays the requested item.
* **Passed in a local timing comparison.** The Dart lyric reader model and Swift Live Lyrics timeline agreed on 26,400 synthetic positions across 80 bilingual documents. Cases covered cue boundaries, paused and moving positions, offsets, blank cues and song endings. No iPhone or Bluetooth clock was involved.
* **Passed in the JVM benchmark.** `:library-cache:metadataBenchmark` with 10,000 in-memory tracks and 400 pages measured 1.0233 ms for the first cached page and 10.672 ms for the first uncached page. The largest encoded page was 5,014 bytes. This measures LibraryIndex alone. It excludes phone rendering, the production browser cache, source scans, radio and player response times.
* **Hosted checks.** Keep [the first screenshot failure and its correction](../continuous-verification.md) separate from application behavior. The correction changes the verification script only.

**Count correction on 23 December.** The original total of 861 included 189 old Companion release test results dated 20 December. The Windows build script did not request that task. The corrected count above covers only the targets in the recorded build. The [subsequent report](2026-12-23-saved-player-return.md) counts a fresh release run separately.

## Next physical checks

1. Recheck the installed versions, signer, selected source, level, route and owner of the active controller. Retain approvals and Apple Music's SD Card destination. Do not replace a working install for a status check. Use the [personal iPhone guide](../iphone-without-app-store.md) on a Mac with local profiles and the ordinary Flutter Release build.
2. Test an approved phone returning with the player asleep, then the original street accessory connecting and disconnecting. Check both a same-level route change and a real wheel change. Verify the phone retires an existing drag or confirmation and reads the new level. Keep normal checks read-only. Use the [dedicated level trial](2026-12-22-player-volume.md) only in a suitable listening setup.
3. Exercise offline Apple Music selection outside the previous queue and actual Mango playback from Music. Retain separate evidence for audible output. Continue the unplugged 30-minute sleep, walk, bag, range, battery, call and strict cellular-off tests. Later verify a second Android DAP, personally installed iPhone BLE and Live Lyrics behavior, then Watch. Keep the [118/65 desk results](2026-12-19-apple-library.md) attached to those versions.
