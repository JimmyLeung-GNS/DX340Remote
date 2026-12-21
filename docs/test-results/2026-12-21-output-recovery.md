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
| 124 / 73 | `f3c1b5e` | Recheck an empty Apple playlist on a new tap. Mark the current song in Mango Queue without an extra media-session read. |
| 124 / 74 | `38010f4` | Keep Playlists in reach on long track names and move Refresh to the top bar. Phone update only. |
| 125 / 75 | `be6a351` | Respond to a changed Apple Music queue, guard a held row and mark the active song without polling. |
| 125 / 76 | `d9fa77a` | Preserve a pending one-minute Bluetooth wait and its original deadline when Remote returns from Home. Phone update only. |
| 125 / 77 | `022b1bd` | Filter file and folder names locally, read more checked pages as needed and keep the filtered scroll position across an output change. Phone update only. |

**Installed Android application source.** Companion 125 and the prior Remote 75 came from `be6a3513067de773e2309746de1c4eb58387a916`. Remote 76 came from `d9fa77a881c17d733883bedb90c60197861f78c0`. Remote 77 came from `022b1bdecbef22c736598f07326c81b2ae42eb98`.

* Companion 125 SHA-256 `d92a0ea347405f378482b42d7d2840d18d298649f1828b5e0772c3ae32968014`
* Remote 77 SHA-256 `aa08fcff7295de0e886e295d43c984879b7a8b9ee243d1f032a5835f12981b9d`
* Remote 76 SHA-256 `e6832be3d38256cb3d6c8d2c6a017ae80f694b1da55cb2381d8170ee84ccb0e7`
* Remote 75 SHA-256 `9b2f201ed680de6d9ebed0b773cc2bb85ca2338f46aa67f99bca45b4d74846cb`

**Previous application source** for Companion 124 is `f3c1b5e91de8a9e1c17dd0fff2f75142f5e9a8d3`. Remote 74 is from `38010f44caea0afd980908bcad5ec8f23a389f10`.

* Companion 124 SHA-256 `b84cd213a3daaaed645d918b07e2086b363b500cbe8c13969305d334ff76aa2f`
* Remote 74 SHA-256 `a552a5da626a1181945d98e9a39b49138abc7f38c89940503788f4c95a0e62b1`

**Previous builds** from `2b084a9b8284fa0042e2fcf24c2c402fe465207c` and the intermediate phone from `f3c1b5e`.

* Companion 123 SHA-256 `883fcf3be99061b2f9b39cf5f22f6923a99faba0c66b1a70451286d4049b5c99`
* Remote 72 SHA-256 `a746809e6e1745f826bb6501882b549e85255bf2a4f710725d7199be9ba29613`
* Remote 73 SHA-256 `81e23967d4624bed41765602011a310cd73ada0f0413a2dbd1c267b2d790e792`

## Method and limitations

* Observed playback uses the expected source, title and row when available, public playback state, fresh timestamps, advancing position and phone UI. The other source must stay paused. This evidence does not establish headphone audibility, sound quality or the integrity of every download.
* Offline runs checked Bluetooth on, Wi-Fi off and no default route on either endpoint. The phone had no ready SIM and the mobile-data preference remained enabled. Strict T01 is open. Returned Wi-Fi to its starting state. Windows receiver checks were separate from the subsequent offline phone actions.
* A source selection **from sleep** began with the DX340 display off. A fresh UI-assisted browse, lyric lookup or file selection can wake that display without a touch on the player. **Stayed asleep** requires unchanged wake markers. Reopening verified content and issuing a fresh playback action are measured separately.
* Desk tests used USB power. An unchanged app session, authorization and display markers at the recorded observations are useful evidence. They do not establish the unplugged battery, walk or call results.

## Physical Android results by build

### 125 / 77

**Verified upgrade.** Compared the installed Remote 76 and Companion 125 digests, checked signing certificates and upgraded only the Pixel. The installed Remote 77 matched the candidate. The approved link was back at the check 7,484 ms from upgrade start. The new phone report began with one HELLO and one AUTHORIZE. No player wake or host epoch change. Both sessions, level, storage, controller settings, permissions and radios matched the prior state. The five canonical APK checksums passed.

