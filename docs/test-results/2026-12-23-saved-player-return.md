# 23 December 2026 · Reconnecting to a sleeping player

Windows, Hong Kong time. [Measurements by Android build](2026-12-23-saved-player-return.json) · [previous test and install inventory](2026-12-22-player-recovery.md) · [last physical player update](2026-12-22-player-volume.md).

**Verified on two Android 15 emulators.** With Companion in the background and the virtual player asleep, Remote returned without a tap after all ten player and both phone Bluetooth restarts on the latest pair. Cancel stayed in place as the app retried. The shared phone interface now shows the current output, scale and size of a proposed large increase. A pending adjustment is dropped when the output changes.

**Open on physical devices.** Read-only ADB checks at 01:10 and 02:08 HKT found the Android 13 DX340 on its previous Companion (`0487c979…`), with an active connection and wired level 30. Mango 4.1.37 was paused at 79,253 ms and Apple Music 7.1.0 at 15,601 ms. The card was mounted. Sampled settings, approvals and access matched the earlier inventory. Bluetooth and Wi-Fi were on. There was no physical Android phone in ADB. No app, source, volume, controller or storage change was made on personal devices. The previous SD Card selection was seen in Apple Music on the Mac run. This check did not open the app or inspect downloaded songs.

## Why reconnecting could take so long

A shutting-down player can remove its GATT service while the radio still accepts a connection. Android then sometimes reports a connection but never completes service discovery. Reusing the same channel can spend every remaining attempt on that state. A manual Connect just after Cancel could also run out of attempts.

* After an authorized, still-bonded player invalidates the service and disconnects before rediscovery, Android Remote now uses its existing scan for that exact player first. It never picks another player by name. The first replacement discovery gets a three-second check for a missing callback. A fresh service change or finished discovery retires the check.
* After a discovery timeout on a saved player, close the old client and let the matching LE disconnect release the next attempt. The fallback is 4.5 seconds after close. The normal eight-second saved discovery deadline still applies to a manual Connect. First pairing, later MTU and subscription work, the separate write timeout and the total retry budget are unchanged.
* On both phone layouts the Cancel button has the same position and gesture across Connecting, Retrying and Waiting. A release belonging to an older attempt cannot disconnect the new one. A held Disconnect also cannot act on a replacement. The native Android timing change does not alter Swift CoreBluetooth.

## Virtual Bluetooth results

Two isolated x86_64 API 35 emulators ran the ordinary installed apps. Wi-Fi was off and Bluetooth on between interruptions. Both had airplane mode set and a mobile data preference, so these runs cannot certify strict cellular-off T01. They had no supported source app and audio output was disabled. The test used the real phone UI and Android BLE APIs with a virtual radio. At each interruption it checked that player controls were absent, the sleeping player's power markers and both process IDs stayed unchanged, and controls returned before tapping Refresh. Each return logged only HELLO, AUTHORIZE and the requested GET_STATE, with a new ordered series and an applied result. There was no playback or volume command.

| Run | Player / phone restarts | Advertising to controller approval on the player | Player Bluetooth enabled to controls observed |
| --- | --- | --- | --- |
| 78, application from `3d6a641` | 2 / 2 | 14,999 and 14,998 ms | 19,579–19,734 ms |
| 87, new recovery before final layout edits | 10 / 2 | 212–3,478 ms, median 1,479 ms | 4,219–7,922 ms |
| 93, current pair | 10 / 2 | 202–3,409 ms, median 1,475.5 ms | 4,187–7,922 ms |

Run 93 used Remote `40be35f7…` and Companion `0a9d9070…`. The first three player trials used the same nominal delay as the baseline. Their controller approval times were 1,337, 1,535 and 1,564 ms. The longer outage used the OS wait once. All ten player trials released the pending retry on a matching disconnect. The two phone restarts took 4,391 and 4,110 ms to show the controls. The twelve fresh state reads took 76–95 ms from registration to reply. These are different clocks. Screen timing includes polling and UI extraction, while approval timing uses two events on the player. The small earlier sample and different outage lengths do not predict street performance.

The JSON keeps the intermediate APKs separate. Runs 79–81 tried the saved scan, a fresh scan variant and a fixed delay. The delay made the short outages slower. With only the early discovery check, run 82 entered the OS wait on eight of ten player outages. Adding the release check in run 83 reduced that to one. Its slowest observed return to controls still took 15,219 ms. Run 84 repeated one outage on each side before the Cancel test below.

