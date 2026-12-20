# Bluetooth output changes, sleep and offline playback

20–21 December 2026, Hong Kong time. [Sanitized observations](2026-12-21-output-recovery.json) · [earlier 118/65 acceptance](2026-12-19-apple-library.md) · [reproduction steps](../phone-reliability-runbook.md).

## What changed on the desk

**A live Bluetooth control connection did not guarantee a usable Mango player.** On the paired Windows audio receiver, disconnecting could take Mango from paused at a real position to stopped at zero while BLE remained connected. On the earlier builds, a skip could then change the title without starting audio playback. The user should be able to recover using the phone with the player display off.

With **Companion 121 / Remote 70**, a fresh **Play next** after the same stop took Mango from *Yell* to *さよならの前に* in the existing 28-song queue. Its position advanced to 4,712 ms before Pause. The previous build stayed at zero on this exact transition. Nothing resumed on its own when the route changed.

**Companion 122 / Remote 71** also lets the phone choose a nonadjacent song from Mango's current queue. After another receiver release, a tap on row 7 started *OVER* from Stopped on row 2. The player display stayed off. A later tap during playback went directly from row 7 to *Mosaic* on row 3.

| Device | Observed configuration |
| --- | --- |
| Player | iBasso DX340, Android 13, `eng.iBasso.20260812.181952`, Companion `org.dx340.remote.host` 0.1.0 (1) |
| Sources | Mango 4.1.37 (240), Apple Music 7.1.0 (1635) English |
| Controller | Pixel 9a, Android 17, `CP3A.261005.005`, Remote `org.dx340.remote.controller` 0.2.0 (2) |
| Audio | Wired headset 34. While paused, Android recalled 50 on the already paired Windows A2DP receiver and returned to 34 on wired. No volume write or playback test through Windows. |
| Storage and access | Apple Music's own selector showed SD Card at baseline. Storage remained mounted. Permission modes and five Companion preference digests were compared. No change to controller grants, music or download destination. |

These are local build labels. Verified the installed 118/65 digests against the [original handoff](2026-12-19-apple-library.md) first. Each application update below had a source change, a matching signing certificate check before in-place install and a readback of the installed package digest. See `apk` and `buildsSha256` in the JSON for the full chain.

| Companion / Remote | Application source | Reason for the update |
| --- | --- | --- |
| 119 / 66 | `39d3562` | Guard a new playback action against an audio output change. Direct Music folders and Playlists on Player. |
| 119 / 67 | `923eda6` | Restore checked playlists, recover an expired Music parent, enlarge available artwork, keep controls in Lyrics. |
| 119 / 68 | `4d23036` | Cancel a held gesture when its track, target or foreground changes. Show read-only volume clearly. |
| 120 / 69 | `ca71cb4` | Verify previous and next Mango queue entries while paused. |
| 121 / 70 | `f692b55` | Apply that check to a stable idle Mango session after a route change. Fix the narrow Restart label seen on the Pixel. |
| 122 / 71 | `40c6aec` | Select a checked Mango queue entry from sleep. Number the rows and discard an obsolete list after selecting from Library. |
| 123 / 72 | `2b084a9` | Reconnect without library probe samples. Show only enabled music apps. Separate output, playback and Bluetooth events in exported reports. |

**Installed Android application source** `2b084a9b8284fa0042e2fcf24c2c402fe465207c`.

* Companion 123 SHA-256 `883fcf3be99061b2f9b39cf5f22f6923a99faba0c66b1a70451286d4049b5c99`
* Remote 72 SHA-256 `a746809e6e1745f826bb6501882b549e85255bf2a4f710725d7199be9ba29613`

## Method and limitations

* Observed playback uses the expected source, title and row when available, public playback state, fresh timestamps, advancing position and phone UI. The other source must stay paused. This evidence does not establish headphone audibility, sound quality or the integrity of every download.
* Offline runs checked Bluetooth on, Wi-Fi off and no default route on either endpoint. The phone had no ready SIM and the mobile-data preference remained enabled. Strict T01 is open. Returned Wi-Fi to its starting state. Windows receiver checks were separate from the subsequent offline phone actions.
* A source selection **from sleep** began with the DX340 display off. A fresh UI-assisted browse, lyric lookup or file selection can wake that display without a touch on the player. **Stayed asleep** requires unchanged wake markers. Reopening verified content and issuing a fresh playback action are measured separately.
* Desk tests used USB power. An unchanged app session, authorization and display markers at the recorded observations are useful evidence. They do not establish the unplugged battery, walk or call results.