**Verified saved Bluetooth connection.** In `launch77a`, all ten cold authorizations and all ten returns from Home passed on the first attempt. The cold median was 1,359.5 ms, maximum 1,704 ms. The warm median was 390.5 ms, maximum 422 ms. The cold timer stops at observed authorization and the warm timer at submission of GET_STATE. Visible controls were checked separately. Both sources stayed paused and the DX340 stayed asleep. The verifier refused the two single-source modes on this dual-app player. It also refused strict T01 because the data preference was on.

In `bg77a`, restoring the DX340 radio reauthorized the Pixel behind Home in 8,594 ms. HELLO and AUTHORIZE completed in the background. Returning to Remote added only GET_STATE. Both processes stayed alive and the player stayed asleep.

**Verified controls and receiver recovery.** Each control run had 20 Next, 40 Pause and 40 Play actions, with matching titles and phone controls. The other player stayed paused. No reconnection or display wake was observed. The p95 columns cover separate events and are not additive. The observed times include ADB input and polling.

| Offline run | Passed | Last write p95 | Reply p95 | Observed p95 |
| --- | ---: | ---: | ---: | ---: |
| Apple Music `controls77A` | 100/100 | 152 ms | 735 ms | 515 ms |
| Mango `controls77M` | 100/100 | 141 ms | 711 ms | 500 ms |

During `route77a` the paired Windows receiver connected and disconnected while both sources were paused. The controller stayed connected at seven samples. The DX340 recalled 50 on A2DP and returned to 34 on the wired output. No volume or play command was sent. Mango went from *Calling* paused at 18,240 ms on row 21 to stopped at zero. Remote reported two output changes and offered Restart. In the separate offline `stopqueue77a` trial, a single tap on row 7 played *OVER* from that stopped state, first observed after 3,187 ms, paused at 8,714 ms. The phone marked row 7 for playing and paused. GET_QUEUE, PLAY_QUEUE_ITEM and SET_PLAYING were the only requests. No Refresh, reconnection or wake.

**Verified local Music search.** On the Pixel, an absent name returned zero matches among 21 names. Android Back dismissed search to the same folder. Filtering each artist, album and file returned a single intended row. All three files were found after one additional BROWSE per 28-file folder. The checked directory, output, link, player sleep markers and both sessions stayed unchanged during lookup. No play until a separate tap. The last case required a file beyond the original page.

| Offline run | Selected file | Mango queue row | Extra page reply | First playing sample after tap | Paused position |
| --- | --- | ---: | ---: | ---: | ---: |
| `find77a` | `03. ゴースト.flac` | 3 | 456 ms | 11,438 ms | 7,593 ms |
| `find77b` | `01. OPENING VTR.flac` | 1 | 566 ms | 11,485 ms | 8,394 ms |
| `find77c` | `28. WAY OF GLORY.flac` | 28 | 457 ms | 7,891 ms | 7,914 ms |

One PLAY_ITEM per selection woke Mango. Playback advanced on the intended song and Apple Music remained paused. The filtered tap target held its position through playback and pause. Closing search restored the original unfiltered row bounds.

**Verified Apple Music playlist.** In `playlist77a`, Shuffle played *Koe* outside the previous queue. All seven Favourite Songs entries were present in order 3, 1, 4, 6, 2, 5, 7. Play from start then played *Birthday Song* in the original 1–7 order. Observed pause positions were 9,440 ms and 9,157 ms. Both controls remained available and each selection started from sleep and woke Apple Music. Mango stayed paused.

**Verified powered sleep and Lyrics.** In `hold77a`, the Pixel kept the Apple Music album open behind Home while both displays slept. Recorded 62 samples over 1,829.953 seconds, zero retries, no BLE writes, losses or reconnects. Both app processes, screen markers, source sessions and the output remained stable. Returning to the same song bounds sent GET_STATE only. A deliberate tap on *Zero* woke the player and started the new 21-song queue. The song was absent from all seven immediately preceding entries. First playing observation at 3,813 ms, paused at 9,247 ms.

In `lyrics77a`, one GET_LYRICS opened the sheet from sleep and woke the DX340 without starting music. After the player slept again, Play and Pause in the sheet advanced *Zero* from 9,491 to 15,514 ms while its display stayed off. Mango was unchanged. This check covers the sheet and controls. It does not establish synchronized or complete lyrics. No lyric text retained in the report.