## Background, relaunch and explicit stop on the same app builds

**Verified in simulation on the applications at [e104294](https://github.com/JimmyLeung-GNS/DX340Remote/commit/e10429444d8daf7abe538b0bc0aab1e38b14db18).** Runs 95–105 used the run 93 APKs, with Remote on one Android 15 emulator and Companion on the other. Both had Wi-Fi off and virtual Bluetooth on. There was no playable source. The checks never changed a physical player.

| Trial | Result | Evidence limit |
| --- | --- | --- |
| Both displays asleep, phone behind Home | 61 observations over 1,800.313 seconds. The largest gap was 30.281 seconds. Android wake and sleep counters, processes, foreground services and virtual connection counts remained stable. Reopening Remote sent only GET_STATE. Write completion took 56 ms and the applied reply took 128 ms. No connection or playback event appeared. | Sampled virtual background behavior only. The player's display remained off through the phone return. |
| Android Task Manager stopped Remote, then one cold launch | 10/10 authorized on the first attempt, 1,281–1,578 ms, median 1,375 ms. HELLO and AUTHORIZE only. Phone PID and report instance changed each round. | Time from starting Remote to observing the virtual player's authorization. One preliminary observer failed when checking for a deliberately stopped phone PID. It was excluded before the ten complete rounds. |
| Remote behind Home, then one warm return | 10/10 issued only GET_STATE. Automatic write observed at 375–453 ms, median 406 ms. Applied reply from registration took 85–143 ms, median 122 ms. | No radio or process change. Arrival of visible controls also checked separately with UI Automator. |
| Explicit Disconnect, stop and reopen Remote | No writes, foreground connection service or authorization for 11,235 ms after reopening. One manual Connect reached authorization in 437 ms. A deliberate read applied in 101 ms. | Disconnect preserved the saved player and suppressed automatic return. |
| Android Task Manager stopped Companion, then one reopen | Old controls disappeared. After launching Companion, the service returned in 2,047 ms and the existing phone was authorized in 3,187 ms. Back closed the player window. After putting it to sleep, a deliberate read applied in 98 ms. | This trial deliberately woke the virtual player to launch the stopped app. Home, a firmware Recents swipe, Settings force-stop and Companion’s own Stop button are different cases. |

The repeated-launch observer used the event and exchange checks in [verify-saved-player-return.py](../../scripts/verify-saved-player-return.py) with separate emulator-only UI assertions. It did not invoke that script’s physical media checks. During the repeated phone launches the player had no visible app window. The Android process and power markers on the player stayed unchanged. There was no connection troubleshooting, source command or volume change between cold and warm launches.

### Bluetooth was unavailable for longer than a minute

In runs 99 and 100 the first one-minute wait survived a trip to Home and back. Remote later changed its instructions for the longer wait. Cancel kept the same bounds. There was no write while the radio was off.

* **Remote stayed open.** The virtual player was offline for 118.562 seconds. After advertising returned, the player recorded approval 214 ms later. The controls were observed 4,609 ms after the Bluetooth enabled flag. A deliberate read applied in 91 ms.
* **Remote left the foreground during the extra wait.** The attempt ended and the connection service stopped. The virtual player was offline for 118.141 seconds. There was no write in the 6,172 ms between enabling the radio and reopening Remote. One launch produced approval in 797 ms. A deliberate read applied in 75 ms.

### Bluetooth went away while both displays were asleep

In runs 101–104 Remote was behind Home before the player radio went off. Times below are measured from the observed off flag to the enable request. Android wake and sleep markers on both devices and both process IDs stayed unchanged until the phone was deliberately woken. The player stayed asleep even after Remote came back.

| Run | Radio off | Before waking the phone | On opening Remote |
| --- | --- | --- | --- |
| 102 | 7.250 s | Authorized 266 ms after advertising | One automatic state read applied in 94 ms |
| 101 | 25.047 s | Authorized 184 ms after advertising | One automatic state read applied in 107 ms |
| 103 | 50.438 s | Authorized 220 ms after advertising | One automatic state read applied in 113 ms |
| 104 | 104.390 s | Background attempts exhausted. No writes in the 13.313 s after Bluetooth returned and before waking the phone. | One automatic HELLO and AUTHORIZE restored the controls. No manual Connect, separate read or player wake. |

**Stopped Companion with Bluetooth off on reopen.** In run 105 the Android Task Manager equivalent stopped the virtual player app. Bluetooth was then disabled. Opening Companion once restored its service in 1,969 ms. The screen said “Phone control will resume when Bluetooth is on.” Back closed the window. After putting the virtual player back to sleep and enabling Bluetooth, authorization was observed in 1,344 ms. The phone sent only HELLO and AUTHORIZE before a deliberate state read, applied in 77 ms.

Across nine consecutive exports from runs 97–105, the phone journal contained 26 applied replies across nine handshakes and eight state reads. The journals retained the failed connection phases in runs 100 and 104. Each subsequent return was a new attempt. No playback, source, volume or approval change was requested. These are radio interruptions in a virtual environment. Attaching and releasing the original street headphones still needs its own trial.

## Cancel, explicit return and a missing callback

**Failed on an intermediate pair.** The controller in run 84 missed the first tap as the retry screen changed. A second trial stayed idle after Cancel even after Bluetooth returned. The first explicit Connect failed after 17,382 ms. A second Connect restored the link in 335 ms. Flutter reproduced a moving target on Android (112 logical pixels) and iOS (165). Separate tests also caught a stale Cancel acting as Disconnect before the next frame.

**Fixed in simulation.** The form stays put and checks the identity of the active gesture at release. On the run 87 pair, all nine Cancel trials in run 88 remained idle after the radio returned. Each recovered with one explicit Connect. Eight took 278–420 ms from the new Connecting phase to Connected. One discovery callback went missing. The controller closed the old client and waited for link release. It recovered in 9,555 ms without a second tap.

**Verified again on the current pair.** In run 94 all three Cancel taps removed the retry. The app stayed idle for at least 14.86 seconds after re-enabling Bluetooth in each trial. There was no outgoing request until the single explicit Connect tap. The previously failing case again hit the discovery timeout and recovered in 9,505 ms (11,578 ms to the UI observation). The other two connected in 350 and 382 ms. Each fresh read applied, and the virtual player stayed asleep. Run 93 began with 12 journal rows already present, including the earlier injected timeout. The three new trials and twelve restarts were measured from that baseline. They added 45 applied replies in total.

## Volume while reading lyrics

**Verified with a separate test-only Android app.** The two Remote builds were also exercised against a synthetic paused media session on a virtual 0–15 scale. A separate package injected output changes and withheld a single reply. It was removed from the emulator before run 93. This checks the actual phone UI and messages over simulated Bluetooth. It does not exercise a physical volume wheel, speaker, DAC, Bluetooth headset or music source.

| Scenario on current Remote | Observed |
| --- | --- |
| Preview an increase from 5 to 12 on Player, then change to a different wired port with the same level and label | Confirmation showed **Wired headphones**, current level 5 of 15 and a seven-step increase. Changing the port dismissed it without sending an adjustment. |
| Change the output without notifying the phone first | Companion test app returned OUTPUT_CHANGED in 116 ms. No level change. A missing output disabled adjustments. |
| Apply one step down and drop the result | The virtual level became 4 once. The phone showed Checking volume, recorded the unanswered request at 12,011 ms and applied one GET_STATE in 113 ms. A separate tap on + restored 5. No automatic second step. |
| Import [the bilingual LRC](../../phone/test_support/Glass-Harbor.lrc) through the offline Android file picker, then show volume inside Lyrics | A pending increase to 13 showed eight steps. Another wired port dismissed it without a write. The same bilingual line stayed visible through simulated Bluetooth audio at 5 → 4 → 5 and a return to wired. Two explicit taps produced two adjustments. |

The updated UI reports a recognized output category and the scale the player supplies. A plain player label replaces the DX340 assumption for unknown hardware. Route information changing during a gesture cancels it. A new heading reserves space for the largest value. Earlier 99 → 100 drags at 2.2× text moved the control by 53 logical pixels on Android and 106 on iOS. Both now keep the same position. Tests include a 320-pixel layout at 3.2×, adjustable and read-only values, and large integer scales. Other players still require per-device validation.

## Prior build sustained read test

**Verified on `3d6a641` only.** After the [previous 30-minute simulation](2026-12-22-player-recovery.md), 2,004 UI taps produced 2,001 state reads. Remote suppresses overlapping refreshes. The reports do not show which taps reached it. Including the earlier reads and the return from sleep, 13 overlapping exports contained 2,070 consecutive applied reads under one authorization, with 1,816 journal rows evicted by the end. No numbers were skipped or repeated. Native write completion was 33 ms median, 51 ms p95 and 318 ms maximum. Decoded replies were 87 ms median, 118 ms p95 and 1,365 ms maximum. No commands to a music source were part of this trial.

The new [continuity review](../connection-reports.md) counted 2,072 requests including HELLO and AUTHORIZE. Deliberately removing a middle export failed with exit code 2. Use `python scripts/summarize-connection-reports.py --continuity` followed by the ordered idle reports. A gap in journal history prevents a continuous count. Keep private raw reports local.

## Verification before the push

| Command or check | Result on Windows |
| --- | --- |
| `scripts/build-android.ps1` | 683 passing unit tests across protocol (141), controller (16), cache (7), sources (295) and Companion (224). Debug lint warnings for Companion, native reference and UI probe were 42, 6 and 1. No errors. |
| Android Gradle `:host-app:testReleaseUnitTest :host-app:lintRelease` | 205 release executions passed. These overlap the debug suite. 40 lint warnings and zero errors. The previous report now excludes 189 old release results from its 672-test count. |
| Flutter 3.41.4 in `phone/`, `flutter test --no-pub --reporter expanded --concurrency=4`, then `scripts/build-phone.ps1 -WithoutTests` | 1,337 tests passed. Analysis, release APK and lint passed. Five lint warnings. |
| `scripts/test-swift-protocol.ps1` and Swift syntax check | 55 portable tests passed and 17 files parsed. No local Xcode or radio test. |
| `python -X utf8 -B -m unittest discover` with `-p 'test_*.py'` and `-s scripts` or `-s scripts/tests` | 103 and 222 tests passed, including eight new continuity cases. |
| Additional local Flutter fixtures | 437 checks passed, including 432 layouts across both platforms and up to 3.2× text. Reviewed slider samples 0–100, nine timed cues and reader panels. The two 60-screen sets had zero label or target-size warnings. Flutter estimated low contrast in the same 29 and 34 navigation label regions as the earlier run. These warnings and physical accessibility review remain open. |

**Hosted checks have separate evidence.** All three [GitHub workflows](../continuous-verification.md) passed on `e104294`. Mac preparation needed a second run. Preserve the first launch failure, and verify the new simulator script on its own revision. An unsigned iPhone build, simulator Live Activity or picture of controls cannot verify physical installation, audio or BLE.

### Follow-up checks on the same app code

* **Lyrics.** The Dart reader and Swift Live Lyrics model agreed at 48,000 positions in 120 synthetic bilingual LRC documents, including different speeds, delayed samples, pauses and track ends. The comparison covered current, translated and next lines. It ran on Windows. The earlier 26,400 comparisons used a separate input set. Neither proves Lock Screen timing on a phone.
* **Readability.** A second pass sampled the rendered text bands in all 63 flagged navigation label regions. Estimated contrast was 6.36–9.61 to 1. This narrower measurement does not dismiss the Flutter estimates or replace a physical readability and screen reader review.
* **Simulator launch checks.** After adding eight cases for the shared app’s first launch, both Python suites passed again with 111 and 222 tests. See [the first Mac attempt and follow-up](../continuous-verification.md).

## Next physical checks

1. Check the active controller, matching app signers and current route first. Preserve approvals, level and Apple Music’s SD Card destination. Use the [original street procedure](../phone-reliability-runbook.md) with the actual accessory. Test return from sleep and approved control before any local play or manual refresh.
2. Check offline Apple Music selection outside the queue and a local Music file through Mango, including the playlist actions. Observe track, state and advancing position. Keep hearing and audio quality separate. Try a volume change only in an owner-authorized level trial.
3. Keep unplugged continuous sleep, strict cellular-off T01, walking, bag, range, battery and calls open. The older desk results stand on their own builds.
4. On the owner’s Mac, use the [personal iPhone installation procedure](../iphone-without-app-store.md) for the real app and Live Lyrics extension. Check the layout, Lock Screen, Bluetooth return, controls and lyrics on the signed device. Watch and other DAPs remain separate.