## Physical Android results by build

### 123 / 72

The Pixel displayed **Music folders**, **Playlists**, the current cover and the read-only output level. Both music apps were installed. The signed in-place updates returned to the approved connection within 3,078 and 7,531 ms respectively, without a change to the source sessions or DX340 wake markers.

| Trial | Result |
| --- | --- |
| `queue72a` | **Verified** paused *OPENING VTR* → *PARTY IT UP* (5) → *MAGIC* (2). First playing observations took 1,484 and 1,547 ms. Paused at 4,552 and 5,032 ms. Stable positions in the same 28-row queue with the display off. |
| `route72a`, `stopqueue72a` | **Verified** eight observations spanning wired 34, paired Windows receiver 50 and wired 34 again. The phone recorded two output changes, a stopped Mango session and a Restart offer with no new connection event. Tapping row 7 from stopped row 2 started *OVER* offline in 3,343 ms. Paused at 5,352 ms. No wake or playback through Windows. |
| `activequeue72a` | **Verified** playing row 7 → *Mosaic* on row 3 in 1,766 ms. Paused at 5,513 ms. No wake, queued replay, row movement or change to Apple Music. |
| `bg72a` | **Verified** the backgrounded Pixel recovered from a phone Bluetooth interruption after 8,266 ms. Only HELLO and AUTHORIZE before the return to Remote, then a single GET_STATE. Same processes and paused sessions, no player wake. |
| `launch72a` | **Verified** offline 10/10 first-attempt cold authorizations (median 1,437.5 ms, maximum 1,796) and 10/10 first-attempt foreground state submissions (median 422 ms, maximum 453). Verified controls separately. Unchanged paused tracks and display wake markers. |
| `playlist72a` | **Failed** to reuse Favourite Songs after Shuffle. A single tap played *Birthday Song* outside the prior queue. Seven songs in order 1, 4, 2, 6, 5, 3, 7. The source screenshot showed **No Songs Added** during playback. Companion reported `renewal=unavailable`, Remote showed **List changed** and disabled both actions. Paused at 9,121 ms. **Play from start was never sent.** A later read after waking the unsecured player exposed six rows again. No new BLE connection event. |
| `d21music72` | **Verified** 20/20 offline files on Mango across four Music folders, 17 FLAC and three WAV. The phone started each from a sleeping player, with 20 play requests and 20 confirmed pauses. Paused at 6,153–6,793 ms. Every row stayed in place. No change to the Apple session or new connection event. |
| `d21mx72` | **Verified** 20/20 offline Apple Music song taps from sleep, seven outside the full immediately preceding queue. Every row remained enabled and in place. Paused at 4,311–7,105 ms. All 96 requests completed, including 36 library reads, 20 selections, 20 state reads and 20 pauses. No new connection event. This run exercised individual songs, separate from the playlist button failure. |

Review the selection records with `python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-21-output-recovery.json --builds 123 72`. Play request p95 (write / reply) was 250 / 5,722 ms for Apple Music and 167 / 8,511 ms for Mango. These times exclude preceding browse requests and do not measure audible output.

### 122 / 71

Mango still does not advertise Android's general skip-to-queue-item action. The [optional command](../../protocol/specification.md#play-a-checked-mango-queue-row) uses verified public Mango media IDs on the measured version. The host rebuilds and compares the queue revision before dispatch, then checks the requested ordinal, track and playing state. Legacy clients keep their [read-only behavior](2026-10-31-read-only-queue.md). Choose a file through Music folders when its exact path matters.