### 125 / 76

The Pixel was connected at the check 7,390 ms after starting the signer-matched phone upgrade. Companion stayed on 125. Both package hashes matched. The display stayed asleep, the two source sessions, controller settings, access, storage and output remained unchanged. All five APKs matched the local checksum file.

**Returning from Home during a Bluetooth interruption.** Disabled the player radio after putting Remote in the background. Returned to Remote during the one-minute wait, then restored Bluetooth. The original wait remained active across all six returns. The final trial also checked its expiry. Times run from radio enable to authorization. The improvement is continuity, with no claim of faster authorization than `wait75a`.

| Offline trial | Returns from Home | Observed waiting phase | Recovery |
| --- | ---: | ---: | --- |
| `wait76a` | 1 | 19,766 ms | 6,375 ms. No new search or direct retry. |
| `wait76b` | 3 | 40,285 ms | 5,828 ms. Same pending connection through three returns. |
| `wait76c` | 2 | 61,706 ms | 5,250 ms. After the ordinary deadline, the final direct request and extra foreground wait ran in order. |

The phase duration includes retiring the previous Bluetooth connection before arming the timer. Only HELLO and AUTHORIZE were written in each interval, once each. Both process IDs stayed the same. No player wake, source playback or volume change. These were radio interruptions, separate from an audio receiver change or a physical walk out of range.

| Offline trial on 125/76 | Verified observation |
| --- | --- |
| `launch76a` | Ten cold starts authorized on the first attempt, median 1,523.5 ms, maximum 1,735 ms. Ten warm returns each submitted GET_STATE on the first attempt, median 406.5 ms, maximum 468 ms. No display wake. Both sources present. The strict cellular-off preflight refused this configuration. |
| `bg76a` | Reauthorized 9,406 ms after restoring player Bluetooth with Remote behind Home. HELLO and AUTHORIZE once each, then GET_STATE on foreground return. No replay, wake or change to playback. |
| `d21music76` | **20/20** selections in the four Music folders, 17 FLAC and three WAV. Display off at each tap. Stable rows, unchanged Apple Music session and advancing Mango position. PLAY_ITEM write/reply p95 was 153/9,588 ms over Bluetooth. |
| `d21mx76` | **20/20** selections across five downloaded albums and two playlists, seven outside the full preceding queue. The same row remained usable before playback, while playing and after Pause. PLAY_ITEM write/reply p95 was 257/5,786 ms. Neither selection run observed a new connection event. |
| `playlist76a`, `playlist76b` | Shuffle produced orders 4,3,2,6,5,1,7 and 3,2,7,5,6,4,1. Play from start restored 1–7 each time. The empty screen seen on 123/72 did not recur. |
| `aq76a` | Tapping the same third-row position twice on the refreshed Apple Music queue selected *Koe* and then *Mabataki*. The queue contracted from seven to five to three, with one read per change. The active marker stayed at the new row 1 during playback and pause. No wake. |
| `hold76a` | **USB powered.** The album remained open behind Home. 62 samples in 1,830.078 seconds, zero retries, writes, link losses or reconnects. Both screen markers, processes, idle sessions, level and host epoch were unchanged. One GET_STATE on return, same row bounds. A fresh tap selected *Zero*, outside the prior seven titles, in a new 21-track queue. This tap woke the player. Paused at 9,245 ms. |
| `lyrics76a` | One GET_LYRICS opened the sheet without starting playback and woke the DX340. After the display slept again, Play and Pause inside Lyrics advanced *Zero* from 9,491 to 15,514 ms with no further wake or other-source change. No lyric text retained in this report. |

Reproduce the file and download counts with `python scripts/summarize-library-trials.py docs/test-results/2026-12-21-output-recovery.json --builds 125 76`. Timings stop at Bluetooth replies. They do not measure audio onset.

### 125 / 75

The approved phone was connected at checks 3,500 ms after starting the Companion update and 8,031 ms after starting the phone update. Both in-place upgrades preserved the source, sessions, permissions, preferences, output, mounted storage and wake markers. Both foreground services were present and the Companion window remained closed. Application digests matched the candidates and each signing certificate matched the installed APK before installation.

