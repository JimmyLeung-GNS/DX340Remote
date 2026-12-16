# Closing the player window and reconnecting from a phone

16 December 2026, Asia/Shanghai. [Structured results and exact installed hashes](2026-12-16-connection-recovery.json) · [Everyday use](../connection-guide.md) · [Personal iPhone install](../iphone-without-app-store.md)

**Verified on DX340 and Pixel 9a.** Leave **phone control enabled**, close Companion with **Home**, **Back** or **Keep running in background**, and open Remote on the approved phone. The player can accept a fresh connection with no Companion window and the display off. **Avoid swiping the player app away.** On this firmware that force-stopped the service and affected optional browsing access. Reopening Companion once restored enabled control. Explicitly choosing Stop or Disconnect has a different result.

**Scope.** The owner resumed development after the [1 November switch](2026-11-01-device-switch.md). Its earlier source, offline, audio and failure evidence belongs to the recorded builds. This series used physical Bluetooth with USB observation. Wi-Fi and the mobile data preference were enabled except where recorded. Range and strict offline use require separate checks. No playback was sent from Windows. The controller tests used local UI actions, public source state, targeted app logs and controlled debug faults. The raw device material stays local in `artifacts/connection-20261216`. All durations below are observations that include scheduling and instrumentation overhead.

## Inventory and package identity

| Device | Environment | Software |
| --- | --- | --- |
| iBasso DX340 | Android 13, API 33, `eng.iBasso.20260812.181952` | Companion 0.1.0 (1), Mango Player 4.1.37 (240), Apple Music 7.0.3 (1626) |
| Pixel 9a | Android 17, API 37, `CP3A.261005.005` | Shared Flutter Remote 0.2.0 (2), Kotlin Bluetooth service |
| Windows | Build 26300, Python 3.11.5, Bleak 3.0.2 | Already bonded, approved controller used for two-link handoff checks |
| Apple | Hosted Mac and simulator, no physical iPhone | Native reference and shared Remote are separate test targets |

The incoming Companion hash began `92b9972d` and Remote began `9f085bc2`. Package version labels alone do not distinguish these development builds. Every replacement used an in-place install with matching signer, followed by a digest check of the installed APK. The structured report maps the following local build labels to SHA-256. No key, pairing code, Bluetooth address or controller identity is included.

| Series | Companion / Remote | Interpretation |
| --- | --- | --- |
| First window and outage trials | host-1 / pixel-1, then host-2 / pixel-2 | Initial corrections and failures before the longer Bluetooth wait |
| Saved phone trials | host-2 / pixel-3 | Explicit cancel, timeout, return, and first nearby reconnect series |
| Background trials | host-3 / pixel-3, then host-4 / pixel-4 | Closing the activity and protecting the task from a Recents swipe |
| Handoff trials | host-5 / pixel-5, then host-6 / pixel-5 | Old peer departing while a transfer is in progress |
| Shared controller checkpoint | host-7 / pixel-6, source `f7fcb82` | All four phone tabs, approval and handoff expiry, lifecycle and radio checks |
| Burst recovery | host-8 at `656703e` with unchanged pixel-6 | Additional delayed recovery within the rolling limit |
| Mango index and folder trials | host-9 / pixel-7 at `d2a02e8`, intermediate host-10 then host-11 at `e368336` | Track identity, source failure and index recovery |
| Service changes | pixel-8 with host-11 then host-12 at `340a626` | Time-limited discovery on an existing Android link |
| Back and source availability | pixel-9 at `2cae775` and host-13 at `592570f` | Phone layout and setup, Back on the player, debug-only silent read |
| Back and unresponsive connections | host-14 and pixel-10 through `ba7297b` | System and onscreen Back, recovery from unanswered state checks |
| Track and source feedback | host-14 / pixel-11 at `0432132` | Rapid changes of song, version-specific help, return to playback |
| Home and daily use | host-15 at `cf7bb68` / pixel-11 | Home on connected and ready screens, launch order, recovery during music |
| System stops and optional browsing | host-16 at `d48a527` / pixel-11 at `0432132` | Both launch orders, inactive service guidance, dark-screen playback in Mango and Apple Music |
| Bluetooth write recovery | host-16 / pixel-12 through pixel-15 at `54a1304` | Held writes, physical link release, automatic return, cancellation and fresh status |
| Advertising and launch timing | host-16 → host-17 → host-18 → host-19 / pixel-15 | Two alternating APKs, nearby radio checks and phone launch trials. This comparison ended at Companion `733dc3f` and Android Remote `54a1304`. |
| Ready screen and idle returns | host-20, host-21, then host-22 at `a9e449e` / pixel-15 | Two local prototypes followed by the tested background action and no-phone trial. |
| Late return, process loss and no active networks | host-22 at `a9e449e` / pixel-16 at `1be2731` | Installed APK hashes begin `7d62a40d` and `2fe90617`. The new phone build keeps waiting for a saved player while visible. |

## Finding the player with Companion closed