| Trial | Result |
| --- | --- |
| `qopen71` | **Verified** the first visit to Queue read 28 items in one request (408 ms). The first eight numbered songs fit on the Pixel above the playback bar. |
| `queue71a`, `queue71b` | **Interrupted** before a playback tap. The script first expected Queue after exporting a report, which returned to Player. Then it compared a two-line accessibility label with a single line. No playback write. |
| `queue71c` | **Verified** offline from paused row 1. One tap each on *PARTY IT UP* (5) and then *MAGIC* (2) reached the expected song at 2,157 and 1,625 ms. Paused at 5,192 and 4,872 ms. Same 28 rows, stable tap positions, no DX340 wake. |
| `route71a`, `stopqueue71a` | **Verified** three output revisions across seven observations. Windows receiver release took paused *MAGIC* to Stopped at zero. After wired return, one fresh offline tap on row 7 played *OVER* at 3,203 ms and paused at 5,192 ms. Unchanged queue, other song, BLE session and wake markers. |
| `activequeue71a` | **Verified** offline from playing *OVER*. A tap on row 3 reached *Mosaic* after 1,812 ms. Paused at 5,513 ms. Stable row, same 28 entries, no other playback change or wake. |
| `bg71a` | **Verified** offline with Remote behind Home. After the DX340 radio returned, one authorization was observed at 8,532 ms. HELLO and AUTHORIZE before return, only GET_STATE on foreground. Both sources stayed paused. No player wake or process change. |
| `launch71a` | **Verified** offline first-attempt cold authorization 10/10 (median 1,367.5 ms, maximum 1,813), foreground returns 10/10 (median 406 ms, maximum 438). Measured to the authorization event or first GET_STATE submission. Controls checked separately. Both tracks stayed paused and the DX340 stayed asleep. |
| `controls71M` | **Interrupted** before setup Play. The test expected Next in a paused state where the new control is Play next song. No control sent. Updated the preflight for this idle Mango state alone. |
| `controls71Mb` | **Verified** 100/100 offline controls in one run. Twenty Next actions from playing, 40 Pause and 40 Play. Write / reply / observation p95 was 98 / 593 / 516 ms. No recorded reconnect, changed wake marker or other-source movement. |
| `playlist71a` | **Verified** offline. Shuffle started *谁 (Live)* outside the previous queue, in order 6, 1, 3, 7, 2, 4, 5. Play from start restored the entire list from *Birthday Song*. Each advanced before Pause (9,634 and 9,796 ms). |
| `hold71a` | **Verified** 62/62 observations over 1,829.453 seconds on USB. Both screens asleep, Companion window closed, Pixel behind Home, no recorded command, disconnect, process or wake change. The same album row returned at the same bounds after only GET_STATE. One new tap played *Zero* outside the preceding seven-song queue. Apple Music published 21 entries. Paused at 9,509 ms. Selection woke the player. |
| `lyrics71a` | **Verified** one GET_LYRICS in 4,017 ms with playback unchanged. The screen woke for the read. After the screen slept again, Play and Pause in the sheet advanced *Zero* from 9,752 to 15,949 ms. No new wake or other-source movement. No lyrics text was saved in this record. |
| `controls71A` | **Verified** 100/100 offline controls from *Zero*, 20 distinct Next, 40 Pause and 40 Play. The p95 write / reply / observation times were 113 / 476 / 532 ms. The final report evicted 17 older requests. Its overlap with the initial report still covered the full run. No link change, wake or Mango movement. |
| `folder71a` | **Verified** the Music folders shortcut switched from Apple Music to Mango. Browsing Music → AAA → WAY OF GLORY did not wake the player. Selecting `01. OPENING VTR.flac` woke Mango, with the expected playing state observed after 10,453 ms and Pause at 8,290 ms. Same row bounds throughout. Apple Music stayed paused. |

### 121 / 70

| Trial | Result |
| --- | --- |
| `adj70a` | **Interrupted** before any tap. PC ADB failed the window read during the pre-action screen check. Zero commands, both sources paused. |
| `adj70b` | **Verified** single Play previous from paused row 23 to *Yell* at 22. Observed at 1,546 ms, paused at 4,552 ms. Same queue, unchanged DX340 wake markers. |
| `route70a` + `stopstep70a` | **Verified** eight route observations, three output revisions, connected BLE, Mango paused → stopped, Apple unchanged. After wired return one Play next reached row 23 at 2,734 ms. Only that command and Pause were sent. Same button positions, DX340 stayed asleep. The Pixel showed Restart on one line. |
| `route70b` + `stopstep70b` | **Verified** a second eight-sample cycle reproduced the stop on row 23. A fresh Play previous reached *Yell* at 22 in 3,312 ms and paused at 5,993 ms. No automatic resumption, no link change or DX340 wake. |
| `bg70a` | **Verified** offline with Remote behind Home and both sources paused. After player Bluetooth was restored, one authorization was observed at 9,703 ms. Only HELLO and AUTHORIZE before return, then one GET_STATE. Same processes and sessions, DX340 still asleep. |
| `launch70a` | **Verified** 10/10 first-attempt offline cold authorizations (median 1,711 ms, maximum 2,094) and 10/10 foreground returns (median 390.5 ms, maximum 438). Timing ends at the observed authorization or submitted GET_STATE. Controls checked separately. DX340 stayed asleep. |
| `playlist70a` | **Verified** offline from Player → Playlists → Favourite Songs. Shuffle produced the original ordinals 1, 7, 3, 4, 6, 2, 5. Play from start restored 1 through 7. Both started *Birthday Song*. Observed both starts and subsequent advancement, paused at 9,447 and 9,816 ms. The entire queue distinguishes the two outcomes. |
| `hold70a` | **Verified** an open Apple Music album remained available after 62/62 samples over 1,830.094 seconds. Both displays asleep on USB, Remote behind Home, no control writes or link changes during the interval. One GET_STATE on return. A new tap on *Zero* outside the previous seven songs replaced that queue with 21 entries. Playback advanced to 9,872 ms. |
| `lyrics70a` | **Verified** one offline Lyrics request with no automatic playback. The assisted read woke the player. With the screen back off, Play and Pause in the sheet advanced *Zero* from 10,100 to 16,211 ms without another wake. No lyric text retained in the report. |
| `folder70a` | **Verified** offline from Player → Music folders. Opened AAA and WAY OF GLORY with the DX340 still asleep. The fresh selection of `01. OPENING VTR.flac` woke the display, played *OPENING VTR* in Mango and reached 8,464 ms. Stable row bounds during playback and after Pause. |