| Trial | Result |
| --- | --- |
| `playlist75a` | **Verified** offline. Shuffle played *谁 (Live)* in order 6, 5, 4, 7, 3, 1, 2. Play from start restored all seven tracks in original order, starting with *Birthday Song*. Both actions remained available. This normal run did not reproduce the empty list from `playlist72a`. |
| `aq75a` | **Verified** after `aq74a` failed. Two separate third-row taps at identical bounds played *Koe* (1,938 ms after tap, paused at 8,598 ms) and *Mabataki* (1,656 ms, paused at 8,163 ms). The Pixel and the complete public queue agreed at seven, five and three rows. Both playing and paused markers followed the new first entry. One automatic GET_QUEUE per selection (104 and 88 ms replies). No manual Refresh, no replay, stable link, unchanged Mango, unchanged wired 34 and no DX340 wake. |
| `aqhidden75a` | **Verified** offline. Next on Player changed paused *Mabataki* to *谁 (Live)* in 937 ms. The only writes were NEXT and GET_STATE until a deliberate Queue visit fetched the correct two rows once. The paused session published a second timestamp 25 ms later with identical title and position. No wake or playback. |
| `bg75a` | **Verified** offline. With Remote behind Home, restored player Bluetooth led to one approval after 9,469 ms. HELLO and AUTHORIZE while hidden, then one GET_STATE on return. No wake, process change or playback. |
| `launch75a` | **Verified** offline with no default route. First-attempt cold approvals 10/10 (median 1,336 ms, maximum 1,750 ms). First-attempt foreground GET_STATE submissions 10/10 (median 422 ms, maximum 453 ms). Live controls checked separately. Same wake markers and paused sessions. Strict cellular-off preflight blocked. Both single-app preflights declined this two-app player. |
| `wait75a` | **Failed to preserve the ongoing wait.** During a longer interruption, reopening Remote while the DX340 radio was off ended the ordinary wait after 4,156 ms of its 60,000 ms budget. The client retired the old connection, returned to a direct attempt and went back to FIND_SAVED. It ultimately authorized 5,078 ms after Bluetooth returned. No playback, wake or controller change. Keep this separate from a slow or unsuccessful authorization. |

### 124 / 74

The Pixel returned to the previously approved session within 7,546 ms of the phone-only update. The Companion process remained available in the background. Both sessions, permissions, wired output, mounted storage and player wake markers were unchanged.