**Verified nearby on the DX340 and Pixel 9a.** The player service now requests [high Bluetooth LE advertising power](https://developer.android.com/reference/android/bluetooth/le/AdvertiseSettings#ADVERTISE_TX_POWER_HIGH) using [setTxPowerLevel](https://developer.android.com/reference/android/bluetooth/le/AdvertiseSettings.Builder#setTxPowerLevel(int)). The default was medium. The advertising interval, payload, permission checks and authorization path stayed the same. This affects discovery. No connected-link transmit power or audio setting was changed. The radio may be visible from farther away and may use more battery. We have no calibrated RF measurement, bag-distance result or battery comparison.

### Why discovery changed

With host-16 and pixel-11, ten launches with a new phone process reached authorization in 1,313–1,672 ms, median 1,398.5 ms. Ten returns through Home submitted GET_STATE in 250–297 ms, median 266 ms. In a later run on host-16 with pixel-15 the eighth cold launch took **28,781 ms** and required FIND_SAVED and FINAL. The first-attempt check failed and stopped there. All eight cold launches and seven warm returns eventually showed live controls. Android recorded 27,214 ms from allowing the connection to the first successful link in that slow case. The delay came before player approval.

The next series retained the delays and recorded each retry. The Pixel build remained fixed at `1b61bfbb…`. The player alternated between two APKs, each used twice. The two medium installs matched `388ce1bb…` and the high installs matched `b452f08e…` byte for byte. Android reported `txLevel=3` for the high setting. During updates to host-17, host-18 and host-19, approval followed the respective recovery markers by 436, 460 and 469 ms. Each update recorded two service changes and two waits for service readiness, with no Bluetooth client retirement. The saved choices were preserved.

| Companion | Windows detections in ten 4 s windows | Events, observed RSSI | Cold launches within 10 s and on first attempt | Cold min / median / max, ms | Median from first Android attempt to link, ms |
| --- | ---: | --- | ---: | --- | ---: |
| host-16, medium, repeat | 1 | 2 at −94 dBm | 8/10 | 1,985 / 3,820.5 / 64,468 | 2,828.5 |
| host-17, high | 9 | 60 at −86 to −76 dBm | 10/10 | 1,281 / 1,906.5 / 2,000 | 143.5 |
| host-18, medium | 3 | 5 at −92 to −91 dBm | 9/10 | 985 / 2,062.5 / 17,563 | 1,115 |
| host-19, high | 10 | 83 at −87 to −77 dBm | 10/10 | 1,016 / 1,336 / 2,062 | 228 |

**Method and limits.** Windows ran `python scripts/verify-windows-ble.py scan --rounds 10 --seconds 4 --label LABEL` with the phone process absent, the player window closed, its service running and zero connected clients. Across these windows Windows saw the player in 4/20 on medium and 19/20 on high. Two other scans made while the phone was also being tested saw nothing in 10 and 8 windows. Those observations are separate. The host-16 repeat preceded its Windows-only scan and overlapped some concurrent scans. The later runs followed their separate scans. These are sequential observations on one desk. The same physical placement, radio conditions and firmware behavior cannot be assumed elsewhere.

The phone test stopped only Remote before a cold launch and used Home before a warm return. Cold timing ends at the first observed new authorization on the player. Warm timing ends at the observed submission of one GET_STATE. The timing includes launch and polling. Control availability was checked separately. Per-return logs were collected because Android's rolling logs can lose the beginning of a long series. A slow 26,937 ms return and the 64,468 ms return included 25,450 and 62,755 ms respectively before establishing the link.

Across the high-power pair the **20 cold launches** all connected on their first attempt in **1.016–2.062 seconds**, median **1.508 seconds**. All began with the DX340 display off. Nineteen sampled off at authorization. Fifteen still showed off at all three samples. All 20 warm returns sent one refresh in 234–297 ms. One began with the player display on, and 14 had all three display samples off. The test put the player display to sleep before trials when needed. Both foreground services were present at the checks, the player window stayed closed and both paused positions were preserved. The trial sequence involved no approval tap, playback command or repeated mutation.

### Repeatable launcher check

[Run the saved-player return test](../phone-reliability-runbook.md#repeat-phone-launches-with-the-companion-window-closed) to repeat the check from another Windows PC. The parser replayed 115 saved UI and per-return log sets across the above builds. All 57 warm returns had one status submission. Of 58 cold launches, 54 succeeded without retries and four needed recovery. This replay is a cross-check of the same observations.

A preliminary one-round check on host-19 / pixel-15 gave 2,063 ms cold and 359 ms warm. A separate ten-round check with `scripts/verify-saved-player-return.py` verified **10/10** first-attempt cold launches at 1,203–2,062 ms, median 1,476.5 ms. The **10/10** warm returns sent one GET_STATE at 328–406 ms, median 375 ms. Both services and working Play and Refresh controls were checked each time. The script checked positions, audio route and level without sending a player input or display command. The display was off at all three samples for the first launch and on at the other 19 returns. Neither these samples nor the earlier short runs establish 30 minutes of sleep.

### Everyday use and faults on host-19 and pixel-15

- **Bluetooth first.** With Remote stopped, advertising was observed 3,032 ms after enabling Bluetooth. A new Remote process regained approval 1,234 ms after launch. **Phone first.** With Remote already waiting, advertising returned 3,140 ms and approval 4,219 ms after enabling Bluetooth. In both cases the Companion window stayed closed, the display sampled off at phone launch and approval, and a single HELLO and AUTHORIZE preceded a deliberate GET_STATE.
- **Both screens off during an interruption.** The Pixel started Mango’s “Starting”. The player Bluetooth disable and enable commands were 4,795 ms apart. Advertising was observed 5,906 ms after enable and approval at 7,078 ms. Both displays sampled off before the interruption, during it and after reconnection. The phone sent only HELLO and AUTHORIZE while asleep. A read followed the return to Remote and Pause followed separately. Mango was playing at speed 1 in five samples. The paused positions advanced from 64,720 to 102,376 ms. Apple Music remained paused at 207,329 ms. The wired headset level stayed at 33.
- **Playback with the display off.** Three separate pairs of Play and Pause for “Starting” produced exactly two SET_PLAYING writes per pair. The first two advanced to 108,192 and 114,945 ms but **failed the display check**. Android recorded `WAKE_REASON_PLUGGED_IN` with `PLUGGED:false` after 6,742 and 10,182 ms of sleep. The third advanced to 121,713 ms. All four display samples were off in the third test and both wake and sleep timestamps were unchanged. Apple Music remained paused and the headset stayed at 33. These are playback observations without a listening claim.
- **Unanswered read.** Ignoring one automatic status request on return from Home produced a direct recovery at 13,031 ms. A withheld write response instead produced a timeout 6,007 ms after first submission, physical link release 4,328 ms after the old client became idle, and approval 12,062 ms from Refresh. Neither fault caused a playback or volume action. A separate Cancel at 3,594 ms after the timeout held through the fallback and Home return. A deliberate Connect subsequently took 688 ms from the first Android attempt to a new radio link. See [the earlier response timing comparisons](#recovering-when-bluetooth-never-completes-a-write).

## Closing and reopening

The following checks used host-7 and pixel-6 unless a different pair is listed. The service notification and app snapshots were checked separately from the authorization event. A foreground service means an Android background component with a notification. It does not require leaving the app window on the display.

| Result | Action and evidence |
| --- | --- |
| Verified | **Keep running in background** finished the activity. No Companion activity remained in the activity stack. The empty task record had size zero. The same service process returned a fresh state read with the player display off. |
| Verified | Stopped the Pixel process and relaunched the normal launcher activity. The phone had a new PID, the player's PID was unchanged, the display was off before and after, and the player accepted the saved grant in 797 ms. The phone sent only HELLO and AUTHORIZE. |
| Verified | From Player, Play and Pause sent exactly two SET_PLAYING commands. Mango reported “Bridge 1” at speed 1 between the commands. Paused positions went from 120,964 to 126,952 ms. Display samples stayed off. Apple remained paused at 186,783 ms. Headset output remained 33. These are source observations, with no independent listening or audio quality claim. |
| Verified | Guarded process loss of the debug Companion while its activity was absent. The service returned under a new PID and epoch in 2,234 ms, and approval returned in 3,297 ms. The display was off at return. HELLO and AUTHORIZE preceded one deliberate fresh read. No old action or pairing window was replayed. |
| Verified | Stopped Bluetooth remote in Advanced, went Home and reopened Companion. The service stayed off and all three approvals remained. Explicit Enable restored the service in 437 ms. Approval was observed 4,516 ms into the following wait. Saved configuration matched the baseline. |
| Verified | The host-7 update while pixel-5 was connected and the subsequent pixel-6 launch both regained control through HELLO and AUTHORIZE. The host recorded package-update recovery. The app preference checks, access settings and approval set matched the earlier saved configuration. |
| Failed, then recovered | With host-1 / pixel-1, a Recents swipe killed the service. Android logged task removal and force-stop. Reopening Companion led to advertising and authorization 1,956 ms after the visible recovery marker. Optional Mango access required separate restoration through system settings. The new background action avoids that swipe. |
| Not tested | A physical reboot with optional startup enabled, the OEM's other task killers, range, battery cost and behavior on another DAP. A user or OS force-stop can require a launch. No continuous-service guarantee follows from these results. |

## When Android stops the player app

**Verified reconnect, separate browsing failure.** Used Android's documented [Task Manager test](https://developer.android.com/develop/background-work/services/fgs/handle-user-stopping) with `adb shell cmd activity stop-app --user current org.dx340.remote.host`. The player service was gone before each reopen. This covers the system's running-apps Stop action. The app's own Stop control intentionally disables phone control. Settings force-stop, ordinary Home and a firmware Recents swipe are different cases.

| Pair | Order after the system stop | Service seen after opening Companion | Approval seen after last launch |
| --- | --- | ---: | ---: |
| host-15 / pixel-11 | Remote remained open, then Companion opened once | 1,610 ms | 4,125 ms |
| host-16 / pixel-11 | Both stopped. Remote first, then Companion once | 1,422 ms | 4,719 ms |
| host-16 / pixel-11 | Both stopped. Companion once, Home, player display off, then Remote | 1,656 ms | 1,750 ms |

Each trial had a new player process and service epoch. The two host-16 trials also had new phone processes. The phone sent HELLO and AUTHORIZE, followed by one deliberate GET_STATE. No setup window, new approval or playback action was needed. The paused positions remained 59,089 ms in Mango and 186,783 ms in Apple Music. The original three approvals remained. In a separate launch with Companion already running, `cold-h16-p11`, a new Remote process regained control in **735 ms**. The player had no open Companion window and its display sampled off. Only HELLO and AUTHORIZE were sent.

**Verified reopen with Bluetooth off, host-19 / pixel-15.** Both apps were stopped using Android’s Task Manager command. Opening Companion once while Bluetooth was off restored the foreground service in 1,109 ms. The screen said phone control would resume when Bluetooth was on. After Home, the player window was absent. Remote opened on the phone and waited without sending a write. After turning on Bluetooth, advertising returned at 3,422 ms and approval at **4,110 ms**. Both processes and the host epoch were new. HELLO and AUTHORIZE preceded one deliberate status read. No phone control, pairing or approval button was pressed. The player display sampled off when Remote opened and at the radio enable action. It was on by the time of approval. A USB power wake appeared in the player log. Both positions, the three approvals, browsing preferences and headset level 33 were preserved.

**Direct Recents case, host-19.** Opening the system’s Recents view directly from the connected Companion landing screen still displayed its card. The recorded task was live with size one and base flags `0x10000000`. Home from this overview finished the activity and left the service connected. No card was dismissed. This differs from pressing Home or Back from the ready screen before going to Recents.

**Failed optional Mango binding.** Each of the four system stops left optional Mango browsing enabled in Settings but unbound. The first host-15 check failed its full configuration comparison. The Android service appeared under crashed services, and reopening the window again did not restore the binding. The in-place host-16 upgrade restored it once. The subsequent stops reproduced the failure on that build. Android manages the [Accessibility service lifecycle](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#lifecycle). Companion now distinguishes this condition from a missing grant. The phone explains where to open **Manage browsing**. Companion offers **Open Accessibility settings** and identifies the specific service.

**Verified ordinary control despite this failure.** With the service still inactive, Play and Pause for Mango’s “Starting” worked with the display sampled off. The track advanced from 59,089 to 64,720 ms between paused observations, with two playing samples at speed 1. The phone sent two SET_PLAYING commands. Apple Music remained paused at 186,783 ms. Headset output remained 33.

**Verified recovery of existing access.** In three checks, toggling only the already enabled **DX340 Mango browsing** service off and on through Android Settings brought it back into the bound list. The second trial showed the system’s “Not working” warning. An old system message could linger after the binding returned. All three checks preserved the accessibility shortcuts, unrelated grants and previous settings. In the first check a single BROWSE after refresh made Local folders and Playlists available. Opening Local folders separately showed Internal Storage and SD Card. On host-19 a fresh Library visit and Local folders selection sent exactly two BROWSE commands. Local folders and Playlists were enabled and both storage choices were available again. No Apple Music grant was added.

## Leaving the player ready for a later connection

**Failed prototype, host-20.** The local test set [exclude from Recents](https://developer.android.com/reference/android/app/ActivityManager.AppTask#setExcludeFromRecents(boolean)) while the player window was still visible. The flag changed to `0x10800000`, but opening Overview directly still showed a live card with size one. This approach was dropped. Home followed by Recents showed no open window, and the excluded task was empty. The same service handled one status read. No swipe was performed.

**Verified, host-21 and host-22.** The highlighted action on the ready screen closes the window and keeps the service running. Adding another phone is a separate secondary action while available. On host-21 the button worked both while connected and with Remote stopped. Launching Remote after the second close restored control in 1,953 ms with the player display sampled off at launch and approval. Host-22 moved the action choice into tested Kotlin code. The header and buttons matched the prototype in both states. The player accepted **Keep running in background**, **Back** and **Home** separately while connected. Each left the task empty and excluded. The process and service epoch stayed unchanged. One manual refresh sent only GET_STATE. In-place upgrades to host-20, host-21 and host-22 restored approval 848, 763 and 463 ms after their package recovery markers respectively.

**Verified, host-22 / pixel-15 with Remote stopped.** Android stopped Remote without setting an explicit Disconnect. With no phone process, Home closed the ready Companion window. During **1,832.063 seconds** the longest sampling gap was 32 seconds. All 62 observations found the same Companion process, a live foreground service, no activity, a ready notification, one registered GATT server with zero connected clients, and no Remote process or service. Mango stayed paused at 121,713 ms and Apple Music at 207,329 ms. The headset level remained 33. No command or new authorization was logged during the hold. Opening Remote once restored the saved connection in **1,938 ms**, with only HELLO and AUTHORIZE. The phone showed enabled Play and Refresh controls. The original service epoch, controller approvals, settings and browsing binding were unchanged. This verifies sampled availability and a real return after the hold.

**Failed continuous sleep.** Only the first sample above had the display off. Android reported `WAKE_REASON_PLUGGED_IN` with `PLUGGED:false`. The power timestamps put that wake 13,247 ms after sleep. The display was on when the phone returned. The [unplugged test](../unplugged-observation.md) remains separate.

**Verified repeats, host-22 / pixel-15.** The [portable test](../phone-reliability-runbook.md#repeat-phone-launches-with-the-companion-window-closed) verified all ten fresh launches in 1,266–2,063 ms, median 1,648.5 ms. All ten returns from Home sent one GET_STATE in 328–421 ms, median 375 ms. A separate 60-second run of the new [idle option](../phone-reliability-runbook.md#wait-with-no-phone-connected) sampled 61.094 seconds and observed the cold and warm events at 1,187 and 297 ms. Neither series had retries. These trials left the display on. The 30-minute observation above used a separate recorder.

## Bluetooth interruption and retries

**Failed late return, host-22 / pixel-15.** The phone remained on Player throughout an extended player radio outage. Using each device's own clock, the Pixel logged its last direct attempt at 84.536 seconds and then released the connection service. The DX340 advertised again at 101.865 seconds. Remote showed **Connection interrupted** and no handshake followed. Home and a return to Remote at about 113 seconds restored approval in 1,766 ms. Only HELLO and AUTHORIZE were sent. The player window stayed closed. This exposed the gap between a short automatic retry and someone turning on the player later.

- **Verified, nearby desk checks.** All 10 manual Disconnect and saved Connect cycles on host-7 / pixel-6 reached the host's approval marker in 516–562 ms, median 531 ms. Each sent HELLO and AUTHORIZE. Android can retain the underlying radio link during short reconnects. The earlier series also passed 10/10, at 500–1,485 ms. These are separate from a cold launch.
- **Verified, player Bluetooth off and on.** With Remote visible, automatic recovery reached its longer wait after 20.203 seconds, then approval 9.953 seconds after re-enabling player Bluetooth. With the Pixel on Home and Companion's activity absent, both services remained up and the player approved the phone 6.031 seconds after Bluetooth was re-enabled. Only HELLO and AUTHORIZE were sent while hidden. Opening Remote added one GET_STATE. A player screen wake occurred before that return. This result covers background connection, not uninterrupted sleep.
- **Verified, phone Bluetooth off and on.** The phone released its foreground service, showed the system action, and regained control after Bluetooth was allowed. The observed return interval was 1.734 seconds. No automatic substitution of another player was used.
- **Verified, injected faults.** A single missed indication callback recovered in 11.985 seconds including the reply deadline. Holding a valid write response and discarding that read before dispatch took 42.500 seconds on host-7 / pixel-6 and 42.484 seconds on host-16 / pixel-11. In both cases the host retired the held request after 5,008 ms. On the latter trial the phone waited for its 10-second write deadline and recovered on its last direct attempt. All three sequences contained the one original GET_STATE, a fresh HELLO and AUTHORIZE, and one new read deliberately tapped after recovery. No playback command was sent. The [later stack observations](#recovering-when-bluetooth-never-completes-a-write) retain the slow baseline and compare the updated Android client.
- **Failed earlier attempts retained.** In the first outage test Remote had given up after about 21.5 seconds. The second passive scan did not regain control inside the observation window. Bringing Remote back helped. With pixel-3 the bounded OS-managed wait for the specific approved bond regained control 11.5 seconds after Bluetooth returned. Cancel stopped retrying even on return. Waiting through the whole budget without a player released the foreground service. Opening Remote after the player returned regained control in 1.531 seconds.
- **Test harness limits.** An early hidden-case precondition saw a display wake. The next probe expected a foreground activity when the display was off, and aborted before disabling Bluetooth. The corrected test checked the activity stack, both notifications, live services and the host authorization event. The completed case is `hidden-7c`.

## Returning to a saved player after a longer interruption

**What changed.** On pixel-15 a long interruption outlasted automatic recovery. Remote had to come back to the foreground to try again. At `1be2731`, Android and iPhone share [eleven saved-player scenarios](../../protocol/fixtures/saved-player-return.json). A visible Remote can wait up to three extra minutes for the previously approved player after the ordinary retries. It stops that extra wait on Home, cancellation or expiry. It cannot pick a different player, take control from another phone or repeat a music command. The following measurements are Android only.

**Installed pair.** DX340 host-22 remained on `a9e449e`. The Pixel was upgraded in place to pixel-16. The system brought Remote back before the explicit launcher check during the upgrade. The trace contained one HELLO and AUTHORIZE and a later GET_STATE. That run has no reliable launcher timing. All three controller approvals were retained.

### Closing Companion and opening it again

| Action on DX340 | Observed result on the installed pair |
| --- | --- |
| Terminated only the running debug app process | Android started a new service in 2.079 s. The phone was authorized at 2.516 s. No player window opened. The display was off at both samples. |
| Stopped the app from Android Task Manager | The service stayed down. The phone sent no writes. At 96.016 s Remote entered its extra wait. At 109.266 s the observer opened Companion once. The service returned 1.437 s later and authorization at 3.937 s. No phone interaction was needed for that return. |
| Closed the reopened window | A deliberate status request succeeded with the Companion window closed. Both source positions and headset level 33 were preserved. |
| Launched the phone ten times with the Companion window closed | All ten cold launches passed on the first attempt in 1.281–2.468 s, median 1.844 s to authorization. All ten Home returns submitted one GET_STATE in 0.328–0.422 s, median 0.383 s. These timings end at different events. Controls were verified separately. |

**Fresh launch with the DX340 panel off.** On the first attempt a USB event woke the player 3.173 s after sleep, before the cold launch. The phone connected at 1.687 s and submitted GET_STATE 0.407 s after returning from Home, with the panel on. That attempt failed the screen-off condition.

On the repeat the observer verified the installed APKs and stopped only Remote before putting the player to sleep. Launching Remote reached approval in **1.453 s**. The panel was off at launch, authorization and final observation. Wake and sleep timestamps stayed unchanged through the live Play and Refresh controls check. This was a fresh phone process, the same Companion service, no Companion window, just HELLO and AUTHORIZE, no retry and unchanged playback, output and settings. This short test does not establish [30 minutes of uninterrupted sleep](#current-pair-with-the-phone-locked-and-player-window-closed).

**Optional Mango access failed after the system stop.** Android left the previously approved browsing service unbound. Re-enabling that same service restored it, preserving the other permissions and shortcuts. Two phone BROWSE commands exposed Local folders, Playlists, Internal Storage and SD Card. The companion window was closed. The first UI check used a shortened label and a truncated list then omitted the refresh button. Full saved screens and UI records verified the actual controls. No selection or listening result is inferred from this check. Use Home, Back or the background button for daily use.

### Late Bluetooth return and cancellation

The intervals in the middle column begin just before switching player Bluetooth off and end at the enable command. The last column starts at the event named in that cell and ends at observed authorization. The window stayed closed and the hosting process and service session stayed the same.

| Phone condition | Off to on | Time to regain control |
| --- | --- | --- |
| Already connected, Remote kept open | 118.807 s | 6.969 s from Bluetooth on, automatic |
| Remote launched while Bluetooth was off | 126.218 s | 4.891 s from Bluetooth on, automatic |
| Cancel during the extra wait | 105.861 s | Stayed idle across reopening. 1.641 s from a deliberate Connect |
| Home during the extra wait | 104.118 s | 1.359 s from reopening Remote |
| Home before the extra wait | 97.918 s | No extra wait while hidden. 1.766 s from reopening Remote |
| Remote left open until the deadline expired | 281.643 s | Stopped waiting without a retry loop. 1.563 s from reopening Remote |

**Verified.** The first two cases reached the extra wait 94.653 s and 101.603 s into the experiment. Advertising was observed 3.500 s and 3.328 s after enabling Bluetooth. The four cases that stopped waiting stayed detached for at least nine seconds after advertising resumed. Each case had no writes while unavailable, one new HELLO and AUTHORIZE on return and one separate deliberate GET_STATE. No old playback or volume action reappeared. Both players stayed paused.

### No active network

**Verified with no active network.** With both Wi-Fi radios off, the Pixel authorized in 1.250 s after launch and submitted a status request 0.437 s after returning from Home. Before launch, after reconnecting and after playback, neither device reported an active network or a non-dummy IPv4 or IPv6 default route. Bluetooth stayed enabled. The first preflight counted static `dummy0` routes and stopped before any phone action. Wi-Fi settings were restored after both runs.

With the DX340 panel off the Pixel sent Play and Pause for Mango’s current track, “Starting” by AAA. Mango reported playing at speed 1 between the commands and the paused position advanced from 121,713 to 128,481 ms. The last wake and sleep timestamps stayed unchanged during the commands. Apple Music stayed paused at 207,329 ms and headset output remained at 33. This check covers observed playback. Audibility, quality and offline library selection are separate.

**Strict cellular-off case still open.** The Pixel had no data subscription and no mobile route. Its mobile data preference remained on. Do not count this as a trial with that setting disabled.

## Recovering when Bluetooth never completes a write

These trials revisit [the November write timeout](2026-11-01-gatt-retirement.md) on the Pixel 9a with Android 17. With Companion closed and both sources paused, a debug probe held exactly one valid GET_STATE write before dispatch. The protocol and source adapters did not receive a music command. A different test below completed the write but omitted the player's reply.

**What delayed the earlier attempts.** Pixel-11's Bluetooth stack recorded no application holding the open channel at 09:19:34.881. A replacement client reclaimed it 318 ms later. Android logged a response timeout at 09:20:05.200, a physical disconnect at 09:20:05.237 and a successful new link at 09:20:06.335. The application's earlier disconnect and [client close](https://developer.android.com/reference/android/bluetooth/BluetoothGatt#close()) had not ended the physical link. This is consistent with the [Android Bluetooth implementation](https://android.googlesource.com/platform/packages/modules/Bluetooth/%2B/refs/heads/main/system/stack/gatt/gatt_main.cc#396). The idle interval can vary by phone and system version.

| Remote with host-16 | Wait after closing the old client | Idle to system disconnect | Refresh tap to observed approval |
| --- | --- | --- | --- |
| pixel-11 | No extra wait | Old channel reclaimed before disconnect | 42.484 s |
| pixel-12 | 1.75 s | 31.815 s | 44.531 s |
| pixel-13, `c622b6a` | 5.25 s | 4.023, 4.174, 4.174 s | 16.687, 16.594, 17.484 s |
| pixel-14 | Matching LE link down or 7.5 s | 4.051, 4.141, 4.091 s | 15.031, 11.828, 11.328 s |
| pixel-15, `54a1304` | Same timing, clearer retry message | 4.265, 4.141, 4.196 s | 11.266, 13.641, 15.094 s |

The 1.75-second experiment failed to reduce the delay. In the next nine trials, Remote regained approval on its first direct retry. All six adaptive trials used the matching LE disconnect. On API 33 and later Android supplies a [transport field](https://developer.android.com/reference/android/bluetooth/BluetoothDevice#EXTRA_TRANSPORT) with the [disconnect event](https://developer.android.com/reference/android/bluetooth/BluetoothDevice#ACTION_ACL_DISCONNECTED). An early, unrelated or ambiguous event cannot start a connection. A timer covers older phones and missing events. A current request to reconnect and a fresh authorization are still required. There was no device-wide Bluetooth reset.

The Pixel normally allows ten seconds for a frame. The [shorter six-second check](../../protocol/specification.md#refreshing-an-unresponsive-saved-connection) only covers a stalled first frame of a lone saved-player status check with no other traffic. One pixel-14 trial used the ordinary ten seconds. The other five adaptive trials used six. Separately, an acknowledged foreground status read with its **reply** withheld on pixel-15 recovered after 12.984 seconds including the twelve-second deadline. Each completed fault trial sent GET_STATE, HELLO, AUTHORIZE, then one deliberately tapped GET_STATE. There was no automatic command replay. These injected failures measure recovery and do not establish the frequency or cause of naturally occurring interruptions.

**Cancel verified twice.** On pixel-14 and pixel-15 the Cancel action completed about 3.6 seconds after observing the delay. Each time the phone remained disconnected past the 7.5-second fallback and after Home and return. The only write before the next manual Connect was the original GET_STATE. The player kept its enabled service and approvals. On pixel-15 the phone showed **Reconnecting to DX340** with Cancel and the last track clearly marked offline. After deliberately tapping Connect, the Bluetooth stack took 20.361 seconds from the first attempt to a link, including two unsuccessful attempts. The pixel-14 comparison took 29 ms over the same stack interval. Both used one fresh HELLO and AUTHORIZE. These are separate manual returns and both source positions were unchanged.

## Switching controllers

Only the already approved Windows PC and Pixel were used. The PC sent no music commands and did not ask to pair. Tests distinguished the second protected transport from authority to read state or control music. The structured results contain all 27 trials, including three failures.

1. **Failed on host-5.** The driver mistook an older disconnect for the current release. The real PC link dropped 423 ms after the player granted the transfer. The pending indication timed out around ten seconds after the grant. The phone needed Connect. A second test waited for the actual former owner's departure and obtained STALE_CONTROL, followed by a visible Connect action.
2. **Verified on host-6.** Submit the new controller's grant first. Delay the displaced peer's notice and discard it if the old link disappears or ownership changes again. In the repeat, the old peer left 519 ms after the grant. No reply timeout occurred during the following observation and the new owner read state successfully. Ten successful switches came from Player and Setup, five on each. One additional Windows scan failed before opening GATT.
3. **Verified on host-7 / pixel-6.** Switching from Library and Queue left the phone on the chosen destination, with approval observed 312 and 281 ms after tapping respectively. Cancel on Library left the PC in control. A stale Queue proposal showed a retry action. A second approved link without control received AUTHORIZATION_DENIED for a protected read. An idle proposal expired after 60.059 seconds from the second connection and showed handoff guidance. An earlier scan in this series failed before GATT. The timeout is distinct from a phone waiting for first approval.

These checks exercise a real second controller. Physical Android-to-iPhone and iPhone-to-Android transfers remain untested.

## Background duration and wake evidence

### Current pair with the phone locked and player window closed

**Verified background interval, host-22 / pixel-16.** With Remote behind Home and the Pixel locked, 64 samples spanned 1,890.312 seconds. All showed one connection on the registered Companion server, both foreground services, unchanged process IDs and no Companion window. The phone display stayed off with the same wake and sleep times. No phone write, recovery or player connection change was logged during the interval. Returning to Remote issued one GET_STATE on the existing link. Apple Music stayed paused at 207,329 ms and Mango at 128,481 ms. The headset level remained 33.

**Failed player sleep, separate observation.** Only 1 of the 64 DX340 display samples read OFF. Power history showed a USB wake (`WAKE_REASON_PLUGGED_IN`, `PLUGGED:false`) 6.865 s after sleep. No new sleep action was used to simulate a 30-minute wake-and-play result. A fresh [unplugged observation](../unplugged-observation.md) remains necessary.

**Incomplete first attempt.** The recorder stopped after 32 good samples spanning 929.906 seconds because Android omitted the display state on the next reading. The link remained present and the return submitted a single GET_STATE. A USB wake at 64.482 s separately failed player sleep. The second recorder allowed bounded retries for unreadable samples. No further readings required a retry.

### Phone asleep and player left in the background

**Verified phone sleep and service observation, failed player sleep.** In `pocket-hold15-b` (host-15 / pixel-11), the first and last of 64 samples were 1,889.938 seconds apart. The phone reported Dozing, lock screen showing and display OFF in every sample. The last wake and sleep timestamps remained unchanged. Both service processes stayed present with foreground markers, the Companion window remained closed, and no app-level command or reconnect appeared during the interval. Returning to Remote produced one GET_STATE. Both sources stayed paused at the same observed positions and the headset remained at 33.

The player displayed OFF in two of 64 samples. At 53.605 seconds the system logged `WAKE_REASON_PLUGGED_IN` with `PLUGGED:false`. The player remained on for the later samples. The phone slept throughout the observed interval, but the player did not. A new sleep command at the end would not count as 30-minute resume evidence. The first recording attempt failed because Android omitted the foreground activity line in sleep. Its three failed reads are retained. The corrected recorder checked the activity service sleep flag and phone power state.

### Earlier USB observations

**Verified background service observations, failed uninterrupted sleep.** Companion's activity had finished and the Pixel was on Home. The driver sampled both PIDs and foreground markers, the foreground task, actual internal display panel and power timestamps every 30 seconds. Public playback positions and volume were compared at the boundaries. App-level events were checked over the interval. A sample cannot establish continuous radio availability between observations.

| Case | Observed seconds | Samples | Display off | First USB wake | Result |
| --- | ---: | ---: | ---: | ---: | --- |
| hold-3A | 30.891 | 2 | 1 | 0.905 s | Strict check stopped at first failed sample |
| hold-3B | 1,890.922 | 64 | 1 | 10.756 s | Background only |
| hold-4A | 1,890.891 | 64 | 2 | 30.819 s | Background only |
| hold-7A | 1,890.766 | 64 | 3 | 61.639 s | Background only |
| hold-12A | 1,890.953 | 64 | 1 | 23.709 s | Background only |

In all four full observations, both PIDs stayed constant, both foreground services remained present at every sample, the phone app stayed out of view, there were no logged app-level commands or reconnects, and each return sent one GET_STATE. Both players remained paused at the same positions, volume 33. Each power log included `WAKE_REASON_PLUGGED_IN` with `PLUGGED:false`. Do not count these as 30 continuous minutes of display sleep, an unplugged result, a locked-phone playback trial or a battery measurement. Retain the [earlier unplugged recorder outcome](2026-11-01-device-switch.md). A new unplugged observation needs a real power removal and a new recorder manifest.

## Recovery from several failures in succession

Companion **host-8** (`bc9d2afb`, source `656703e`) replaced host-7 with no Companion activity open. The new player process logged package-update recovery. The saved Pixel was authorized 3,657 ms after that marker. There was no new approval prompt. The same phone package, controller set and settings were preserved.

**Verified, four real Bluetooth recoveries after debug-injected missing indication completions.** On an idle approved connection, each cycle deliberately suppressed one successful Android completion for a fresh GET_STATE. The same host process and epoch survived each transport teardown. The rolling limiter counts actual restarts. The late attempt receives only the remaining time until a free slot. A callback delayed by system sleep cannot renew its own retry budget.

| Cycle | Suppression to reply deadline | Planned retry delay | Deadline to advertising | Deadline to approval | Player interaction |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 9,920 ms | 500 ms | 696 ms | 6,646 ms | None |
| 2 | 10,017 ms | 500 ms | 711 ms | 8,608 ms | None |
| 3 | 9,895 ms | 11,273 ms | 11,429 ms | 15,080 ms | None |
| 4 | 9,808 ms | 500 ms after reopening | 4,724 ms | 7,049 ms | Launched Companion once |

On the third timeout the host notification read **Restoring phone control**. The phone showed the last track as offline with Cancel available. On the fourth timeout the notification asked to reopen Companion, and no automatic recovery was scheduled before the launch. The phone was approved 5.328 seconds after starting that launch, without tapping Restart, granting access or changing phone settings. The driver then refreshed state once. The complete phone write list was four groups of GET_STATE, HELLO, AUTHORIZE followed by one deliberate GET_STATE. No action or pairing window was replayed. This is a controlled extension of the [original budget test](2026-11-01-recovery-budget.md). No naturally occurring vendor fault is inferred.

## Returning to the same Android player

**Verified, nearby physical BLE with USB observation.** All installs listed here retained the three approved controllers. The player window stayed closed throughout replacement. Controller traffic contained only HELLO and AUTHORIZE. The host intervals below begin at the player's package-update recovery log and end at its controller authorization log. The operating system's installation time is excluded.

| Host update | Pixel | Time to authorization | Service change notifications | GATT retirements |
| --- | --- | ---: | ---: | ---: |
| host-8 | pixel-6 | 3,657 ms | 1 | 2 |
| host-9 | pixel-7 | 13,460 ms | 1 | 2 |
| host-10 | pixel-7 | 17,695 ms | 1 | 2 |
| host-11 | pixel-7 | 1,388 ms | 1 | 2 |
| host-12 | pixel-8 | 500 ms | 2 | 0 |
| host-13 | pixel-9 | 634 ms | 2 | 0 |
| host-14 | pixel-9 | 722 ms | 2 | 0 |
| host-15 | pixel-11 | 622 ms | 2 | 0 |
| host-16 | pixel-11 | 633 ms | 2 | 0 |

Earlier Android builds could tear down the connection when a successful discovery found the Companion service temporarily absent. Since `340a626`, a previously authorized and still bonded link can wait briefly for the replacement service. Old handles, pending writes and authority retire immediately. Discovery remains serialized. A new service-change signal supersedes a timer. Two additional probes at most, with delays of 650 and 1,300 ms, share a three-second allowance and the original connection deadline. A first connection, actual discovery error, missing characteristic, approval request or disconnection cannot reuse that allowance. In the last five updates above, the phone logged two waits for the missing service and resumed on the existing link with fresh authorization. The duration varies. No range or iPhone latency result follows from these trials.

**Verified process recovery.** Only the running debug Companion process was ended, with the saved preference still enabled. The phone stayed connected or recovered through the saved-player path. Each trial required a new PID and epoch, no window, HELLO and AUTHORIZE before the separate GET_STATE and unchanged paused positions. This exercises Android's service restart path. It does not emulate a user force-stop.

| Pair | Service observed | Approval observed | Display at approval | Result |
| --- | ---: | ---: | --- | --- |
| host-8 / pixel-6 | 2,172 ms | 3,281 ms | Off | Saved-link reconnect |
| host-11 / pixel-8 | 2,078 ms | 2,500 ms | Off | No GATT retirement. Display later woke |
| host-14 / pixel-10 | 2,140 ms | 2,562 ms | Off | No GATT retirement. Display off at final check |
| host-15 / pixel-11 | 2,078 ms | 2,500 ms | Off | No GATT retirement. Display later woke |

**Verified repeated timeout recovery, host-12 / pixel-8.** Four separate suppressions of one indication completion each yielded deadline-to-approval intervals of 963, 893, 32,185 and 7,795 ms. The third waited 24,507 ms for the next available retry slot. The fourth needed one Companion launch. The controller wrote just the four test reads, four fresh HELLO/AUTHORIZE pairs and one final deliberate read. The long interval is retained as a limitation. The exact cycle results for both versions are in the JSON.

**Fresh phone launch.** With the display sampled off before, at launch and after, authorization was observed after 766 ms on host-8 / pixel-6, 765 ms on host-12 / pixel-8, and 750 ms on host-14 / pixel-10. All used a new phone process and only HELLO, AUTHORIZE. The earlier 781 ms and 1,047 ms launches had the screen on at launch and are excluded from the screen-off results. No player action was needed.

**Observed playback on the headset route.** The Pixel sent one Play and one Pause while Companion was closed. Mango reported playing at speed 1 and returned paused at a later position. Apple Music stayed paused. The level was 33 throughout. With every display sample off, Bridge 1 advanced from 126,952 to 133,417 ms on host-8 / pixel-6, and Mosaic advanced from 9,995 to 16,121 ms on host-12 / pixel-8 and 21,920 to 27,888 ms on host-14 / pixel-10. The first host-14 attempt reached 21,920 ms but a USB power wake invalidated its dark-screen assertion. No hearing or audio-quality assessment was performed.

## Back on the player and silence on the link

**Failed then verified on physical Back.** The activity-level Back opt-in in host-13 produced a platform warning that the app had no callback enabled. The Android Back key and the onscreen navigation triangle both sent the launcher task to the background with one activity. A fresh phone read still worked. The explicit **Keep running in background** button finished the window correctly.

In host-14 (`2c180746`, logic at `b893591`) the opt-in is on the application. The Back callback exists while approved control can run without intervention. Older firmware events use the same close action. In a connected session, both Back paths and the explicit button each left zero Companion activities, an empty task record and the original service PID. Each phone refresh sent just GET_STATE. With the phone intentionally disconnected, Back on **Ready to connect** also finished the player window without stopping its service. Returning to the phone sent nothing. Tapping **Connect to DX340** then led to authorization in 2,422 ms with the same approvals. The distinction between normal [Back navigation](https://developer.android.com/guide/navigation/custom-back/predictive-back-gesture) and [Android stopping an app](https://developer.android.com/develop/background-work/services/fgs/handle-user-stopping) matters on this player.

**Verified injection, failed previous recovery.** With both sources paused, a debug-only probe omitted a single GET_STATE after its request write on an approved idle link. There was no forced radio disconnect, source command or host restart. This arm is limited to the selected source, current epoch and link, expires after 20 seconds and leaves the ledger intact. The release implementation cannot arm or drop the read. Pixel-9 stayed in the connected state and showed the timeout warning even after the later manual refresh.

**Verified new recovery, host-14 / pixel-10.** After a 12-second unanswered state check the phone uses the bounded saved-link procedure only when the final write was acknowledged, the controller is still approved and there is no other pending work or current-host traffic. A current state push makes reconnection unnecessary. There is no periodic probe. Repeated refresh taps share the outstanding check. A post-action observation has its own read. The [protocol examples](../../protocol/fixtures/player-state-check.json) also cover a superseded check, late completion, cancellation, missing acknowledgement and other pending operations.

| Test | Time through approval observation | Phone writes before a separate manual read |
| --- | ---: | --- |
| One Refresh | 13,219 ms | GET_STATE, HELLO, AUTHORIZE |
| Four quick Refresh taps | 13,203 ms | GET_STATE, HELLO, AUTHORIZE |
| Resume from Home | 13,234 ms | GET_STATE, HELLO, AUTHORIZE |
| Disconnect after sending the read | Stayed off | GET_STATE only |

In the first three completed cases, another deliberate GET_STATE succeeded. The same phone/host processes and host epoch were observed. The player window stayed closed. Paused positions, headset route, level 33 and saved settings were unchanged. An earlier four-tap repeat lost its ADB connection during the final observation. The saved logs show one state request, reauthorization and another read. The incomplete record is excluded from timing. No repeated source action can be inferred from a silent read, and a device that never acknowledges the request has a separate write timeout.

## Daily use with host-15 and pixel-11

**Verified, host-15 and pixel-11.** These are the in-place development builds `f19850ff…` and `9cba6223…`. The host update with the player window closed logged package recovery, followed 622 ms later by controller authorization. The same three approvals, source settings and access configuration were present. An earlier phone update with host-14 was tested separately.

- **Home and Back.** On host-14 Home left a live launcher activity. Back finished it. On host-15, leaving the ready screen with either action finished the only activity and marked that task excluded from Recents. The empty task had size zero in both cases. The original service process stayed alive. Each phone refresh sent one GET_STATE. Opening Advanced and then using Home kept that activity available. The dedicated background button also worked. The code uses Android’s [user leave callback](https://developer.android.com/reference/android/app/Activity#onUserLeaveHint()) only on the ready launcher. It leaves a setup flow, open settings, controller review, pending permission result or multi-window session alone.
- **Fresh launch.** With the DX340 display sampled off and no player window, a new phone process was authorized in 1,110 ms. The earlier phone launch with host-14 took 765 ms. Each used only HELLO and AUTHORIZE. With each pair, a subsequent Play and Pause on Starting advanced the final paused position from 9,515 to 15,160 and then 21,120 ms. Mango reported playing at speed 1 between each pair of actions. All display samples were off. Apple Music stayed paused, with output at 33.
- **Process loss.** Following controlled loss of the running debug process, the player service was observed again at 2,078 ms and the controller was approved at 2,500 ms. The PID and service epoch changed. The player display was off at approval and on at the final observation. Two service-change callbacks did not require retiring the connection. The phone sent HELLO and AUTHORIZE, followed by one deliberate fresh read. There was no source command.
- **Unanswered read.** Suppressing the single resume read in the debug Companion led to approval at 13,234 ms. The activity stayed closed and the same processes and service epoch were retained. Only GET_STATE, HELLO and AUTHORIZE preceded the verification read. The prior phone could remain apparently connected in this case.
- **Both apps out of view.** With host-14 and pixel-11, the Bluetooth service on either side stayed up during an interruption. The player authorized the phone 7,000 ms after the player radio returned. Only the handshake was sent before opening Remote. One read followed the return to Remote. The player display woke during that trial.

### Turn on Bluetooth or open Remote first

In each completed case below, the previous phone process had stopped, the player service remained enabled, and the Companion window was closed. The DX340 display was off at both phone launch and authorization. Both orders had zero phone writes before the second action. Each recovery wrote HELLO and AUTHORIZE followed by one separate GET_STATE. No approval on the player or music action was needed.

| Test | Advertising observed after player Bluetooth on | Approval observed after the second action |
| --- | ---: | ---: |
| Turn on the player radio, wait for advertising, then launch Remote | 3,156 ms | 1,922 ms after phone launch |
| Open Remote while the radio is off, then turn on the player radio | 3,344 ms | 4,266 ms after radio on |

**Failed instrumentation.** The first radio-first check accepted an older advertising entry. Its cleanup reauthorized the phone, but the timing is excluded. The recorded repeat checks the event in the new time window. Remote's wait is finite. After it expires, return to the phone app or choose Connect.

### Reconnect while music is playing

**Verified short interruption.** With host-15 and pixel-11 the phone started Mango’s Starting, went to sleep and remained on the lock screen during a brief interruption of the player’s Bluetooth. The Companion window was closed. The player advertised after 6,250 ms and the phone was authorized 7,641 ms after the radio returned. Both displays sampled off before the interruption, while Bluetooth was off and on reconnection. The player display woke by the final visible check. The same running services remained available.

Mango reported the intended title, playing at speed 1 at all five intervening samples. The paused position advanced from 21,120 to 59,089 ms. Apple Music stayed paused at 186,783 ms. The headset route and level 33 were unchanged. The full phone sequence was SET_PLAYING, HELLO, AUTHORIZE, GET_STATE, SET_PLAYING. The two handshake writes occurred before the phone woke. There was no replay of Play, no volume command and no evidence of a source switch. This does not measure audio gaps. The first preflight stopped before sending Play because it found the launcher instead of Remote.

## Library selection and playback

### Mango native index and optional local folders

Mango Player 4.1.37 remained the playback engine throughout. The native service and the optional screen-assisted file browser use different routes. Each assisted selection below required an awake, unlocked player. A title or a returned request alone cannot prove that audio started.

| Case | Result | Observations |
| --- | --- | --- |
| host-8 / pixel-6, native AAA Starting 1 | Failed | One PLAY_ITEM and one Mango play callback led to 33 native prepare errors. The old indexed path was unavailable. Mango ended stopped on Ending, row 33. The phone did not send 33 play commands. |
| host-8 / pixel-6, local 2015 folder | Verified | Selecting `01. Starting.flac` in the actual folder reached playing, then paused at 11,756 ms. |
| host-8 / pixel-6, native SUNSHINE 3 | Playback verified, display-off test failed | One selection reached the expected Mango track. The final paused position was 12,876 ms. The player screen had woken by the match. |
| host-9 / pixel-7, duplicate Starting | Failed | The first entry failed to prepare. Mango advanced to the identically named second entry. A title-only check incorrectly accepted the selection. The device paused at 9,835 ms. |
| host-9 / pixel-7, FANTASTIC OVER, LEAP of Faith 2 | Failed selection, verified recovery UI | One callback, 28 prepare errors, then Mango stopped on Starting. The phone showed **Open local folders** without moving the rows. That action reached the storage choices. Selecting the actual file played LEAP of Faith, then paused at 9,835 ms. The folder page failed to renew. |
| host-10, first / second duplicate | Failed first entry, verified detection and valid entry | The first request had one native prepare error and an automatic move to a different same-title row. The phone warned that Mango had not confirmed the track. Selecting the actual second entry gave one callback, zero errors, a fresh state read and Pause at 9,995 ms. |
| host-10, local folders | Verified playback, failed one renewal | Four observed plays included switching from Starting to OPENING VTR while playing. The opening page expired after one incomplete observation. The phone could browse afresh. |

A native duplicate now also needs the matching active queue entry when its identity is available. The phone does not silently select another item or change playback engines. The optional folder adapter rechecks an incomplete tree within the same window and a bounded observation interval. Two matching snapshots can renew the displayed actions. A stale, inconsistent or expired page must be read again. Renewing the page does not reissue Play.

### Repeating the reported change of album

The Pixel opened the AAA 2016 folder and selected Starting, then moved to 2017 WAY OF GLORY and selected its first song, OPENING VTR, during playback. The follow-up series selected MAGIC, OPENING VTR and Mosaic. Two later series also included a fast first / second / first tap on WAY OF GLORY and then the 2016 folder. The two rapid requests played OPENING VTR and Starting respectively. For each expected selection the phone and Mango state were checked, including the actual source screen. Each group ended with an explicit Pause.

| Pair | Selections | Page renewals | Position at each final Pause | Rapid tap spans |
| --- | ---: | ---: | --- | --- |
| host-11 / pixel-7 | 5 | 5 | 10,795 and 9,995 ms | Not run |
| host-14 / pixel-10 | 7 | 7 | 10,475, 10,635 and 9,995 ms | 422 and 407 ms |
| host-14 / pixel-11 | 7 | 7 | 10,315, 10,315 and 9,515 ms | 437 and 438 ms |

**Verified across 19 repeated selections.** The top two or three rows had identical bounds at all three sampled points per selection. The tap centers were at y = 1,206, 1,397 and 1,589 px in portrait. Every completed renewal used two reads. Each rapid three-tap sequence produced one PLAY_ITEM for the first row. At the match, settled state and source screen, Mango reported the intended title and playback at speed 1. The other player stayed paused, headset volume stayed 33 and the connection logs showed no recovery during these groups. This is repeated coverage of the named tracks, not 19 different files or proof that every library or playlist works.

On pixel-10 two pending status messages could crowd out the guidance. Pixel-11 uses one status and a temporary hourglass beside only the selected track. The status clears after the result. A stale native index remains a source limitation. No library rescan, deletion or storage change was made.

### Apple Music and storage

**Verified destination, unverified collection integrity.** Apple Music's own Downloads settings showed **SD Card** selected and 260 GB free. The destination was left untouched. The screens are retained locally as `apple7-destination` and `apple7-checked`. The free-space label provides no evidence about the count of intact downloaded tracks.

**Verified ordinary playback, host-16 / pixel-11.** With Mango paused, the phone selected Apple Music 7.0.3 and played and paused Sayuri’s “Moon & Bouquet” twice. On the first run the player showed the pause control while the time advanced from 3:08 to 3:13, then the paused screen at 3:18. The paired paused positions advanced from 186,783 to 198,519 ms. The second run had the display off at each sample and ended paused at 207,329 ms. Each sequence reported paused, playing, playing, paused. The phone returned to Mango. The log contained two source selections and four SET_PLAYING commands. Mango remained paused at 64,720 ms and the headset level stayed 33. The player window was closed at the end. This covers ordinary controls for the current track. Audibility and offline downloaded-song selection were not tested.

**Blocked assisted browsing.** This player now runs Apple Music 7.0.3 (1626). The previous adapter was checked on 6.5.3 (1599). The saved Apple browsing preference was on, but its separate Accessibility access was absent at inventory. No new grant was made. The Companion identifies the version mismatch first. The initial shared phone Library could clip that reason. On pixel-11 the Apple Music page states why browsing is unavailable and offers **Back to Player**, which returned to the paused track and standard controls. This check issued no playback action. Prior offline downloads evidence belongs to its original builds. A compatible adapter and new offline, outside-queue selections are still required on this version.

## Build and screen checks

**Windows.** With the Android SDK, JBR 21.0.7, Flutter 3.41.4 and Dart 3.11.1, used the existing external Android development identity. The archived host-22 and pixel-16 packages match the installed copies. The release-mode Flutter app is development signed. No app was uploaded to a store.

| Command | Result |
| --- | --- |
| `./scripts/build-android.ps1` | Verified debug packages, instrumentation APK, lint and 362 JVM tests. Counts are 112 protocol, seven library cache, seven controller, 163 source and 73 Companion. No errors. Lint warnings remain, 37 host, six native Android reference and one probe. |
| From `android/`, `./gradlew.bat --no-daemon :host-app:testReleaseUnitTest :host-app:assembleRelease :host-app:lintRelease` | Verified 57 release unit tests, release build and lint. Zero errors, 35 warnings. This variant was not installed. |
| From `android/`, `./gradlew.bat --no-daemon :core-protocol:test :controller-core:testDebugUnitTest :remote-app:assembleDebug :remote-app:lintDebug :core-ble:lintDebug` | Android phone recovery and timing tests passed. These overlap the JVM count. Bluetooth module lint reported zero warnings or errors. |
| `./scripts/build-phone.ps1` | Verified dependency lock, no analyzer issues, 150 passing Flutter tests, Android release-mode APK and lint. Zero lint errors, five warnings. |
| `python -m unittest discover -s scripts -p 'test_*.py'` | 94 passed. The separate discovery root below has its own count. |
| `python -m unittest discover -s scripts/tests -p 'test_*.py'` | 92 passed, including 31 cases for the launcher check, plus the phone observer and timestamp cases. |
| `python scripts/verify-saved-player-return.py --phone PHONE_SERIAL --player PLAYER_SERIAL --rounds 10` | 20 live returns each on host-19 and host-22 with pixel-15 and host-22 with pixel-16, plus one host-22 round with `--idle-seconds 60`. Source positions and route stayed unchanged. See [launcher check](#repeatable-launcher-check). |
| `./scripts/test-android-display-state.ps1` | Eleven panel cases plus sleep timestamp and independent source-state tests passed. The new state parser also read both paused sources in 91 of 91 archived snapshots. |

**Latest combined check.** From `android/` at `1be2731`, the following passed with 426 Gradle tasks, 67 executed and 359 up to date. The debug and JVM reports total 363 tests (113 protocol, seven cache, seven controller, 163 source, 73 Companion), plus 57 Companion release tests. Lint had no errors. The warning counts in the table still apply.

```powershell
.\gradlew.bat --no-daemon :core-protocol:test :controller-core:testDebugUnitTest :library-cache:test :source-adapters:testDebugUnitTest :host-app:testDebugUnitTest :host-app:testReleaseUnitTest :host-app:lintDebug :host-app:lintRelease :remote-app:lintDebug :core-ble:lintDebug :ui-probe-app:lintDebug :host-app:assembleDebug :host-app:assembleDebugAndroidTest :host-app:assembleRelease :remote-app:assembleDebug :ui-probe-app:assembleDebug
```

The combined build produced an additional Companion APK (`72b917d9…`). The updated phone Bluetooth classes in shared Android libraries changed two DEX files. This APK was not installed. The retained `artifacts/dx340-companion-0.1.0-debug.apk` and installed host-22 still match (`7d62a40d…`).

The launch check now observes one extra wait only for a visible Remote with the same process, service and complete recovery history. A missing or shortened final history or a new recovery after the handshake begins fails the check. The archived phone trace from the cold two-minute interruption reproduced all five recovery steps up to VISIBLE_WAIT before the deliberate read. This was an offline parser check. The live timing target remains ten seconds. A separate on-device check at `175a9b0` passed on the installed pair after the hold. A fresh launch reached authorization in 1,156 ms and a return from Home submitted GET_STATE in 422 ms. Neither needed a retry. Both apps reported connected, the Companion window was closed and the approval set and configuration still matched the baseline.

An intermediate Companion build stopped at GestureBackNavigation lint. The app uses the platform callback on modern Android and a scoped legacy fallback. The test on both physical Back controls is above. Intermediate shared UI checks also caught stale pending-selection state. The final counts refer to the corrected builds. The build logs retain Gradle deprecation warnings.

**Observation changes.** The PowerShell observer now rejects a changed or unverifiable wake/sleep timestamp pair when strict sleep is requested, even if the panel is OFF at both samples. A missing media state cannot borrow another session's state. The separate phone-only observer supports `--require-sleep`. Both measure the requested interval from the first completed sample. Their unit checks and historical data replay are separate from the live Bluetooth trials.

### iPhone without the App Store

**Verified build and transfer, physical iPhone not tested.** A hosted Mac ran macOS 26.7.3 and Xcode 26.6. Windows retrieved the results and verified the separate device package. No Apple signing identities or account credentials went into the build. The personal install routes are [Xcode on Mac or a local signer on Windows](../iphone-without-app-store.md). Use the same account, team and resulting identifier across updates.

**Current shared phone build, `1be2731`.** [Hosted shared check 49723055996](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723055996) passed analysis and 150 Flutter tests, captured 26 images and verified restoration after the share sheet. The evidence archive SHA-256 was `2a66441f72269c7129a04bfe33d10816e8d0ee2b5c07268bc9c37c3f300ef044`. [Native check 49723055983](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723055983) passed 32 Swift tests including saved-player recovery and captured six screens. [Device build 49723060066](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723060066) supplied the encrypted archive. The unsigned iOS 17+ package at `artifacts/iphone/1be2731bbdf9cc0b1f4f14a5665c8bd1a1e32ccb/DX340Remote-unsigned.ipa` matched the receipt (`0265a192a555265be346ff21f36d7fae123853a27e982a56f3305b1024d578b2`).

**Earlier build results.**

- [Shared iOS run 49679985654](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49679985654), `0432132`, passed analysis and 150 Flutter tests. The iPhone Air simulator on iOS 26.5 produced 26 screenshots, including ordinary launch, isolated sample modes, the native share sheet and the ordinary app after restoration. The shared evidence archive SHA-256 is `6dbd3906dba39ad87cc12776729bc044e7a64e759f64ec117c073e86f90c601c`.
- [Native run 49675958927](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49675958927), `ba7297b`, passed 31 Swift tests and produced six captures. [Shared run 49675958894](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49675958894) at the same source passed 143 Flutter tests. The bridge remained unchanged until the latest saved-player update.
- [Device job 49679989321](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49679989321) returned an encrypted ordinary iPhone package. The locally recovered unsigned IPA matched its receipt, with SHA-256 `8198d654551910cd9a53fb05444f5092ed777524dfafbc04f605a450a3b2e4d0`. It contains the ordinary `lib/main.dart` app, arm64 iPhoneOS, minimum iOS 17, version 0.2.0 (2). It still needs personal signing before it will run. The local path is `artifacts/iphone/0432132f7a5f80dff94192e1207b1533757a2595/DX340Remote-unsigned.ipa`.
- **Earlier failures retained.** 49606995776 failed during screen verification after passing 90 tests. Combined preparation runs 49617035430 and 49624208178 failed in the shared simulator stage and the simulator inventory respectively. Runs 49625060234 and 49648704391 completed. The 45-minute run 49644399793 was cancelled before native export and restoration completed. The revised fixture sequence passed in 49654040886 and later runs. The structured report lists all 31 recorded runs, including nine separately verified unsigned device packages.

The local screen review at `artifacts/connection-20261216/review/index.html` contains 66 screenshots across 22 comparisons. All 134 local image and navigation links were checked. It separates physical Android screens from iPhone simulator screens. The simulated connection states do not establish Core Bluetooth operation. Physical iPhone signing, connection, controller transfer, source playback, background restoration and accessibility still require an actual iPhone. No Watch, different DAP, range, battery or walking acceptance follows from these checks.