### 120 / 69

* **Verified** `adj69a` from pause. *Yell* → *Calling* → *One Night Animal* → *Calling* → *Yell*, rows 22 → 21 → 20 → 21 → 22. Each fresh tap selected exactly one song. The queue was preserved, the side buttons held their positions and the player stayed asleep. `bg69a` authorized in the background 8,672 ms after restoring the player radio.
* **Verified** `route69a` / `recover69a`. Connecting and releasing the idle Windows receiver stopped Mango. A deliberate Restart played *Yell* through the wired output, paused at 5,513 ms.
* **Failed** `route69b` / `stopskip69a`. The same idle route change stopped Mango again. Plain Next from stopped moved from *Yell* to row 23, but state stayed buffering at zero after more than 15 seconds. A separate fresh Restart in `repair69a` recovered that song, paused at 4,392 ms. This failure drove 121/70.

### 119 / 68

* **Verified** `vol68` read-only details returned without a command or wake. `bg68a` was **interrupted** after authorization by a Windows ADB timeout. A fresh `bg68b` authorized in 9,172 ms before the phone returned. `launch68a` had 5/5 first-attempt cold launches (median 1,704 ms) and 5/5 foreground returns (406 ms).
* **Verified** `controls68M` and `controls68A` each ran 100 ordinary offline controls. Mango write / reply / observation p95 was 102 / 463 / 500 ms. Apple Music was 97 / 471 / 672 ms. One early Apple title came with the previous timestamp. The analysis used the later fresh receipt at 4,922 ms as an upper bound. All ordinary Next taps started while playing.
* **Failed** separate paused tests. `prev68a` restarted *Calling* at row 21 instead of going back to *One Night Animal*. `prev68b` moved to *Yell* but stayed buffering at zero. **Verified** a new Restart in `stall68a` recovered *Yell* and reached 5,192 ms. These failures drove the explicit opt-in neighboring-song operation.
* **Verified** `playlist68a` shuffled to *Mabataki* and restored all seven entries in order from *Birthday Song*. `album68a` played *Zero*, absent from that seven-song queue, and produced a 21-song queue. `lyrics68a` returned Lyrics in 4,064 ms. After the screen slept, in-sheet Play and Pause advanced from 9,752 to 15,688 ms.

### 119 / 67

* **Verified** `art67` enlarged the available artwork and returned with no write or wake. `return67a` reopened Playlists with no write or wake. Explicit refresh made two browse requests. `folder67a` started the local WAV *白日夢* from sleep and reached 7,781 ms. `playlist67a` shuffled to *Fleeting Girl* then restored *Birthday Song* and the ordered list. `album67a` played *Zero* outside the prior queue. `lyrics67a` read Lyrics in 4,616 ms. In-sheet controls advanced playback from 9,839 to 15,775 ms with the DX340 asleep. No lyrics text is included.
* **Verified** `bg67a` authorized behind Home in 9,781 ms. `launch67a` cold 5/5 (median 1,734 ms), warm 5/5 (375 ms). `hold67a` kept the open Music folder through 62/62 samples over 1,830.14 seconds. Both screens slept on USB. Only a state read on return. The same row then played *OPENING VTR* on a fresh tap and reached 7,593 ms.

### 119 / 66