| Trial | Result |
| --- | --- |
| `preview74a` | **Verified** offline with Mango paused on *SHOUT & SHAKE*. Both shortcuts and Refresh were in view. Song details and enlarged artwork opened and closed with zero commands, stable button bounds and the DX340 asleep. One explicit Refresh sent only GET_STATE, which returned after 529 ms. |
| `playlist74a` | **Verified** offline from Mango via Playlists → Favourite Songs. Shuffle started *Fleeting Girl* and produced order 4, 5, 2, 1, 7, 6, 3. Play from beginning restored 1 through 7 from *Birthday Song*. Paused at 9,360 and 9,559 ms. Apple Music showed the intact list. Mango stayed paused. |
| `hold74a` | **Verified** offline on USB. 62/62 samples over 1,830.125 seconds, zero read retries. Both displays slept. Neither process, wake marker, connection, audio output nor paused position changed. Zero phone writes during the hold. An unchanged open album and one GET_STATE on return. A fresh tap on *Zero*, absent from the entire prior seven-track queue, woke the player. Apple Music reported the right song playing at 3,890 ms after the tap. Paused at 9,506 ms in a 21-song queue. Same row bounds. |
| `lyrics74a` | **Verified** offline. One GET_LYRICS returned after 4,157 ms. The lookup woke the player and neither app started playback. Once the DX340 slept again, one Play and one Pause inside Lyrics advanced *Zero* from 9,593 to 15,775 ms with no wake. Mango stayed paused. No text or screenshots of lyrics were saved. |
| `controls74A` | **Verified** 100/100 offline from *Zero* through to *Hurricane-Lili, Boston-Mari (Original long version)*. Twenty distinct Next actions, 40 Pause and 40 Play. Write / reply / observed state p95 was 164 / 664 / 516 ms. No reconnect, wake or other-source movement. |
| `folder74a` | **Verified** offline. From Apple Music the Pixel opened Music folders and browsed into AAA’s WAY OF GLORY folder without waking the DX340. Selecting `01. OPENING VTR.flac` woke it. Mango reported playback 9,766 ms after the tap. Paused at 8,290 ms. The same phone row kept its bounds throughout. |
| `controls74M` | **Verified** 100/100 offline from *OPENING VTR* through row 21, *Calling*. Twenty distinct Next actions, 40 Pause and 40 Play. Write / reply / observed state p95 was 158 / 737 / 515 ms. No reconnect, wake or other-source movement. Checked the overlapping report history despite the final report reaching its 256-request limit. |
| `probe74a` | **Verified** read-only inventory while paused. Each app matched one framework browser service and no Media3 library service. Mango advertised toggle, next and previous. Apple Music also advertised play, seek, queue positioning, media ID, URI and search. No source wake, launch or command. Neither public service was tested for client access in this check. |
| `route74a`, `stopqueue74a` | **Verified** across seven route observations. Windows A2DP connected with both sessions paused. Releasing it left Mango stopped at zero on *Calling*, row 21. The Pixel reported two output changes, Restart and no link loss. Wired 34 → Bluetooth 50 → wired 34. No playback through Windows. After wired return one offline tap on row 7 started *OVER* in 3,313 ms. Paused at 8,554 ms. Same 28-track queue, stable row bounds, correct playing and paused markers. Neither action woke the DX340. Before that tap the trial harness compared a tuple to a list and stopped. Rechecked the saved samples, live output and source state before proceeding. No repeated receiver cycle or song request. |
| `playlist74b` | **Verified** offline after returning from Mango. Shuffle played *Farewell for now!* (absent from the previous queue) in order 7, 6, 3, 2, 4, 1, 5. Play from beginning restored all seven, starting with *Birthday Song*. Paused at 9,244 and 9,628 ms. Both buttons remained available, no transient empty screen and no Mango movement. |
| `bg74a` | **Verified** offline with Apple Music selected and Remote behind Home. Reauthorization 8,813 ms after DX340 Bluetooth was restored. Only HELLO and AUTHORIZE before returning to the app, followed by GET_STATE on return. Unchanged sessions, processes and player wake markers. |
| `launch74a` | **Verified** offline no-route mode. 10/10 first-attempt cold authorizations (median 1,359.5 ms, maximum 1,765). 10/10 first-attempt foreground GET_STATE submissions (median 407 ms, maximum 437). Verified live controls separately, unchanged player wake markers and paused sessions. **Blocked** in strict cellular-off mode. The Pixel still reported an enabled mobile data preference. Both single-source preflights correctly declined to run on the two-source DX340. |
| `aq74a` | **Failed queue update.** With the DX340 asleep the Pixel selected *Koe* in the third row of Apple Music’s downloaded seven-song queue. Playback was observed at 2,187 ms and paused at 9,205 ms. Apple Music removed the previous two entries and renumbered the remaining five from zero. The phone still showed the original seven after Pause. No second selection sent. Stable control link, output, player wake markers and Mango position. |

### 124 / 73

The Companion and Remote updates returned to the approved connection in 3,407 and 7,703 ms respectively. Each preserved the player wake markers and paused source positions.

| Trial | Result |
| --- | --- |
| `player73` | **Interrupted UI check.** Remote 72 after the Companion update and Remote 73 both showed a long live title and a long album. The Pixel clipped the Playlists button to 30 physical pixels and Refresh was below the fold. Verified the completed Companion installation and scrolled the phone to continue. This motivated Remote 74. |
| `playlist73a` | **Verified** offline. One Shuffle started *Mabataki* outside the prior queue, with order 5, 6, 2, 3, 1, 7, 4. A new Play from beginning restored the seven tracks in order from *Birthday Song*. Paused at 9,332 and 9,731 ms. Both actions stayed at the same bounds. The second tap verified the intact playlist before playback. |
| `folder73a` | **Verified** the Music folders shortcut switched from Apple Music to Mango. Browsing to AAA → Gold Symphony kept the display off. Selecting `02. CALL.flac` woke the player and *CALL* was observed playing after 10,375 ms. Paused at 8,290 ms. Apple Music was unchanged. |
| `queue73a` | **Verified** *CALL* (2) → *MUSIC!!!* (5) → *CALL* (2) in a 24-song queue, in 1,516 and 1,563 ms. The indicator moved with the exact ordinal and changed from playing to paused. One GET_QUEUE on opening. No refresh between selections. |
| `route73a`, `stopqueue73a` | **Verified** across eight observations. With the paired Windows receiver, 34 wired → 50 Bluetooth → 34 wired. Paused Mango stopped at zero while connecting. It stayed stopped on release. The phone offered Restart and no longer marked a paused song. A fresh tap on row 7 from row 2 started *Instrucmental 1* (source spelling) after 3,313 ms. Paused at 8,874 ms. No new connection event, wake, volume command or playback through Windows. |
| `activequeue73a` | **Verified** during playback of row 7, a tap on row 3 reached *SHOUT & SHAKE* after 1,734 ms. Paused at 9,034 ms. The marker followed both states. The row bounds, ordered queue, Apple session and player wake markers were unchanged. |
| `bg73a` | **Verified** offline with the Pixel behind Home. After the DX340 radio returned the phone reauthorized in 7,969 ms. Only HELLO and AUTHORIZE before return and GET_STATE after return. Both players stayed paused and the DX340 stayed asleep. |
| `launch73a` | **Verified** offline 10/10 cold authorizations on the first attempt (median 1,336 ms, maximum 1,782) and 10/10 foreground state submissions on the first attempt (median 414.5 ms, maximum 438). Verified live controls separately. No changed player wake markers or source positions. |

The actual empty screen from `playlist72a` remains a **failed** result on that build. Neither `playlist73a` nor `playlist74a` showed the same transient screen. Their live two-action sequences passed. See the local reproduction below for the narrower recovery case.

### 123 / 72

The Pixel displayed **Music folders**, **Playlists**, the current cover and the read-only output level. Both music apps were installed. The signed in-place updates returned to the approved connection within 3,078 and 7,531 ms respectively, without a change to the source sessions or DX340 wake markers.

| Trial | Result |
| --- | --- |
| `queue72a` | **Verified** paused *OPENING VTR* → *PARTY IT UP* (5) → *MAGIC* (2). First playing observations took 1,484 and 1,547 ms. Paused at 4,552 and 5,032 ms. Stable positions in the same 28-row queue with the display off. |
| `route72a`, `stopqueue72a` | **Verified** eight observations spanning wired 34, paired Windows receiver 50 and wired 34 again. The phone recorded two output changes, a stopped Mango session and a Restart offer with no new connection event. Tapping row 7 from stopped row 2 started *OVER* offline in 3,343 ms. Paused at 5,352 ms. No wake or playback through Windows. |
| `activequeue72a` | **Verified** playing row 7 → *Mosaic* on row 3 in 1,766 ms. Paused at 5,513 ms. No wake, queued replay, row movement or change to Apple Music. |
| `bg72a` | **Verified** the backgrounded Pixel recovered after the DX340 radio returned in 8,266 ms. Only HELLO and AUTHORIZE before the return to Remote, then a single GET_STATE. Same processes and paused sessions, no player wake. |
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