* **Failed** `winaudio119a` strict unchanged-session check. Releasing A2DP stopped Mango and reset *SHOUT & SHAKE* from 6,895 ms to zero. **Verified** `winaudio119b` independently recorded three output revisions and a stable control link. `restart119` restarted *CALL* after wired return and reached 5,352 ms without waking the player.
* **Inconclusive** `folder119a` had a new ID with the old title. Cleanup paused before sustained playback was established. **Verified** `folder119b` selected *SHOUT & SHAKE* from a local FLAC and reached 8,464 ms. `playlist119a` shuffled to *Sanketsu-girl*, then the list expired around a UI dump. The second action was **not tested** in that run. Fresh `playlist119b` shuffled to *Mabataki* then restored *Birthday Song* in order.
* **Verified** `bg119a` background authorization in 9,969 ms. **Interrupted** `hold119a` ADB preflight. **Verified** fresh `hold119b` with an open Apple Music album, 62/62 samples over 1,829.984 seconds on USB, both displays asleep. Only GET_STATE on return. A fresh tap then played *Zero* outside the previous seven-song queue. Mango stayed paused.

## Local checks

These are local builds and automated tests. See [the build commands](../continue-with-another-ai.md) for setup. Each phone build used the locked offline dependencies, Flutter analysis, tests, release APK build and release lint. The Android suite included the host, reference controller and probe builds, host test APK, debug lint, and the protocol, controller, cache, adapter and host unit tests.

| Companion / Remote | Android unit tests on a new native build | Flutter tests |
| --- | ---: | ---: |
| 119 / 66 | 583 | 830 |
| 119 / 67 | — | 878 |
| 119 / 68 | — | 967 |
| 120 / 69 | 590 | 991 |
| 121 / 70 | 594 | 999 |
| 122 / 71 | 602 | 1,031 |
| 123 / 72 | 611 | 1,054 |

* **Verified** the final builds above. Held Player, Library and Queue presses, stale volume targets, adjacent tracks, Restart layout, queue IDs and numbering had failing regression cases before their fixes. On Windows, regenerated local SDK paths caused release lint failures. Escaping the drive separator in the ignored properties file and rerunning lint on 71 gave zero errors and five warnings.
* **Verified** Python discovery under `scripts` and `scripts/tests` (99 + 170 at 120/69). The queue request schema accepted three valid examples and rejected 26 invalid examples at 122/71. Run `python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-21-output-recovery.json --controls` to review complete control trials separately.
* **Historical evidence only.** Rechecking seven earlier unplugged recordings yielded two arming timeouts, one interruption and four excluded short intervals. The earlier street report contained 27 Mango SOURCE_NOT_READY replies in 105 requests. No recorded link transition in that interval establishes what the audio accessory did.
* **Verified on 123/72.** The old two-source logic failed 21 of 22 new Flutter tests. The revised suite covers both platform styles with a single app, no supported apps, large text, a disabled target and a stale press. One old test sent a switch with no app ID. It now tests a real switch and a separate rejection case. The full suite, builds and lint passed (release lint had five warnings). Android included six source catalog tests. Python discovery passed 99 + 175 tests, including 40 for reports. These checks do not establish physical single-source compatibility.
* **Verified separately on Windows.** The [Swift protocol runner](../windows-continuation.md#run-the-swift-protocol-checks-on-windows) parsed 11 Swift files for syntax and compiled the shared framing module. At `2b084a9`, 35 XCTest methods passed with Swift 6.4.4. At `d4d8501`, all 36 passed including JSON playback types, output baselines and the shared journal fixtures. This used the Windows Foundation code path. An early invocation lacked the Testing runtime path, and an unconditional import of CoreFoundation later failed on Windows. Reran successfully with the local runtime and a platform-specific boolean check. Verified restoration of the calling environment.
* **Not tested on these builds.** Hosted workflows, the CryptoKit artwork module, Apple SDK compilation, iPhone installation and BLE. The older unsigned iPhone package from `df932e6` passed local archive validation again. That package lacks these changes.

## Open physical gates

The original street Bluetooth audio accessory has not been exercised here. Neither a Windows A2DP receiver nor a radio reset covers that route. A full unplugged 30-minute interval, strict T01, bag discovery, ten real out-of-range cycles, a one-hour walk, matched battery runs, calls, a second Android DAP, a personally signed iPhone and later Watch testing remain open. Use the [phone runbook](../phone-reliability-runbook.md), [unplugged recorder guide](../unplugged-observation.md) and [iPhone guide](../iphone-without-app-store.md). Preserve earlier negative results alongside fresh attempts.