* **Local Mango file timing at `bcc058d`.** The [navigation report](../phone-reliability-runbook.md#compare-mango-file-navigation-time) pairs each request in recorded order and keeps interruptions separate. On 125/76 the zero-move median final reply for 16 files was 3,296 ms. Two moves (n=2) gave 5,884.5 ms, three (n=1) 9,588 ms and five (n=1) 10,352 ms. These are request timings. The 125/77 search observations above have a different start and end point. Both local Python test collections passed, 214 in `scripts/tests` and 99 in `scripts`.

* **Local report analysis.** Replayed four same-session pairs of saved exports through `python scripts/summarize-connection-reports.py --recovery --since BEFORE AFTER`. The new `waits` field showed 4,156 ms followed by connecting and retrying in `wait75a`. The two shorter 76 runs went from waiting to connecting to connected. `wait76c` showed separate 61,706 and 12,146 ms waits. No phase alone identifies a foreground return or an expired timer. Six synthetic tests cover exclusions, truncation, invalid clocks, unfinished waits and failures. Python discovery passed 208 in `scripts/tests` and 99 in `scripts`.
* **Verified locally on Remote 77.** Locked offline dependencies, Flutter analysis, 1,133 Flutter tests, release APK and release lint passed. Five lint warnings remain. The 25 new tests exercise folder scope, clear and Back, interrupted or late reads, checked indices, scroll position after a route change, fresh taps, large text and both phone layouts. Local rendering checks use substitute fonts on Windows. No physical iPhone result.
* **Simulated iPhone return at `e37bb9d`.** When the saved peripheral was initially absent from the lookup, the first scan did not count toward the retry budget. A failed connection could start a second scan. The Windows callback simulation failed two assertions before the change. The new unit test also detected the repeated scan. All 89 simulated assertions and 46 Swift tests passed afterward. Eleven Swift files parsed. The simulation rejected a second peripheral, reached the remaining exact-player attempt and honored cancellation.
* **Simulated iPhone callbacks at `b4f8cdb`.** A local Windows harness ran the Swift connection logic against substitute Bluetooth objects. A saved automatic connection could lose its retry when the subscription failed before the disconnect callback. Before the change, 24 of 77 assertions failed. All 81 passed afterward, including four additional checks on the fresh handshake. Pairing removal, unknown errors and cancellation stayed separate. Windows Swift 6.4.4 passed 44 shared XCTest cases and parsed 11 Swift files. These results do not verify Apple frameworks, signing or Bluetooth on an iPhone. See [iPhone procedure](../iphone-without-app-store.md).
* **Verified locally on 125/76.** Two Android checks reproduced the premature retry before the fix. All 624 debug JVM tests passed afterward. Native Android Remote debug build and lint, locked offline Flutter dependency resolution, analysis, 1,108 Flutter tests, Android release APK and lint passed. Five release lint warnings remained. No current hosted or physical iPhone result.
* **Verified locally on 125/75.** The previous phone failed the new Apple queue checks. Added race tests for an empty queue, a listener changing tabs at dispatch, invalid markers, paused/playing rows and large text. Both phone styles passed. Flutter analysis had no issues, all 1,108 tests passed, and Android release build and lint succeeded with five warnings. Android debug builds, instrumentation APK build and lint succeeded. The five JVM test targets passed 623 tests (116 protocol, 16 controller, 7 cache, 274 adapter and 210 host). The older 189 release host results were excluded. This does not establish iPhone behavior.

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
| 124 / 73 | 619 | 1,078 |
| 124 / 74 | — | 1,096 |
| 125 / 75 | 623 | 1,108 |
| 125 / 76 | 624 | 1,108 |
| 125 / 77 | — | 1,133 |

* **Verified locally on 124/73.** The new check-only playlist reply initially failed Android controller, Dart and Swift regression cases. The revised code passed Android debug builds, lint and tests. The Windows runner compiled and passed 37 shared protocol tests and parsed 11 Swift files for syntax. Python discovery passed 99 + 175. None of these checks exercises an Apple SDK or a radio.
* **Simulated recovery with recorded layouts.** Two earlier Favourite Songs empties (`d18offset103almosttree` and `d18wake105x16failtree`) were paired separately with `r20playlist72arows` and `r20playlist72aafter` in a local JVM harness using the compiled 124 classes. Two empty samples 300 simulated ms apart gave a check-only result and zero actionable pages. One empty sample followed by two complete matching reads gave one fresh page after 600 simulated ms. The probe omitted drawing order, set to zero for all nodes in this check. This is separate from a live post-Shuffle empty screen, a BLE response or a new song selection. No private trees were added to the repository.
* **Verified locally on Remote 74.** Six new Player layout and preview cases failed on the previous code. Added checks for large text, delayed metadata, changed track or device, loss of authorization, backgrounding and held gestures on both platform styles. Locked dependency resolution, static analysis, the full Flutter suite, release APK build and release lint passed with zero lint errors and five warnings.

* **Verified locally after Remote 74.** Python discovery passed 99 tests under `scripts` and 191 under `scripts/tests`, including 48 checks of the saved phone return script. A stale shared checksum list identified an older phone build while the standalone digest and file matched Remote 65. Kept both original receipts, backed up the APKs and refreshed both canonical APKs from the checked 124/74 packages. Verified all five inventory hashes. At `d82327f`, `./scripts/test-apk-checksums.ps1` passed with PowerShell 7 and Windows PowerShell. Neither script installs a package.
* **Verified in Swift at `2f266cb`.** With the previous foreground rule, two new tests failed four assertions. Returning during an active wait reset the next step to saved-player discovery. The iPhone code now keeps the pending connection and accepts each discovery and subscription step once. All 41 Windows protocol tests passed and 11 Swift files parsed. This is local state-machine evidence. Check [return and restoration on an iPhone](../iphone-without-app-store.md#returning-to-remote-while-the-player-is-unavailable) separately.
* **Verified** the final builds above. Held Player, Library and Queue presses, stale volume targets, adjacent tracks, Restart layout, queue IDs and numbering had failing regression cases before their fixes. On Windows, regenerated local SDK paths caused release lint failures. Escaping the drive separator in the ignored properties file and rerunning lint on 71 gave zero errors and five warnings.
* **Verified** Python discovery under `scripts` and `scripts/tests` (99 + 170 at 120/69). The queue request schema accepted three valid examples and rejected 26 invalid examples at 122/71. Run `python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-21-output-recovery.json --controls` to review complete control trials separately.
* **Historical evidence only.** Rechecking seven earlier unplugged recordings yielded two arming timeouts, one interruption and four excluded short intervals. The earlier street report contained 27 Mango SOURCE_NOT_READY replies in 105 requests. No recorded link transition in that interval establishes what the audio accessory did.
* **Verified on 123/72.** The old two-source logic failed 21 of 22 new Flutter tests. The revised suite covers both platform styles with a single app, no supported apps, large text, a disabled target and a stale press. One old test sent a switch with no app ID. It now tests a real switch and a separate rejection case. The full suite, builds and lint passed (release lint had five warnings). Android included six source catalog tests. Python discovery passed 99 + 175 tests, including 40 for reports. These checks do not establish physical single-source compatibility.
* **Verified separately on Windows.** The [Swift protocol runner](../windows-continuation.md#run-the-swift-protocol-checks-on-windows) parsed 11 Swift files for syntax and compiled the shared framing module. At `2b084a9`, 35 XCTest methods passed with Swift 6.4.4. At `d4d8501`, all 36 passed including JSON playback types, output baselines and the shared journal fixtures. This used the Windows Foundation code path. An early invocation lacked the Testing runtime path, and an unconditional import of CoreFoundation later failed on Windows. Reran successfully with the local runtime and a platform-specific boolean check. Verified restoration of the calling environment.
* **Windows tools at `14e780e`.** Added the [optional source inventory](../distribution-and-player-compatibility.md#check-a-vendor-music-app-before-writing-an-adapter) and checked both real source packages above. A parser test for newer Android paused states originally errored and four ambiguous state cases failed. Both the saved-return observer and unplugged recorder review now require exactly one consistent state per expected source. All 202 tests in `scripts/tests` passed. Newer Android player formats remain simulated.
* **Swift at `d646f90`.** The protocol runner passed 42 tests. Separately simulated two restorations in a local Windows harness using the Swift connection implementation with stand-ins for Bluetooth, UI, preferences, artwork and Apple-only APIs. Before the fix four of 30 checks failed. The restored subscription waited for a callback and automatic retries were recorded after an idle phase. All 30 passed after the fix. For both starting states the simulated export showed HELLO, AUTHORIZE and one unfinished retry after link loss. No replacement playback request. The report analyser left the duration unknown. Neither the simulation nor the syntax parse verifies Apple runtime behavior.
* **Not tested on these builds.** Hosted workflows, the CryptoKit artwork module, Apple SDK compilation, iPhone installation and BLE. The older unsigned iPhone package from `df932e6` passed local archive validation again. That package lacks these changes.

## Open physical gates

The original street Bluetooth audio accessory has not been exercised here. Neither a Windows A2DP receiver nor a radio reset covers that route. A full unplugged 30-minute interval, strict T01, bag discovery, ten real out-of-range cycles, a one-hour walk, matched battery runs, calls, a second Android DAP, a personally signed iPhone and later Watch testing remain open. Use the [phone runbook](../phone-reliability-runbook.md), [unplugged recorder guide](../unplugged-observation.md) and [iPhone guide](../iphone-without-app-store.md). Preserve earlier negative results alongside fresh attempts.
