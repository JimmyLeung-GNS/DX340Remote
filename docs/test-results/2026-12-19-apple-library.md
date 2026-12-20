# Opening Apple Music and selecting a download from the phone

18–20 December 2026, Hong Kong time · [Build digests, failed attempts and measured results](2026-12-19-apple-library.json) · [Everyday use](../connection-guide.md#open-downloaded-music-from-the-phone)

The owner sometimes could not open Library or start a song from it. The previous phone history had no error that could identify the particular street failure. We reproduced several ways the same symptoms can occur while the Bluetooth connection is healthy. **A working Play or Pause button alone does not exercise this path.**

## Latest phone results

The latest in-place updates are [Companion 118 and Remote 65](https://github.com/JimmyLeung-GNS/DX340Remote/commit/df932e6e4c049e798a9094fd06fd63d92d86febc). These numbers identify local builds. Earlier results are labeled by build below. The phone’s automatic reconnect is separate from opening Apple Music. A new tap can bring Apple Music forward on this player. A saved connection by itself leaves the display asleep.

| Check on the Pixel 9a and DX340 | Result | Evidence |
| --- | --- | --- |
| Open the approved phone with the player asleep | 118 / 65 · Ten fresh launches authorized on the first attempt in 0.94–1.73 s. Ten Home returns each sent one state request. | [Saved player](#reopening-the-saved-player-on-118-and-65) |
| Play individual downloads from sleep | 118 / 65 · 20 of 20, including seven outside the prior queue. All 20 rows stayed usable. | [Apple Music](#twenty-apple-music-downloads-from-sleep) |
| Open Music folders and play through Mango | 118 / 65 · 20 of 20 in one run across four folders. All 77 requests succeeded. | [Music files](#twenty-local-music-files-on-118-and-65) |
| Change songs while listening | 118 / 65 · Eight Apple Music selections with only one final Pause, and two app changes during playback. | [Consecutive songs](#consecutive-apple-music-selections-on-118-and-65) · [App changes](#switching-apps-while-music-plays-on-118-and-65) |
| Start Apple Music from sleep and use a long playlist | 118 / 65 · One tap on **Choose a song** opened Playlists. Shuffle changed all 101 visible positions. Play from start restored every one. | [Cold start](#playlist-controls-after-a-cold-start) |
| Lose a reply before and after a song starts | 118 / 65 · The phone showed the actual paused or playing state, with one selection in each run. | [Interrupted selection](#reconnect-during-an-album-selection) |
| Lose the link during Shuffle verification | 118 / 65 · The phone sent no Play. All 101 visible queue entries stayed unchanged. | [Interrupted Shuffle](#losing-bluetooth-before-shuffle) |
| Return after Bluetooth drops during a search | 118 / 64 · Offered Playlists. 118 / 65 · Offered Songs. One fresh tap opened Songs. No repeated search or Play. | [Interrupted search](#bluetooth-drops-during-a-downloaded-song-search) |
| Edit a search during a distant selection | 118 / 64 · No stale Play or query. A new search and tap played Aporia. | [Edited search](#editing-a-search-while-the-player-is-responding) |
| Return after 30 minutes with both screens off | 118 / 65 · All 62 samples over 1,830.13 s on USB power. Resume and Pause kept the player asleep; fresh selection played Zero outside the prior queue. 118 / 63 · All 62 samples on USB power. | [118 / 65 sleep](#powered-sleep-on-118-and-65) · [118 / 63 repeat](#powered-sleep-on-118-and-63) |
| Select downloads and recover after an output change | 118 / 63 · 20 of 20 Apple Music downloads. One tap played on the wired output after disconnecting the Windows receiver. Mango Restart worked from sleep. | [Offline selections](#offline-checks-with-companion-118-and-remote-63) · [Output change](#changing-the-audio-output-on-118-and-63) |
| Back to playlist controls | 118 / 63 · One tap after 22 swipes. No Bluetooth writes, wake or Play until a separate selection. | [Return arrow](#one-tap-back-to-the-controls) |
| Shuffle after 22 scrolls and reject a list moved on the player | 117 / 61 · Timed out after ten reads. 118 / 62 · Played in 10.83 s after one read. A moved list stopped safely. | [Long playlist](#returning-to-a-playlist-after-scrolling) |
| Play from start, shuffle and return to the beginning | 117 / 61 · Verified all seven songs on Favourite Songs and the first 101 visible entries on AAA after returning to the start. | [Playlist controls](#start-and-shuffle-a-downloaded-playlist) |
| Go back to the 83rd song from a later page | 109 / 54 · Verified **akai ito** from sleep. Five reads and a single Play request in 21.28 s. | [Longer lookup](#a-song-in-the-middle-of-a-longer-return) |
| Go back to a song just past the first screen | 108 / 53 · Verified **accel.** after 17 swipes. Two reads and a single Play request in 6.85 s. | [Shorter lookup](#returning-to-a-song-just-beyond-the-first-screen) |
| Go back to the beginning of Songs after scrolling down | 108 / 52 · Verified the exact selection that timed out on 107 / 51. One lookup, one Play request. | [Distant songs](#returning-to-a-song-after-a-long-scroll) |
| The player’s song list moved | 109 / 54 · Verified the outdated tap was blocked and a fresh tap after Reload Songs played **accel.** | [Changed Songs list](#a-song-in-the-middle-of-a-longer-return) |
| Use Play, Pause and Next without waking the player | 118 / 65 and 107 / 51 · 100 of 100 controls on each source, no connection or wake change (earlier interrupted Mango attempt kept separate) | [118 / 65 controls](#repeated-controls-on-118-and-65) · [107 / 51 controls](#repeated-controls-from-a-sleeping-player) |
| Bluetooth drops during a song tap | Verified both before and after playback starts. Remote 51 offers Albums again without replaying the song. | [Interrupted selections](#bluetooth-drops-during-a-song-selection) |
| Select a song from sleep | 20 of 20 verified across five albums and two playlists, including seven outside the previous queue | [Offline selections](#repeated-offline-selections-over-bluetooth) |
| Player has moved to a different part of the album | Verified old tap blocked, new selection played after Reload Albums | [Changed list](#reloading-a-changed-list-on-the-phone) |
| Apple Music process stopped | Verified Library opened on one tap. A selection after six swipes played from outside all 21 prior entries on Remote 51. | [Returning to a list](#returning-to-a-list) |
| Open local Music, play files and return to Apple Music | 20 of 20 matched in four folders. Playlists reopened with Apple Music still paused. | [Music folders](#twenty-files-in-music) |
| Display goes off while opening the list | Verified recovery in one tap | [Reopening Playlists](#interrupting-library-while-it-opens) |
| Bluetooth drops while Library opens | Verified saved connection in 10.7 s, one tap to reopen | [Interrupted reads](#interrupting-library-while-it-opens) |

[Compare these builds from the saved data](../phone-reliability-runbook.md#compare-the-recorded-android-builds). The summary lists the failed selections and subsequent repeats separately. A successful command reply can still accompany an unusable row.

## Test conditions

* An approved Pixel 9a on Android 17 ran the shared Flutter app over native Bluetooth. The iBasso DX340 ran Android 13 with Companion in the background, Apple Music 7.1.0 (1635) in English, Mango 4.1.37 (240), both optional adapters and wake permission. The connected wired headset was at 34. No volume command was sent. Local build numbers below identify the APK hashes in the linked record.
* **Package checks.** Using the Android 36.1.0 build tools, `apksigner verify --verbose` passed on both installed builds’ APKs and `aapt dump permissions` showed no internet, network state or Wi-Fi permission in either. Apple Music manages its own network access and downloads. The encrypted GitHub transfer for [the unsigned iPhone build from `df932e6`](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50528478003) matched the build receipt locally. The IPA passed its archive check. Its app manifest specifies iOS 17.0, Bluetooth usage and the Bluetooth central background mode. No provisioning profile or app signature was included. [Personal installation instructions](../iphone-without-app-store.md) are separate from these Android results.
* ADB was used over USB for installation, physical test setup, UI interaction, source observations and device checks. Phone selections came from the actual Remote interface. A separate local test adapter read the complete Apple queue before each selection and exposed the source window for diagnosis. We checked that no ADB reverse forwarding was active for the 20-song runs.
* In the offline tests both devices had Wi-Fi off, Bluetooth on and no default network at the recorded checks. The Pixel reported no ready SIM. Its mobile-data preference was 1. Keep T01 with explicitly disabled cellular data separate. Wi-Fi and both default routes were restored. Access grants, controller approval, the mounted volume and headset level were preserved.
* **Verified destination.** In Apple Music itself, Downloads showed **SD Card** and the location selector had the SD Card radio button selected. Local captures `d18sdmore` and `d18sdselection`. No download location, files or account settings were changed. This confirms the destination. The condition of the entire library is unknown.
* **Playback evidence.** We checked Apple Music’s screen and the Pixel, the selected track and artist, the active Android session and the later position after Pause. The album runs checked the album identity too. During Apple selections we required Mango to stay unchanged. Its paused position started at 6,895 ms and changed during the later Mango tests. No hearing or sound quality claim is made.

## Failures kept for comparison

| Reproduction | What went wrong | What changed |
| --- | --- | --- |
| An expired page and a queue over a playlist | On host 63, refreshing reached `UI_SETUP_REQUIRED` in 9,849 ms. Tapping a song under Now Playing produced `UI_UNEXPECTED_SCREEN` during the read. Neither action played a song. | A deliberate Library tap reopens an expired section. The player can return through verified Apple Music panels. |
| Home, then screen off after opening a list | The read stopped at `UI_FOREGROUND_REQUIRED` after 1,596 ms. The original list was still there when Apple Music returned. Hosts 67 and 68 also caught a transient Android tree failure and a wake transition. | Check the issued page before waking, allow one return to Apple Music, then check window and row again. A missing partial tree can be reread before a click. |
| Android had stopped Apple Music | On host 69 the first section request returned `AUTHORIZATION_DENIED` when Apple Music created its first session. A later build opened Library but the first wake changed the window and expired otherwise identical rows. | Classify a first attachment separately. In the same foreground gesture, request the same section once with the new session. Settle the first window change before giving the phone controls. |
| A single with recommendations, a short favourites list or a deep Songs page | The adapter confused a single’s footer with more tracks. A tiny scroll shifted a playlist footer. After six phone swipes the next wake replaced the Apple activity and all 106 visible nodes looked unchanged. Host 80 returned `STALE_LIBRARY` after 1,739 ms without sending Play. | Match the specific single footer, preserve a complete short playlist and establish the new activity before issuing rows. Never reuse the old window’s actions. |
| Opening Now Playing or Queue while a phone list was still live | Host 82 correctly refused to play behind a panel, but the phone still advertised the row. Host 83 missed a second queue layout and returned `UI_SETUP_REQUIRED` after 7,801 ms. | Retire just the covered page. Recognize both the pinned and the in-list queue header on the checked version. |
| Using Back on the player after scrolling a playlist | Host 84 still offered the old phone rows after Back. A tap on Hallelujah returned `STALE_LIBRARY` in 1,542 ms. | On hosts 85 and 86, two matching container observations retired the playlist. Tapping Library opened Playlists. No action was taken merely because the player changed screens. |
| Selecting a song after a new read and sleep | With host 85 the section opened correctly, but Hallelujah failed with `UI_UNEXPECTED_SCREEN` in 1,923 ms. The old track stayed paused at 6,981 ms. The before and after snapshots had the same window and 109 identical exposed nodes. The exact transient tree is unknown. | Discard one incomplete scrolled-playlist read in the same focused window before dispatch. Keep all checks for the list, downloaded song, live row and authorization. |
| Updating the list after a successful album tap | On host 86, phone 39 sent one selection for **Winter Lander!!**. The source started the right song, but an interrupted Android read ended with `UI_TREE_CHANGED` after 3,627 ms. The Pixel disabled the row and later said the page had expired. | Host 87 can discard the incomplete read and verify the page twice within the existing renewal time. If that fails, check Player before another selection. No tap is repeated. |
| Same album, successful replies and a disabled list | Host 87 and phone 40 received 45 successful replies. On the ninth choice, **Winter Lander!!**, Apple Music started the correct song and the row stopped working. The diagnostic recorded a move from layer 1 to 3 and a changed action. A separate five-choice repeat passed and showed the album moving behind the mini-player on four taps. The precise changing field on the failed tap was not captured. | Host 88 discards one unusable first reading only for that transition on a fully identified, numbered album. Two subsequent observations must pass all the original checks before any row is enabled. |
| First album after automatic paging | On host 88 and phone 40 the sixth library request returned `STALE_LIBRARY` in 470 ms. The Albums page remained visible on the player, while the phone showed an empty list. The first five reads succeeded. No connection event or song command occurred. | Both original hashes were reproduced from the same four complete cells, control paths and grid positions. Only the presence of a scroll-up action differed. Host 89 omits that action at the exact two-header top of this grid. Moving or replacing a cell still expires the page. |
| Host 89, phone 40, `d18mx89x20fail` | After 19 successful offline choices, Apple Music replaced five tracks in AAA with its empty **Add Music** screen. The title, window and Back button stayed the same. The second tap received `STALE_LIBRARY` in 1,917 ms. The paused song stayed at 6,719 ms. | The previous playlist positions were recovered by reopening through Downloaded. Host 90 and phone 42 now check the playlist before dispatch on a later tap. |

More intermediate failures, including the failed album return, the second-page rejection and the rejected `UI_PLAYER_COVERED` tap, remain in the JSON. A rejected selection was never automatically repeated.

## Returning to a list

**Verified on Companion 107 and Remote 51.** In `d18deep51`, Apple Music had no active session. One tap on **Library** from sleep opened Playlists in 11,347 ms. The first request reported a new session after 4,038 ms and the new read began 31 ms later. Six phone swipes in Songs brought **Ai o Mitsukete** by Misekai into view. It was absent from the 21 entries in the preceding queue. The DX340 had already scrolled past this row. From sleep, the phone found the row again and selected it once. The source and phone both showed the right recording playing. Its position went from zero to 6,202 ms by Pause. The row stayed enabled in place. We received 14 successful replies after the startup event with no change of Bluetooth connection.

**Choose a song with Apple Music stopped.** In `d18progress50` we confirmed the Apple session was absent, the player was asleep and the Pixel was still approved. One tap on **Choose a song** showed **Starting Apple Music…** at 1 second, **Opening Playlists…** at 4.39 and 8 seconds and the downloaded playlists at 12.5 seconds. The first request reported a new session at 4,409 ms. The next read took 7,142 ms and the additional page took 2,639 ms. The original song remained paused at 23,310 ms. We saw no connection change or Play command. See `chooseFromSleep`.

**Verified on Companion 107 and phone 50.** In `d18deep50`, we stopped Apple Music while it was paused, verified that its session had gone and put the DX340 to sleep. One Library tap on the Pixel started Apple Music. The initial read reported `APPLE_SESSION_STARTED` in 4,024 ms. The phone requested Playlists 24 ms later using the newly confirmed session. That read returned in 7,918 ms. Total time from registering the first request to receiving the first page was 11,966 ms. We opened Songs, scrolled six times on the phone and put the DX340 back to sleep.

The next tap selected **Ai o Mitsukete** by Misekai from Artrium, absent from all 27 preceding entries. Apple Music advanced from zero to 6,709 ms by Pause. The phone checks before, during and after playback showed the same enabled row in place. The 15 requests included the expected initial session change and 14 successful replies. There was no change to the Bluetooth connection, Mango or the volume.

**Verified on host 107 and phone 48.** With Apple Music stopped, no active Apple track and the display asleep, a Pixel Library tap opened Playlists. The phone opened Songs and scrolled six times offline. One tap on **Ai o Mitsukete** started the expected song by Misekai from Artrium. The title was absent from the 27 previous entries and the session reached 6,442 ms at Pause. All 15 requests succeeded with unchanged row bounds and no new connection.

**Verified on host 93 and phone 44 with two different panels.** We identified the visible panel from Apple Music’s screen and controls just before sleep. The queue button is a toggle. When the app remembers an open Queue, pressing that button closes it. In both trials the Pixel opened Library, selected the AAA playlist, then sent one song request after the player went to Home and slept again. Both were offline. All nine requests in each interval succeeded on the same connection. The rows stayed enabled and in place after Play and Pause.

| Covering panel at sleep | First Playlists page | Track | Absent from preceding queue | Song reply | Paused at |
| --- | ---: | --- | ---: | ---: | ---: |
| Now Playing | 7,555 ms | One Night Animal | All 27 entries | 2,720 ms | 6,682 ms |
| Queue | 8,081 ms | MAGIC | All 101 entries | 3,361 ms | 6,545 ms |

### Returning to a song after a long scroll

The phone can display earlier songs when the player is much farther down the list. The original lookup walked backward one player screen at a time. Each read needed a new Bluetooth request and new controls from Apple Music. We reproduced a slow selection and then a failed selection while **the same connection stayed authorized**.

| Companion / Remote | Swipes down on Pixel, then back to the top | Tapped row | Page reads after tap | First read to sending Play | Outcome |
| --- | ---: | --- | ---: | ---: | --- |
| 107 / 51 | 10 | 1 · A・RA・SHI | 8 | 22,168 ms | Played, then paused at 6,197 ms |
| 107 / 51 | 17 | 2 · AAA 2012 SINGLE MEGA MIX | 9 | No Play sent | Failed after 25 s. Both paused positions stayed unchanged. |
| 108 / 52 | 10 | 1 · A・RA・SHI | 1 | 5,205 ms | Played, then paused at 6,241 ms |
| 108 / 52 | 17 | 2 · AAA 2012 SINGLE MEGA MIX | 1 | 5,424 ms | Played, then paused at 6,458 ms |

**Observed offline** in `d18backSong51` and `d18far51`. We confirmed the target was no longer on the player’s visible screen and that the phone’s row returned to its original bounds. The DX340 was asleep at each song tap. The songs were absent from the complete preceding queues of seven and 101 respectively. On the failed run all nine lookups succeeded, with the last reply arriving 25,145 ms after the first request began. Remote had already reached its 25 s limit. The Pixel showed **Couldn’t verify this row** and Apple Music still showed A・RA・SHI paused. The play request count, response times and outcomes are in `distantSongs`.

**Verified on Companion 108 and Remote 52.** In `d18far52` the Pixel returned to the same row bounds and the player showed the same distant set of titles as on the 17-swipe failure. The phone made one read. Companion checked the current screen, went back to Downloaded, reopened Songs and compared the original first page. After the match Remote sent exactly one fresh selection. The first matching playback sample appeared 7.73 s after the tap. The song was outside all 21 prior entries. Both the phone and Apple Music showed the selected recording and Pause. The phone kept the chosen row in place, with the same dimensions before, during and after playback. There was no change of controller or Mango state. The shorter repeat (`d18backSong52`) also took one lookup. The time between the first read and the selection of A・RA・SHI fell from 22.17 s to 5.21 s. This time the song was absent from the previous 101 entries.

**Changed Songs list.** In `d18stale52` we moved the list on the player before the Pixel tried **Ablaze** from sleep. In 1,510 ms Companion rejected the read with `STALE_LIBRARY`. It neither navigated nor played a song. Remote disabled the row in place and offered **Reload Songs**. A fresh first page arrived in 5,850 ms. Only after a new tap did Apple Music play Ablaze by Tsukuyomi outside the prior 101 tracks. The position advanced to 6,540 ms and the row retained its bounds across five checks. One Play request, one Pause and no reconnect. See `changedSongs52`.

### Returning to a song just beyond the first screen

**Failed on Companion 108 and Remote 52.** In `d19mid52` the Pixel scrolled down 17 times, returned to the top and scrolled one screen to **accel.** by AAA. The player list was still far below the chosen song. From sleep, nine read requests succeeded. The ninth finished 25,023 ms after the first began. The phone’s 25 s deadline had expired and the Pixel showed **Couldn’t verify this row**. No selection went out. Apple Music stayed paused at 7,437 ms on Blood on Fire. The requested song was outside the prior 27 entries. No controller interruption.

**Measured capability.** The player’s Songs list (`library_details_list`) exposed forward and backward scrolling after the initial automatic read and after 17 phone swipes. It did not offer Android’s [scroll to position](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo.AccessibilityAction#ACTION_SCROLL_TO_POSITION) action in either sample. An isolated read-only test observer was removed after the test. An extra cleanup assertion compared the phone process with its value before an intentional phone relaunch. We verified the new phone process and unchanged Companion process separately, along with controller access, both Wi-Fi connections and the original settings.

**Changed on [Remote 53](https://github.com/JimmyLeung-GNS/DX340Remote/commit/f59e627003638e1436619c850b71601cc3ef9c1b).** The phone compares the distance to the chosen row with the distance from the start, allowing for the cost of reopening Songs. When the beginning is closer and every earlier row has a position, the phone can return to the verified first page and advance through previously loaded rows. It checks each new page against the original positions and identities, including the rows around the target. A gap, stale control, changed collection or lost permission cancels the selection. The original 25 s limit still applies. The Pixel keeps the list in place.

**Interrupted before opening Library.** In `d19mid53` the PC lost its ADB connection immediately after the Pixel reconnected. The phone report contained only successful HELLO and AUTHORIZE. No Library or playback request was sent. The paused positions were unchanged and both original Wi-Fi connections were restored. This run cannot establish the outcome of a song tap.

**Verified offline on 108 / 53.** In `d19mid53b` the Pixel repeated the same 17 swipes and returned to **accel.** (tenth song). The DX340 was asleep at the tap. The phone took **6,854 ms** from the first of two reads to sending one `PLAY_ITEM`. The DX340 reported playback 9.44 s after the tap. Its Apple Music screen then showed the expected track and the Pause control. The row stayed in place through playback and Pause at 6,337 ms. The track was absent from all 21 previous entries. No connection change. Mango stayed paused and the headset level stayed at 34.

**Verified a longer return.** In `d19third53` we scrolled down 17 times, returned to the top, then scrolled down three times on the Pixel to **Adolescent** by JJ Lin (22nd song). The DX340 was asleep at the tap. Three reads reached a single Play request in **9,243 ms**. The first playback observation came at 11.69 s. Both screens showed the expected track. Its row stayed in place through Pause at 6,214 ms. The song was absent from the full previous 101 entries. No connection change. Mango stayed paused and the headset level stayed at 34.

**Player list moved after ten swipes.** In `d19stale53` we changed the viewport on the DX340, then tapped **accel.** on the Pixel with the DX340 asleep. The old tap returned `STALE_LIBRARY` in **1,540 ms**. The player kept the changed viewport, both paused positions stayed put and the phone disabled the row without moving it. **Reload Songs** returned a fresh page in **5,161 ms**. We scrolled one screen on the Pixel and tapped the track again. The result was one Play, a matching Apple Music screen, Pause at 6,371 ms and no reconnect. The track was absent from all 101 previous entries. The first export check rejected the expected stale reply as an ordinary failure. Rechecking the same reports required exactly one such rejection and successful results for all other requests. See `changedSongs53`.

### A song in the middle of a longer return

**Setup stopped before selection.** After 26 swipes in `d19middle53` the Pixel stopped 28 pixels short of the original top row. The 22 read requests succeeded and no Play was sent. The repeat required an exact start position, with an extra upward return gesture when necessary.

**Verified with little time to spare on 108 / 53.** In `d19middle53b` the Pixel returned from 26 swipes, then scrolled down 12 times to **akai ito** by yutori (83rd song). Two consecutive rows above it had identical display labels. The DX340 was asleep with a later page open. The song was absent from all 101 prior entries. Nine read requests took **22,797 ms**. One Play request followed at **22,817 ms**, within 2.2 s of the deadline. We observed playback at 25.31 s and checked the title, artist and Pause control in Apple Music. The phone row held its position until Pause at 6,370 ms. No connection change. Mango stayed paused and the headset level stayed at 34.

**[Companion 109 and Remote 54](https://github.com/JimmyLeung-GNS/DX340Remote/commit/39244f8e595ded5f5edbcd9d3154d8df09bea3e5).** After a verified return to the top, Companion can follow up to three forward screens per Bluetooth read. It stops on the selected position. Only the last screen includes live controls. The phone checks every intervening position and row key against the list already loaded, including overlaps. **Checking songs…** reports progress in the existing status area. If the 25 s tap deadline passes, an otherwise verified late group may keep the list in place. A fresh tap is required. An individual read timeout, invalid reply, changed screen or lost permission cancels the lookup.

**Software verification.** The first widget test matched the search field and its result by text. The next run found that the platform override was cleared too late. The corrected tests isolate the result label and reset the override before teardown. On Android and iOS layouts at 355 × 740, the rectangle of the filtered song stayed fixed when the status changed from 12 of 65 to 48 of 65 and through the single Play request. Tests also cover repeated labels, missing positions, a gap or changed key in any intermediate viewport, stale actions and replies arriving after the deadline, permission changes or another tap on the same row. The four focused Flutter files ran 379 tests. The complete suite ran 631. Flutter analysis and format checks passed. All 13 focused host tests passed, as did the 187 debug and 171 release host tests. These are separate from physical Bluetooth checks.

**Verified on 109 / 54.** In `d19middle54` the Pixel followed the same 26-swipe route, then returned to **akai ito**. The ten visible labels on the player before the return matched the earlier run. The selected song was outside the previous 21 entries. The screen was off at the tap. It took one read to return to the first page and four more for eight forward screens. The Pixel showed progress at 8, 37, 56 and 76 of 83. One Play request went out after **21,275 ms**. The source showed the intended title and artist playing at 23.28 s. The selected row stayed in place through Pause at 6,174 ms. Five requests saved 1.54 s over the earlier nine in this comparison. This remains a long wait.

**List changed on 109 / 54.** With the DX340 on a different part of Songs (`d19stale54`), the old selection was refused in 1,541 ms. No scroll or Play occurred. The phone showed **List changed** and held the row in place. **Reload Songs** took 5,122 ms. One fresh tap started **accel.** by AAA, absent from all 101 previous entries. Paused at 6,416 ms. Both runs stayed connected with Mango paused and wired level 34.

**Measured on Companion 110 and Remote 54.** In `d19middle110`, the same 26 swipes led to the same ten visible player titles. The Pixel returned to row 83 with the same two identically labelled tracks above it. The DX340 was asleep at the tap. The phone showed 8, 37 and 56 of 83, then the selected title. Four reads requested one Play at **20,895 ms**. **akai ito** by yutori was outside the preceding 101 entries. Observed playback at 23.36 s, stable row, Pause at 6,319 ms, Mango paused, wired level 34, no connection change.

With 110, two matching snapshots of rows and positions at least 450 ms apart are required at each forward step. When the next step is in the same callback, it uses the just-checked screen and refreshes the scroll control. Every new phone request and every Play still requires fresh validation. Five immediate scrolls avoided a duplicate read. The three groups checked eight screens with 37 completed reads (6,622 ms in the tree reader). **No clear improvement in time to playback** over the single run on 109. The difference to send Play was 380 ms and the measured onset of playback state was 80 ms later.

### Apple Music stops with an album open

**Verified on Companion 107 and Remote 51.** We opened an album, put Remote behind Home and let the DX340 sleep. Then we stopped Apple Music. On returning to Remote, the old song controls were gone. **Open Playlists** was available. Tapping Library once started Apple Music and opened Playlists. We let the player sleep again and selected One Night Animal (Live) from AAA. The song was absent from the complete previous 101-entry queue. Apple Music played it and paused at 6,483 ms. No Mango change or phone reconnect occurred. See `d18fromAlbum51` and `sessionEndedOffscreen51`.

### Queue over a scrolled Library

**Failed on Companion 100 with phone 47.** The DX340 was asleep with Queue over the AAA playlist. One offline Library tap from the Pixel advanced through the playlist, section and Downloaded pages under Queue. The three Back steps were recorded at 670, 1,544 and 2,412 ms. The main Library was partially scrolled. Its first visible category was Artists, with the Library heading and Playlists offscreen. The old check stopped there. The phone received `UI_SETUP_REQUIRED` after 8,627 ms and the same Queue still covered Library. The only request was a browse. Both sessions were unchanged and the connection stayed up. See `d18qcheck47` and `queueScrolledFailure`.

**Checked in code.** Two new tests failed before the change. The new logic requires the Library toolbar, its own scroll container, at least two recent tiles and the remaining categories in order when visible. It compares the two consecutive views before the final Back. The check cannot select a tile or use a scroll action from behind the player. The saved screen changed from rejected to recognized on replay. Old snapshots omitted enabled flags, so the replay defaulted those to true. Companion 101 records those flags. The first repeat, `d18qfix101`, stopped before the phone tap because Android assigned a new window ID across the install. Both sessions were unchanged.

**Verified offline with Companion 101 and phone 47.** In `d18qfix101b` all 51 nodes in the Library layer matched the saved failure in path, ID, text, description, class, clickability, selection and scroll directions. The new snapshot included enabled flags. One Library tap closed Queue and opened Playlists. Companion logged the scrolled page and the Back at 628 ms. It had the rows at 3,935 ms and the first reply reached the phone at 6,912 ms. The Pixel opened AAA. After putting Apple Music behind Home and turning off the DX340 display again, the Pixel selected **One Night Animal** (live) from outside the preceding 101 tracks. The song request took 3,538 ms and playback advanced to 6,406 ms by Pause. All nine requests succeeded without a new connection event. The selected row was enabled in the same place at all three checks.

**Verified from the original starting page.** In `d18qfull101` the DX340 was asleep with Queue over the playlist. One Library tap now passed all four steps, including the scrolled page. Back was recorded at 632, 1,571, 2,419 and 3,770 ms. The first Playlists reply arrived in 9,401 ms. After Home and sleep the phone selected **MAGIC** (live) outside the entire previous queue of 101. Apple Music advanced to 6,854 ms before Pause. The song reply took 4,027 ms. All nine requests succeeded on the same connection and Mango stayed unchanged.

**Verified with all shortcuts offscreen.** In `d18qdeep101` we swiped five times in Library, opened Queue and put the player to sleep. Under Queue the adapter found six recent-album subtitles and no category. A single Library tap returned past Queue and scrolled through five distinct views, then opened Downloaded and Playlists. The Pixel received the first result in 10,730 ms. After Home and sleep the phone requested **One Night Animal** (live), absent from the previous 101 songs. The reply took 3,543 ms and playback reached 6,719 ms before Pause. The selected row stayed enabled and in place. Nine more Bluetooth requests succeeded with no new connection event. All three runs used the [same Companion change](https://github.com/JimmyLeung-GNS/DX340Remote/commit/c87ac159579dbb3dac480552940552e2b8d5d77a) and the same installed phone build.

**Verified again on host 107 and phone 48.** In `d18qdeep107` we left Queue over a Library scrolled five times into Recently Added. The phone's single Library request closed the panel and scrolled the grid back four times. The Playlists reply arrived after 9,412 ms. After moving Apple Music to the background and putting the DX340 to sleep, the Pixel selected **One Night Animal** from outside all 101 previous entries. The Play reply arrived after 3,929 ms and Pause showed 6,466 ms. All nine requests succeeded on one connection. The row stayed in place.

### Empty and preloaded playlists

**Empty playlist on wake.** The failed run logged 96 new requests over one connection. The only rejection was the last song. A separate gesture from the phone reopened Playlists and AAA, then selected **MAGIC** outside all 101 previous queue entries. The session advanced and paused at 6,546 ms. In two local round trips, returning through Downloaded reproduced positions 0–7 and the playlist’s first five rows at 1–5. A direct Back could lose the positions. On the JVM the new classifier recognized one saved empty hierarchy and four saved intact ones. These recordings omit enabled flags, which the replay defaulted to true. This verifies classification only. A live empty screen is required to verify automatic navigation from it.

**Verified second selection on host 90 and phone 42.** From the sleeping player the Pixel opened AAA, played **One Night Animal** outside 27 tracks, paused it at 6,771 ms and chose **MAGIC** after the next sleep, outside 101 tracks. The latter tap performed one 2,549 ms read of the intact playlist and one 3,636 ms playback request. The song reached 6,781 ms by Pause. All 15 new requests succeeded. Both rows stayed enabled at their original positions. The host recorded one verification, zero empty pages and zero collection returns.

**First selection after switching sources, host 90 and phone 43.** After restarting Remote offline, the saved approval worked with the player asleep. The first attempt ended when the observer saw Playing with the old title. The requested Mango title had appeared by cleanup. We retained the incomplete observation. On the repeat, the Pixel issued two quick taps in each of two local Music folders. Only the first song was dispatched each time. OPENING VTR reached 5,833 ms and Intro -GOLD SYMPHONY- reached 6,313 ms. Apple Music stayed paused.

The Pixel returned to Apple Music, opened Playlists and AAA, then tapped One Night Animal and MAGIC in quick succession. The earlier-page read failed in 1,923 ms with `UI_UNEXPECTED_SCREEN`. There were **zero Apple playback commands**, no change to either session, and no connection event in 21 requests. The Pixel offered Reload Playlists. The DX340 still showed the playlist with Add Music and no songs when inspected afterward. The precise intermediate screen at rejection was not recorded. After Wi-Fi was restored and a separate offline interval began, a new Library and song selection played One Night Animal outside all 27 preceding entries and paused at 5,658 ms. Three local read-only trials returned from the 15 visible rows of the scrolled list to the original five tracks after sleep.

Host 91 checks a failed previous-page read before any scroll is issued. It requires a verified overlap, two matching observations of the same playlist and a new verified path through Downloaded. The normal return takes no extra read. On the JVM, the recorded five-row header, 15-row continuation and earlier empty screen passed the expected checks. Replaying a saved tree twice is a classifier test. It does not establish that the device will complete the recovery during a live redraw.

**Verified live return to an intact playlist, host 91 and phone 43.** With both devices offline we moved the DX340 from the scrolled AAA list back to its top without changing the phone. The first attempt stopped 81 pixels short and sent no selection. The second reached the header in the original window, without a backward scroll action. With the DX340 asleep, the Pixel selected One Night Animal. Companion recorded one previous-page check, one fresh collection return and zero empty lists. The return took 8,222 ms. One song command followed, for a track absent from the previous 101. Both screens matched and the position advanced to 6,545 ms. The Pixel row stayed enabled at each check. No connection event occurred during the nine requests. This is a deliberate mismatch with the songs present. The rarer Add Music replacement remains separate.

**Phone recovery.** When the native app clears a failed folder request, Remote can have neither rows nor section tabs. Phone 41 offers **Open Albums** or the corresponding section in that space. Tapping Library again also returns to the section. Tests on the Android and iPhone Flutter layouts simulate a restored Albums page, one failed folder request and a deliberate retry. Only a new section read is sent. A fresh connection without a section starts with Playlists.

**Verified deliberate interruption on host 89 and phone 41.** While Remote showed Albums, we manually scrolled Apple Music on the DX340 until the chosen folder was absent. The stale request was rejected and **Open Albums** appeared on the phone. The first observer stopped there because it mistook a mini-player caption for a folder. In a repeat, one tap on **Open Albums** returned the section. Both sessions stayed paused until a new song tap. **Blood on Fire** played to 6,284 ms. Two entries in the previous 101 had the same title in different capitalization. We exclude this case from the outside-queue count. Of 14 new requests on the repeat, only the intended stale browse failed. No connection event intervened.

* **Verified.** Starting with the exact queue left by the failed host 83 attempt, host 84 and phone 37 opened Playlists from sleep in one Library gesture. The four verified Back actions occurred 897, 1,836, 2,740 and 4,087 ms into root navigation. Rows were ready at 7,503 ms. The Pixel received the first page at 9,795 ms. The paused track was unchanged.
* **Verified offline with Now Playing on host 84.** The expanded player initially showed Queue. Tapping the queue button closed Queue, leaving Now Playing visible when the DX340 screen went off. The saved screenshot and public controls establish the actual starting view. The Pixel then opened Library. The first page took 7,079 ms and the automatically loaded second page took 2,503 ms. In the AAA playlist we sent the player to Home and sleep. A single tap on **One Night Animal** returned to Apple Music and selected it outside all 101 preceding queue entries. One `PLAY_ITEM` completed in 3,159 ms. Pause left the expected song at 6,387 ms. A separate host 83 trial from Now Playing selected **MAGIC** outside seven queue entries.
* The original cold-start failures and recoveries are distinct from the panel cases. In each cold-start test the source was paused, deliberately stopped without clearing data and absent from the session list before the Pixel requested Library. The DX340 screen was off at entry and again before the tap. The first section read ended with `APPLE_SESSION_STARTED`. The second, fresh read was automatic. Exactly one song request followed each successful path.

| Host / phone | Cold-start path and selected track | Window through the tap | Prior queue | Paused position |
| --- | --- | --- | --- | --- |
| 75 / 34 | Songs → A・RA・SHI | Replaced, recovered by fresh reads | Outside 101 | 6,458 ms |
| 77 / 35 | AAA, scrolled → Break Down | Replaced, recovered by fresh reads | Already in 101 | 6,564 ms |
| 82 / 36 | Songs, six swipes → Ai o Mitsukete | Same | Outside 101 | 6,076 ms |
| 82 / 36 | AAA, scrolled → Break Down | Same | Outside 101 | 6,303 ms |
| 82 / 36 | AAA 10th Anniversary Best → Blood on Fire | Same | Outside 101 | 6,224 ms |
| 82 / 36 | Favourite Songs → Birthday Song | Same | Outside 27 | 6,633 ms |
| 84 / 37 | Songs, six swipes → Ai o Mitsukete | Same | Outside 101 | 6,481 ms |
| 84 / 37 | Favourite Songs → Birthday Song | Same | Outside 101 | 6,600 ms |
| 84 / 37 | AAA 10th Anniversary Best → Blood on Fire | Same | Outside 7 | 6,460 ms |
| 84 / 37 | AAA, scrolled → Break Down | Same | Outside 27 | 6,981 ms |
| 90 / 42 | Songs, six swipes → Ai o Mitsukete | Same | Outside 101 | 6,394 ms |
| 91 / 43 | Songs, six swipes → Ai o Mitsukete | Same | Outside 101 | 6,248 ms |
| 93 / 44 | Songs, six swipes → Ai o Mitsukete | Same | Outside 101 | 6,324 ms |

**Verified offline after Back on the player.** On host 86 and phone 37, the first request for Playlists took 4,880 ms and the automatic second page took 2,496 ms. Tapping Hallelujah after scrolling the AAA playlist and putting the player to sleep succeeded in 5,348 ms. The source advanced to 6,821 ms by Pause. A previous visit also started Hallelujah and five consecutive choices from that viewport. All seven selections came from outside the immediately preceding 101-item queues. Each produced one song request. The phone row kept the same bounds at all three checks. All seven passed without the extra partial read. Recovery from that precise interruption remains a unit-test result.

**Verified offline with a panel over a scrolled playlist.** Host 86 and phone 37 took four checked Back steps to return from Queue. Playlists arrived in 9,319 ms. The phone reopened AAA, the player went to Home and sleep, and selecting One Night Animal started the expected recording outside 101 entries. It reached 6,894 ms by Pause.

**Verified unavailable lyrics path.** On host 84 and phone 37, the offline request for MAGIC returned `LYRICS_UNAVAILABLE` in 5,183 ms. Apple Music returned to the same playlist. With the player asleep, the Pixel selected BAD LOVE outside the previous 101 entries. The single play request took 4,766 ms and the session advanced to 6,719 ms at Pause. No lyric text was saved. This trial does not establish offline lyric availability.

**Verified from a stopped app on host 90 and phone 42.** A Library tap with the display off brought Apple Music back to Playlists. The Pixel opened Songs and scrolled six times. After the next sleep, one tap on Ai o Mitsukete by Misekai started the recording. The first of 15 requests returned `APPLE_SESSION_STARTED`. Remote issued a fresh read of Playlists in the new session. That read and the other 13 requests succeeded. No on-player Play, refresh or new connection was needed.

**Verified on Companion 107 and phone 49.** In `d18finalDeep49`, the Apple Music process had been stopped and the DX340 was asleep. On one Library tap, the session attached in 3,978 ms. The fresh Playlists request in that session succeeded in 7,142 ms. After choosing Songs and scrolling six times on the phone, the Pixel selected **Ai o Mitsukete** by Misekai outside the entire prior queue of 27. The DX340 was asleep before the selection. The row stayed at the same bounds. The playing position advanced to 6,141 ms at Pause. The interval showed one first-attachment response, 14 successful replies, one selection and no connection changes. Both devices were offline.

## Switching between Music and Apple Music

**Verified on Companion 108 and Remote 52.** In `d18cross52b` we opened the saved player from sleep and tapped two different rows 529–553 ms apart, four times. Each time the first row stayed in place and produced one selection. In Music, OPENING VTR reached 6,024 ms and Intro -GOLD SYMPHONY- reached 6,313 ms. Reloading the folder kept both rows still with the DX340 asleep. In Apple Music, One Night Animal (Live) reached 7,456 ms and MAGIC (Live) reached 7,766 ms. Each was outside its preceding 101 tracks. All 29 requests succeeded offline on one connection. See `rapidSourceChange52`.

**Interrupted observation.** A desktop update stopped `d18cross52` during the last song. We observed MAGIC on the player and later paused it at 191,367 ms, then restored both Wi-Fi connections. The first run lacks a complete phone Pause record and is excluded from the four verified pairs above.

Both attempts below used phone 43. The Pixel relaunched into the existing approval without waking the DX340. Each trial had two fast taps per file pair, starting about half a second apart. Only the first of each pair sent a selection. The app paused the first song before browsing the second album. The second file selection failed in both runs. The earlier song stayed paused.

| Host | First local file | Failed second request | Separate offline return to Apple Music |
| --- | --- | --- | --- |
| 91 | OPENING VTR, 5,996 ms | Intro -GOLD SYMPHONY- returned `UI_UNEXPECTED_SCREEN` in 1,590 ms. The previous folder was still visible. | One Night Animal reached 7,097 ms and MAGIC reached 7,503 ms. |
| 92 | Intro -GOLD SYMPHONY-, 6,024 ms | OPENING VTR returned `STALE_LIBRARY` in 4,474 ms. On later inspection the intended folder was visible with the old paused song. The new wake check had recorded zero reads because Mango inherited the default awake state. | MAGIC reached 7,329 ms and BAD LOVE reached 7,538 ms. |

Each return to Apple Music used a new phone gesture after the failed run and a separate network restoration. Each selected song was outside the preceding 101 entries. One read preceded each selection. The controls stayed enabled and the rows held their positions. There was no new connection event in the measured intervals. The Mango failures are separate from Apple Music’s intermittent issue. A later inspection cannot identify the exact screen during rejection.

**Verified after the wake change on host 93 and phone 43.** We repeated the two-folder trial and then alternated those two albums six times in a second run. Both started by relaunching the Pixel app offline with the DX340 display off. When Mango was the app being resumed, Companion waited for two consecutive readings of the same focused, unobscured Mango window. It then verified the folder and the file as usual. It never repeated a file selection.

| Run | Mango in Internal storage → Music | Apple Music after the folder changes | Successful requests |
| --- | --- | --- | --- |
| `d18cross93` | OPENING VTR and Intro -GOLD SYMPHONY- reached 6,198 and 6,153 ms | One Night Animal and MAGIC reached 7,503 and 7,733 ms | 28 of 28 |
| `d18siblings93` | Six selections alternating the same two files reached 5,993–6,198 ms | One Night Animal and MAGIC reached 7,503 and 7,590 ms | 48 of 48 |

Every selection started with the player display off. Two different rows were tapped in quick succession. Each pair sent exactly one `PLAY_ITEM` for the first row. Both rows kept their positions, the other source stayed paused and each Apple song was absent from all 101 previous queue entries. Neither interval recorded another connection event. The six repeats exercise the transition between folders. They do not add six different tracks to T08.

**Verified Reload folder with phone 44 and host 93.** Remote returned in place on the saved approval. It reconnected again after the phone app was stopped and relaunched offline. In `d18cross44` we used the new title-bar action on the second album. It added one 630 ms folder read, with identical row positions, unchanged paused sessions and the DX340 display still off. OPENING VTR, Intro -GOLD SYMPHONY-, One Night Animal and MAGIC reached 5,850, 6,153, 7,598 and 7,551 ms by Pause. Both Apple selections were outside 101 queue entries. There were 29 successful requests, four selection commands and no connection change.

### From an active song back to the previous album

**Verified offline on Companion 108 and Remote 52.** We stopped Apple Music with a Mango folder open on the phone. In `d18live52`, CALL kept playing while one tap opened Apple Music. Companion reported a new Apple Music session in 3,991 ms. A fresh library read took 8,321 ms. The Pixel showed Playlists and then the selected album. Winter Lander!! was absent from the complete 101-track queue. Choosing it paused CALL at 71,732 ms. Choosing SHOUT & SHAKE in Music paused Winter Lander!! at 44,448 ms. A final Pause and one Apple Music tap brought back Playlists without restarting either song.

The DX340 started asleep at all three selections. All three rows kept their bounds. There were 28 requests including one `APPLE_SESSION_STARTED` response and exactly three selections. No new connection and no sample with both sessions playing in 51 observations. Brief overlap between observations remains unmeasured.

**Verified offline on Companion 107 and phone 49.** In `d18live107`, Apple Music was stopped while the phone showed Gold Symphony. A Pixel tap started **CALL** in Mango. Tapping **Apple Music** while CALL played opened Playlists. The player reported its first session attachment in 4,615 ms and the fresh read succeeded in 7,883 ms. The music continued during browsing. Selecting **Winter Lander!!** paused Mango and started Apple Music. This title was already in the 101-entry queue. Selecting **03. SHOUT & SHAKE.flac** through Music paused Apple Music and started Mango. After Pause, one tap opened Playlists again. The DX340 display was off before each of the three selections.

There were 28 requests, including the expected `APPLE_SESSION_STARTED` response and just three song selections. No new controller connection. None of the 73 samples showed both sessions playing. We saw both paused before the switch to Apple Music. The reverse transition fell between samples. These checks cannot exclude a brief overlap. See `activeSourceSwitches` in the trial record.

The Pixel 9a ran phone 45. Remote started from a stopped process on the saved Bluetooth connection. We opened Music on the phone, stopped the Apple Music process on the DX340 and selected CALL in Mango. With CALL playing and the DX340 screen off, one Apple Music tap opened Playlists. We selected a song in AAA 10th Anniversary Best, switched to Music during Apple playback, chose SHOUT & SHAKE and paused it from the phone. We turned the DX340 screen off before each selection and before the last tap on Apple Music. The wired output stayed at 34. Both devices had no default network at the recorded checks.

| Companion | First visit after stopping Apple Music | Song selected in Apple Music | Last return from Mango |
| --- | --- | --- | --- |
| 93 · d18live45 | One session change at 4.626 s and one fresh read at 7.694 s | Winter Lander!! advanced from 0.235 to 7.535 s | **Failed.** The phone could only offer Open Playlists after 8.610 s. |
| 94 · d18live94 | One session change at 3.929 s and one fresh read at 7.585 s | Blood on Fire advanced from 0.227 to 7.547 s | **Verified.** The first tap returned playable browsing controls. The first page took 7.775 s and its continuation 2.241 s. |

These are individual request durations. Both songs were in their respective prior queues of 101 and 27. The initial `APPLE_SESSION_STARTED` reply triggered a new section read. Neither run needed pairing, Refresh or a song started on the DX340. Both had three song requests for three taps. The previous app paused on each change and no sample showed both sources playing. The position estimates use Android’s last update, elapsed time and speed. We checked the paused positions independently. These measurements cannot rule out a brief overlap between samples or establish audibility.

**Failure retained.** On 93 the last browse reached the host in 416 ms, then failed with `UI_SETUP_REQUIRED`. Apple Music was still on the album. Companion recorded 19 waits and no failed click. The old instrumentation cannot tell whether the control went stale before dispatch or Android accepted a click without leaving the page. Both sources were paused, the Bluetooth connection stayed up and the next explicit Library tap succeeded without moving either track. That follow-up took two reads of 5.777 and 2.649 seconds.

**Change verified on 94.** The previous code recorded a pending Back before checking the live control. A failed lookup could spend the entire budget waiting for a screen change. The new code waits for two focused observations of the first control, checks the live Navigate up child of the unnamed button, then records dispatch immediately before the click. A stale lookup can be sampled again. An issued click still needs a verified destination before the next step. On the measured return the host waited twice, navigated out of the album at 1.622 s and out of Albums at 2.854 s, opened Playlists at 4.138 s and read the rows at 5.216 s. Those are offsets within Companion. The Pixel's history had 28 requests after authorization and zero connection changes.

**Eight further returns verified on 94 and 45.** In `d18resume94b` we left three different AAA albums open, alternated the phone between Music and Apple Music, brought Mango to the front on the DX340 and put its display to sleep. Every Apple Music tap reopened Playlists. It took a median 6.874 seconds for the initial phone read and at most 7.042 seconds. Each trace showed one wait before the first control and two toolbar actions before Playlists. None recorded a stale lookup. Across 64 reads and 16 source switches we found no error, playback change or new connection. An earlier setup script expected a different accessibility label for the Library tab and stopped before any navigation.

### Leaving the Library tab in Apple Music

**Failed on 94 with phone 45.** After the previous Playlists visit we selected Home in Apple Music, leaving the same window visible, and turned off the DX340 screen. The Pixel still displayed enabled playlists. Its first Library tap sent no browse request. The screen inspector found no resumed activity while the player was asleep. The saved screen and Companion diagnostic show that the player had retained the previous controls. In a separate attempt without refreshing, opening the AAA playlist woke the player on Home, returned `UI_UNEXPECTED_SCREEN` in 1.538 seconds and disabled the rows on the Pixel. A later Library tap from Search succeeded. All tracks remained paused and the connection stayed up.

**Changed in 95.** The Home screen had seven top-level containers. Search looked like an album. Neither container count reliably identified a change of tab. A complete five-tab bar with exactly one different tab selected can now retire the matching live page. As with Queue, this requires two observations in the same focused Apple Music window. It reads only resource IDs, widget classes, selected and clickable states. Missing tabs, a partial redraw, duplicate IDs or a conflicting selection cannot trigger this check. It never wakes a screen or sends a click. The next explicit Library tap requests fresh controls.

**Verified on 95 with phone 45.** From a live Playlists page we left the DX340 on Home, then Search, then the top-level Library screen on separate visits. With the display off at each tap, Library on the phone reopened Playlists on all three. The initial phone reads took 6.284, 6.240 and 5.248 seconds. The first two selected Library and waited for a verified parent after Back. The third selected Downloaded. Eight reads including the initial setup and continuations all succeeded on the same connection. Both sessions stayed paused. On Home, an additional diagnostic verified that Companion had already retired the previous page before the player went to sleep.

**Verified through selection on 95.** We repeated the Home case with the player asleep. This time we used the recovered Playlists page to open AAA. After returning the DX340 to Android Home and putting it back to sleep, one tap on the first row started **One Night Animal – AAA DOME TOUR 15th ANNIVERSARY – thanx AAA lot (Live)**. This recording was absent from all 27 preceding entries. All nine requests succeeded, with one Play item and no change of connection. The title, artist, Pause control and advancing position matched on the player and Pixel. The song remained enabled in the same position through Pause at 6,980 ms. Mango stayed paused at 6,895 ms.

**Verified after stopping Apple Music.** In `d18deep45` we observed the Apple session disappear. The DX340 was asleep and the Pixel had no active Apple track. One Library tap handled the session change and opened Playlists. We opened Songs and swiped six times. At selection, the player's visible list was already ahead of **Ai o Mitsukete** by Misekai. That recording was absent from the complete previous queue of 101. With the player asleep, one tap returned to the requested row and started the right recording from Artrium. It reached 6,470 ms by Pause and its phone row stayed usable in place. Of 15 requests the only error was the expected `APPLE_SESSION_STARTED` on the original section read. No controller connection changed.

### Finding Downloaded after scrolling in Library

**Failed on Companion 95.** From the Songs list we returned to Apple Music’s main Library and scrolled down twice into Recently Added. With the Downloaded shortcut now off screen we turned off the display and tapped Library once on the Pixel. The request ended in `UI_SETUP_REQUIRED` after 8.286 seconds. The phone offered Open Songs. Companion waited 21 times for navigation to become possible. The player stayed on the same grid.

**Mixed result on 96.** The update kept the same eight visible subtitles. A single offline Library tap from sleep returned an enabled AAA row in Playlists. Android reported two accepted backward scrolls and the phone’s first read took 7.383 seconds. With six initial swipes the four permitted scrolls ran out. Downloaded remained off screen and the phone offered Open Playlists after 9.092 seconds. Both sessions were unchanged and no connection event occurred in either attempt.

**Verified returns on 97.** The first read from where 96 had stopped took 6.945 seconds. From the top we repeated all six swipes, reaching the same visible subtitles as before. The player took six backward steps. It read the first rows after 7.739 seconds of navigation and the Pixel received the first reply in 9.839 seconds. A single Library tap produced an enabled AAA playlist. The separate Recently Downloaded grid also worked after two swipes. It had a Back control and no visible section choices. Companion used Back, returned to Downloaded and read Playlists in 6.811 seconds. The two grids need different handling.

**Failed on 97 from Home.** We repeated the six swipes, chose Home in Apple Music and turned off the player display. One Library tap returned to Library, took six backward steps and tapped Downloaded at 7.151 seconds. The DX340 showed the correct Downloaded headings, but the request ended before opening Playlists. The phone received `UI_SETUP_REQUIRED` after 9.659 seconds and offered Open Playlists. There was no loss of Bluetooth or change to either session.

**Failed on 98 from Home.** The player now treated the recognized, focused grid as proof that it had entered Library. It still checked the live Downloaded shortcut separately. On another six-swipe repeat it opened Playlists after 8.687 seconds of navigation. The phone received `UI_ACTION_TIMEOUT` at 10.841 seconds before any usable rows could be returned. The DX340 showed Playlists and the Pixel still offered Open Playlists. The previous phone’s 12-second reply window limited how long Companion could wait.

**Compatibility check on Companion 99.** Phone 45 did not request more time. One Library tap from sleep after two initial swipes returned Playlists with an enabled AAA row. The initial read took 7.510 seconds. Companion reported `gridReturn=false`. We installed phone 46 in place. A USB screen capture failed during setup for the first attempt (`d18home99`). Both sessions were unchanged, the network settings were restored and the phone’s two reports showed zero new requests. A second setup stopped before any requests because the script expected a visible Library heading. The main Library was slightly scrolled, with Downloaded and Recently Added both visible. The revised setup checks the selected Library tab, shortcut, Recently Added heading and New Playlist toolbar in this case. Both setup interruptions are excluded from the Bluetooth trials.

**Verified on Companion 99 and phone 46.** Both devices supported the [section timing option](../../protocol/specification.md#optional-apple-music-ui-assisted-browsing). From Apple Music Home with six swipes in the saved main Library, one Library tap on the Pixel switched tabs and took six confirmed backward steps. The player opened Playlists after 8.528 seconds and prepared the rows in 9.422 seconds. The Pixel’s first request completed in 11.529 seconds, followed by a 2.579-second continuation. The AAA row was enabled. The Bluetooth report had no new connection event, the audio level stayed at 34 and neither session moved. The player uses the additional time only for distinct verified grid views. The maximum is eight scrolling actions in one request. Longer returns may require another explicit tap.

**Verified through playback after eight swipes.** We left Apple Music on Home again with the main Library farther down. The player took seven backward steps and read the rows in 9.198 seconds. The phone received the first Playlists page after 11.306 seconds. From the AAA playlist we put Apple Music behind Android Home, turned the DX340 display off again and tapped the live recording of **One Night Animal** once on the Pixel. The song was absent from the complete previous 101-entry queue. It appeared on the player and phone, the active session advanced from zero to 6,438 ms and the Pixel paused it. The same enabled row remained in place at all three checks. One song request, one pause and seven other reads succeeded on the same connection. Mango stayed paused at the same position. See `afterScrolledHome` in the linked record.

## Twenty files in Music

**Verified offline on Companion 107 and Remote 51.** In `d18music51`, with the display asleep before each choice, the Pixel selected the same 17 FLACs and three WAVs across four folders listed below. All 20 file, title, artist and album checks passed, including distinct WAV and FLAC recordings titled **白日夢**. Mango advanced to 5,993–6,633 ms by Pause. Each chosen row stayed enabled and in place at all three observations. The initial Music listing and subsequent folder navigation worked from sleep. Apple Music stayed paused, including when the Pixel reopened Playlists at the end.

After the saved connection returned, all 77 requests succeeded without a connection change. The 11 Music folder replies took 326–1,278 ms. Selection replies had a median of 3,189.5 ms. The first WAV after switching artists was the slowest, with a 9,980 ms selection reply and the first matching active session seen after 10.86 s from the PC starting the phone tap. This separate observation includes device input and polling. See `mangoFiles51`.

**Verified offline on Companion 107 and phone 49.** The Pixel opened each folder with the DX340 display off and sent 20 selections in the order below. All 17 FLACs and three WAVs played with matching title, artist and album. Positions advanced from zero to 5,993–6,807 ms at Pause. Every selected row stayed enabled at the same bounds before, during and after playback. This included returning to the first file in Gold Symphony, opening WAY OF GLORY and selecting its first row, **01. OPENING VTR.flac**. Both versions of **白日夢** matched their respective recordings. Apple Music remained paused, including when its Playlists reopened from the Pixel.

All 77 requests in `d18music107` succeeded on a single Bluetooth connection after launch. The 11 Music folder reads took 353–1,181 ms. Selection replies took a median 3,234 ms. The longest took 10,003 ms for the first WAV after changing artists. There was no duplicate selection. See `mangoFiles107` for each observation. This covers Internal storage → Music and playback through Mango. Mango’s own playlists and files on removable storage have separate scope.

**Verified offline on host 93 and phone 44.** Remote restarted with Apple Music selected and the player asleep. Only HELLO and AUTHORIZE preceded the new report. From **Library → Music**, the Pixel selected 17 FLACs and three WAVs through Mango. All 20 filenames, tracks, artists and albums matched. Apple Music remained paused. Each file began from a sleeping DX340 with its music app brought forward for playback. The source position went from zero to 5,993–6,633 ms by Pause. The selected file stayed enabled with identical bounds before, during and after playback.

| Folder under Internal storage → Music | Checked files | First choice |
| --- | ---: | --- |
| AAA → Gold Symphony | 9 FLAC | 02. CALL |
| AAA → WAY OF GLORY | 4 FLAC | 01. OPENING VTR |
| Tayori → 1st Live | 3 WAV | 01. Intro |
| Tayori → LIVE TOUR “magic” | 4 FLAC | 01. envision |

The WAV and FLAC versions of **白日夢** were checked against separate albums. The 11 local folder reads took 154–665 ms each. The median selection reply took 3,041 ms, rising to 10,137 ms for the first WAV after changing artists. The Pixel opened Apple Music’s playlists again without starting a song. All 77 requests succeeded, including 20 selections, 20 state reads and 20 observed pauses. No connection change, volume command or retry. See `mangoFiles` for each check. Mango’s own playlists, arbitrary folders and SD-card file selection are separate.

**Repeated on Companion 101 and phone 47.** In `d18music101`, all 20 of the same files played through Mango offline with the DX340 asleep before every selection. We checked the filename, recording, artist, album and visible controls. Each row stayed enabled and at the same position before, during and after playback. The positions advanced from zero to 5,993–6,807 ms at Pause. Apple Music remained paused and its Playlists returned on the Pixel after the last file.

All 77 requests succeeded with no new connection event. The 11 folder reads took 335–1,170 ms. The median selection reply was 3,177.5 ms. Moving to another artist was slower. The first WAV selection reply took 10,206 ms with the first matching Playing observation 10.97 seconds after the test started its tap. This is a sampled upper bound. No sound timing was measured. See `mangoFiles101` in the linked record.

## Changing Bluetooth output

**Verified with Companion 108 and Remote 52.** During `d18finalRoute52` the Windows receiver connected while both apps were paused. The phone reported 50 for Bluetooth and the DX340 display stayed off until the Pixel opened Albums. We opened AAA 10th Anniversary Best and disconnected the receiver. After the wired output returned to 34, we let the player sleep. From the same album a single tap played **Blood on Fire** and Pause stopped it at 7,437 ms. The title was present in the previous 101 entries. All nine requests succeeded. There were no controller reconnections, level changes by Remote or PC volume or mute changes. Windows received no test playback.

Mango changed from paused at 6,895 ms to **Stopped** at zero by the first connected sample. In `d18finalRestart52`, the phone showed **Restart** and explained the loss of position. Restart took 3,199 ms and Pause took 498 ms. SHOUT & SHAKE advanced from zero to 6,721 ms. The player stayed asleep through both source switches and both commands. Apple Music stayed at 7,437 ms. This tests a paired Windows receiver with Wi-Fi available. The original audio accessory and a walking test remain separate.

**Verified with Companion 107 and phone 49, using the Windows receiver.** While Apple Music was paused at 9,771 ms and Mango at 6,721 ms, the receiver connected and Remote showed the read-only Bluetooth level of 50. On the Pixel we opened Albums → AAA 10th Anniversary Best. After the receiver closed and the wired output returned to 34, the DX340 went to sleep. One tap in the same list started **Blood on Fire**. It reached 7,798 ms at Pause. This title was present in the previous 101 entries. All nine new requests succeeded without a manual refresh, a new controller connection, a volume command or a change to Windows volume or mute. See `windowsRoute49`. The disc heading was visible at playback, and no late heading recovery was counted. No audio was played through Windows.

**Stopped source on receiver release.** Mango lost its previous position and reported **SHOUT & SHAKE** stopped at zero. The Pixel showed **Restart** and explained that it would play from the beginning. Restart was observed in 3,234 ms, then Pause in 608 ms at a position of 6,721 ms. This happened to match the earlier paused reading. The stopped and playing samples show a restart from zero. The display stayed off through both source switches, Restart and Pause. Apple Music stayed at 7,798 ms and the controller stayed connected. See `windowsRestart49`.

**Failed on host 106 and phone 48.** With the Windows Bluetooth receiver connected, the Pixel opened Albums and **AAA 10th Anniversary Best**. The fourth successful read showed five tracks. The next automatic scroll failed with `STALE_LIBRARY` in 357 ms. The Pixel disabled the displayed rows and Play first song. There was no playback request. The two app processes and single control connection survived, and Apple Music stayed paused at 6,672 ms. The album change is detailed [below](#a-disc-heading-appears-after-the-album-opens). Nothing establishes the receiver as its cause.

**Verified on host 107 and phone 48.** Starting with the player display off, the Pixel showed 50 read-only on Bluetooth audio, opened the same album during the connection and retained the usable rows after release. The wired level returned to 34 automatically. With the display asleep again, one selection of **Blood on Fire** from the retained rows started the expected recording, absent from the previous seven entries. The DX340 screen showed the matching title, artist, album and mini-player Pause. The position advanced to 7,416 ms by Pause. Eleven requests succeeded with one selection, no new connection and no volume command. No change to Windows volume or mute. The disc heading was already present, so this repeat did not exercise the late-heading code.

**Verified on both pairs.** Mango stopped at zero on receiver release. The Pixel offered **Restart** for **白日夢**, played the same track from the beginning, paused at 5,513 ms on host 106 and 6,895 ms on 107, then selected Apple Music again. The DX340 did not wake during those four commands. The paused Apple position stayed unchanged in each run. The old Mango position was lost.

**Verified on host 93 and phone 44.** The approved phone stayed connected while a paired Windows PC received the Bluetooth audio connection. Apple Music and Mango stayed paused at 6,894 and 6,153 ms while connected. The Pixel showed the new level of 50, read-only, and opened Albums → AAA 10th Anniversary Best. After the PC disconnected, the wired level returned to 34 automatically. With the DX340 display off, the Pixel played **Blood on Fire** from the same open album, with no manual refresh. The session reached 7,469 ms by Pause. All nine new requests succeeded, including one selection. One of the preceding 101 entries was titled **BLOOD on FIRE**, so this does not count as an outside-queue choice.

**Mango stopped on that disconnect.** Its position fell to zero. In a separate phone test after pausing Apple Music, the Pixel switched to Mango, showed **Restart**, and explained that it would play from the beginning. One Restart on **白日夢** from the magic tour received a confirmed reply in 3,024 ms. Pause was confirmed in 366 ms at a position of 6,721 ms. The Pixel then switched back to Apple Music, still at 7,469 ms. The DX340 did not wake during those four requests. No new connection or volume change. This checks the stopped state through the media session and the phone. It does not recover Mango’s lost position.

**Verified with a Windows receiver on host 90 and phone 42.** The DX340 was asleep and both players were paused. A second Bluetooth connection changed the reported output to A2DP at 50. The Pixel showed 50 with volume controls read-only. The phone opened Albums and AAA 10th Anniversary Best while the receiver was connected. Both sources stayed paused the entire time it was connected.

After disconnecting the receiver the headset returned at 34. With the DX340 asleep, the Pixel used that same list to start **Blood on Fire** outside all 101 previous queue entries. The Apple session advanced to 7,364 ms by Pause. All nine new requests succeeded. No new controller connection, volume command or change in the receiver's volume or mute state occurred. The test used the normal network settings. It did not play audio through Windows or test the original street accessory.

## Changing songs during active playback

**Verified on Companion 108 and Remote 52.** In `d18flow52` the Pixel started Blood on Fire from sleep and changed songs seven more times without a Pause between selections. It chose Winter Lander!!, Friday Party (15thbest), Koe, Fleeting Girl, Birthday Song, One Night Animal (Live) and MAGIC (Live). Four choices were outside their respective queues of 27, 73, seven and 101. For every choice, the DX340 screen was off before the tap and the phone kept the same enabled row in place during playback.

All 43 Bluetooth requests completed without reconnecting. They included 26 reads of the library, eight selections, eight state reads and a final Pause. Every matching Apple Music session advanced between two samples. Positions while playing use the source session’s timestamp and speed. The final paused reading for MAGIC was 9,770 ms. Mango did not change. See `activeSongChanges52`.

**Verified on Companion 107 and phone 49.** In `d18finalFlow49`, the Pixel started **Blood on Fire** and changed to **Winter Lander!!** from the same album, then **Friday Party (15thbest)** from a different album. During playback it opened Favourite Songs and selected **Koe**, **Fleeting Girl** and **Birthday Song**, then the AAA playlist for **One Night Animal** and **MAGIC**. Friday Party, Koe, One Night Animal and MAGIC were absent from all 27, 73, 7 and 101 preceding entries respectively. The display was off before every selection. After the first tap, the previous track was still playing before each subsequent tap.

The matching source sessions advanced in all eight cases. The selected rows stayed in place and Mango stayed paused. Session position estimates advanced by at least 7.7 seconds before the next selection. The final Pause reading was 9,771 ms. All 43 requests succeeded offline on one connection, with 26 reads of the library, eight song requests, eight state reads and one Pause. See `activeSongChanges49`.

**Verified on host 107 with phone 48.** In `d18stream107` the Pixel made eight selections offline. After starting **Blood on Fire**, it changed songs seven times during active playback, including a different album, Favourite Songs and the AAA playlist. All eight titles and artists matched on the source and phone. Each phone row stayed enabled at the same bounds. The display was off before each selection. Five choices were outside the complete previous queue, including **Blood on Fire** and **MAGIC** outside 101 entries each. The control log contained 26 library reads, eight Play requests, eight state reads and one Pause. All 43 completed successfully without a new connection. The playing positions advanced in every case using the session position, elapsed time and speed. The actual pause reading for the last track was 9,580 ms.

**Verified with host 93 and phone 44.** In `d18stream93` the Pixel chose **Blood on Fire** from AAA 10th Anniversary Best, then **Winter Lander!!** from the same list. While playback continued, it opened a different album, selected **Friday Party (15thbest)**, opened the AAA playlist and selected **One Night Animal** followed by **MAGIC**. The DX340 display was off before each choice. We confirmed each title on the source and on the phone. The last three titles were absent from all 27, 73 and 101 preceding entries respectively. Mango stayed paused. All five phone rows stayed enabled in the same positions.

All 29 new replies succeeded on one connection. They covered 18 reads of the library, five song selections, five state reads and one final Pause at 9,876 ms. The first four songs were replaced while playing. Their position estimates use the playing session’s reported speed, update time and elapsed time. Only the last song has a separate paused position. No audio measurement was made.

## Repeated offline selections over Bluetooth

**Verified on Companion 109 and Remote 54.** The Pixel started all 20 tracks from sleep in `d19mx54`. We checked all 20 source screens, the titles and artists in the sessions, advancing position and the responses to Pause (6,197–6,894 ms). Each tap selected the expected song once. The phone kept the row enabled and in place. Seven were absent from the entire queue immediately before selection, including **Kuchibirukara Romantica** and the live **MAGIC** outside 101 entries each. No change in connection, Mango or headset level. Four playlist checks, no page retries.

The same-session reports `d19stale54end` and `d19mx54rep` yielded the following 100 successful requests. A quick Bluetooth acknowledgement can still be followed by several seconds of waiting for the app to read the player’s screen. These timings cover each request separately and exclude the time until sound.

| Remote 54 operation | Requests | Bluetooth write response, p95 | Applied reply, median | Applied reply, p95 |
| --- | ---: | ---: | ---: | ---: |
| Browse | 40 | 149 ms | 2,091.5 ms | 4,800 ms |
| Select song | 20 | 109 ms | 4,354.5 ms | 5,254 ms |
| Get state | 20 | 56 ms | 261.5 ms | 362 ms |
| Pause | 20 | 92 ms | 454.5 ms | 501 ms |

**Verified on Companion 108 and Remote 53.** In `d19mx53` the Pixel selected three songs from each of five albums, then three from Favourite Songs and two from the AAA playlist. All 20 matched the requested song and artist. Each selection started from sleep with both devices offline. Seven were outside the full previous queues. The first and last were absent from 101 entries each. We checked Apple Music on the DX340, observed advancing playback and paused at 6,197–6,898 ms. The selected row stayed enabled and in place before, during and after playback. The player returned a checked, fresh list for each choice. No change to Mango or the headset level.

The same-session exports `d19stale53end` and `d19mx53rep` contained 100 new, successful requests and no connection change. There was one selection per tap. The two reports straddle the completed offline run. Four playlist choices included an additional read. The counters in the JSON are cumulative. Playlist checks went from six to ten. The single earlier page read retry stayed at one. The intervals below cover each individual request through its reply. They exclude any preceding reads and do not measure audio onset.

| Remote 53 operation | Requests | Bluetooth write response, p95 | Applied reply, median | Applied reply, p95 |
| --- | ---: | ---: | ---: | ---: |
| Browse | 40 | 137 ms | 2,048.5 ms | 4,744 ms |
| Select song | 20 | 103 ms | 4,643 ms | 5,233 ms |
| Read state | 20 | 57 ms | 240 ms | 278 ms |
| Pause | 20 | 89 ms | 419.5 ms | 484 ms |

**Verified on Companion 107 and Remote 51.** In `d18mx51` we selected 15 songs from five albums and five songs from two playlists. All 20 started the correct recording from a sleeping player. Seven were absent from their full previous queues, including **Kuchibirukara Romantica** and the live **MAGIC** outside 101 entries each. The selected row was enabled and in the same place before playback, during playback and after Pause in all 20 cases. Apple Music advanced from zero to 6,197–6,838 ms by Pause. Mango remained paused. There were four extra playlist checks and no empty playlist observation.

Comparing the phone report after `d18deep51` with the end of this run showed 100 successful requests and no connection change. Each tap produced one selection. These intervals measure the phone request through its reply. A tap may also require a separate read while the phone verifies a row.

| Remote 51 operation | Requests | Bluetooth write response, p95 | Applied reply, median | Applied reply, p95 |
| --- | ---: | ---: | ---: | ---: |
| Browse | 40 | 291 ms | 2,428 ms | 5,011 ms |
| Select song | 20 | 154 ms | 4,356.5 ms | 5,539 ms |
| Read state | 20 | 103 ms | 586.5 ms | 682 ms |
| Pause | 20 | 167 ms | 602.5 ms | 774 ms |

**Verified on Companion 107 and phone 50.** In `d18mx50` the Pixel opened five albums and two playlists. All 20 selections started the requested recording from sleep. Seven titles were outside the complete previous queue. The last was **MAGIC** from the AAA playlist, absent from 101 preceding entries. The position advanced from zero to between 6,328 and 7,068 ms by Pause. Mango stayed paused. All 20 phone rows stayed enabled in the same positions at the three checks. Four playlist checks occurred, taking the count from 12 to 16. None observed an empty playlist.

We compared the idle phone report after `d18radio50` with the end of this run. All 100 new requests succeeded on the same connection with one selection per tap. The median selection reply took 4.70 s. The four playlist taps with an additional read took 4.93–5.42 s from that read to the playback reply. The phone waits for screen checks and fresh controls, so reply time and time to first sound measure different things.

| Phone 50 operation | Requests | Bluetooth write response, p95 | Applied reply, p95 |
| --- | ---: | ---: | ---: |
| Browse | 40 | 258 ms | 4,978 ms |
| Select song | 20 | 164 ms | 5,686 ms |
| Read state | 20 | 151 ms | 684 ms |
| Pause | 20 | 158 ms | 711 ms |

**Verified on Companion 107 and phone 49.** In `d18mx107` all 20 selections from five albums and two playlists played offline. The display was off before each tap. Seven titles were absent from the complete preceding queue, including **MAGIC** against 101 entries. All 20 rows stayed enabled at the same bounds before playback, while playing and after Pause. The playing position was zero at the initial sample and reached 6,172–6,866 ms at Pause. Mango stayed paused. Apple Music was still fully populated during the four playlist checks, one before each of the three Favourite Songs taps and one before the second AAA tap. This repeat did not reproduce a transient empty playlist.

All 100 requests on the existing Bluetooth connection succeeded. There were 40 browse requests, 20 selections, 20 state reads and 20 pauses. For the 20 selections the median write acknowledgement took 135 ms and the median reply took 4.74 seconds. The slowest reply took 6.14 seconds. These times start at the request and exclude any preliminary page check. For the four playlist taps with a wake check, the read took 2,367–2,488 ms. From the start of that read through the playback reply took 5,008–5,854 ms. No second selection or manual refresh was needed.

**Verified on host 93 and phone 44.** All 20 choices from five albums and two playlists played in Apple Music, with the DX340 display off before every choice. Seven were absent from the entire preceding queue. These included **Kuchibirukara Romantica** and **MAGIC** against 101 tracks each. The reported position went from zero to 6,284–6,946 ms by Pause. Every selected row stayed enabled and in place before, during and after playback. These are three observations per track, not an animation measurement.

**The earlier failure recurred and recovered.** On the ninth choice, **Winter Lander!!**, the interrupted selection and recovered selection counters each increased from zero to one. The player issued fresh controls and the position advanced to 6,545 ms. There was one selection request. For the final song in the AAA playlist, the extra read validated the intact track list in 1,764 ms. This test did not reproduce a second empty playlist on the patched build.

The same report grew from 75 to 172 entries without eviction or connection changes. All 97 new requests completed successfully, including exactly 20 song choices. The median selection reply took 4,520 ms including verification. The table measures the phone’s requests, not time to first audio.

| Operation | Requests | Last Bluetooth write response, p95 | Applied reply, p95 |
| --- | ---: | ---: | ---: |
| Browse | 37 | 193 ms | 4,385 ms |
| Select song | 20 | 106 ms | 5,166 ms |
| Read state | 20 | 59 ms | 332 ms |
| Pause | 20 | 97 ms | 507 ms |

**Verified on host 90 and phone 42.** The Pixel selected 20 songs from five albums and two playlists. All 20 played offline from a sleeping DX340 with the Companion window closed. Six were outside the immediately preceding queue. In the last case **MAGIC** was absent from all 101 entries. Every row kept the same bounds and remained enabled at each check. All 20 updates issued fresh controls. The source positions went from zero to 6,273–7,002 ms by Pause. The trial checks settled row positions and does not measure every animation frame.

The same connection report grew from 19 to 116 requests, with no evictions or new connection events. All 97 new results were applied, including 37 library reads, 20 distinct song dispatches, 20 state reads and 20 confirmed pauses. The median completed song reply including page verification took 4,842 ms. The second tap in AAA checked the intact page in 2,378 ms before issuing one selection. The timing below measures requests on the phone, excluding tap handling. The end of a request can occur well after the song begins.

| Operation | Requests | Last Bluetooth write response, p95 | Applied reply, p95 |
| --- | ---: | ---: | ---: |
| Browse | 37 | 549 ms | 5,067 ms |
| Select song | 20 | 170 ms | 5,807 ms |
| Read state | 20 | 140 ms | 680 ms |
| Pause | 20 | 199 ms | 823 ms |

The 549 ms browse write misses the 500 ms target. Keep library latency and the T04 transport test separate. Host 90 and phone 42 also completed the earlier two-choice check above, outside this set of 20.

**Failed follow-up on host 86 and phone 39.** All 20 source tracks and paused positions matched. Checking the Pixel report revealed one error among the 20 selections. Song nine, **Winter Lander!!**, was playing on the DX340 with Pause available on the phone. Its position advanced from 0 to 6,545 ms. The Album row stayed in place but was disabled on both subsequent checks. The other 19 rows were usable. No connection change was recorded. The JSON keeps this run separate under `failedSelectionRun`. Later runs also check each row’s enabled state and whether the host issued fresh controls, in addition to both screens and the report.

**Verified on host 84 and phone 37.** All 20 selections from five albums and two playlists started the expected recording. The player display was off at each tap. Each selected row kept exactly the same bounds before selection, while playing and after Pause. This checks settled positions. It does not measure every animation frame. Seven tracks were absent from the immediately preceding full queue, including two checks against all 101 entries.

* The same Pixel connection report grew from 27 to 123 requests. All 96 new entries were successful applied results for Apple Music, with 36 library reads, 20 song dispatches, 20 state reads and 20 observed pauses. No new connection event, eviction, duplicate selection, queue skip, source change or volume request.
* Paused positions were 6,110–6,894 ms after a playing sample at zero. The median completed song reply took 4,563 ms, including the check that keeps the next row actionable. This differs from the time music actually starts.
* An earlier run on host 77 and phone 35 also passed 20 choices in two groups. The test tool first stopped at the heading for Favourite Songs, before tapping a song. It now compares normalized headings. The player adapter still checks the two actual non-breaking spaces in the specific pinned playlist. The older run had 101 applied results including 41 library reads. Its observations stay separate.

**Repeat this test.** Start from a paused Apple session with the wake and Apple Music options enabled. Turn off Wi-Fi and verify both default routes are absent. For each case in `offlineSelectionRuns`, open the listed collection on the phone, record the entire preceding queue and turn the player display off. Tap the named row once. Inspect both screens, the other source, output and active session. Pause from Remote and compare position and row bounds. Export the connection report before and after, checking the same instance and unchanged overlapping entries. Restore the original networks and verify both source states.

### Favourite Songs after the first selection

**Failed on Companion 99 and phone 46.** In `d18mx46`, the Pixel started and paused 16 downloads in sequence, including five outside the preceding queues. The seventeenth tap requested **Fleeting Girl** by Misekai. The DX340 woke to the same Apple Music window and the same Favourite Songs header. All seven issued rows had disappeared. The player showed **No Songs Added**. The phone disabled the old list and offered Reload Playlists. The 79th Bluetooth request returned `STALE_LIBRARY` after 1,871 ms with no dispatch. Both sessions were unchanged, with **Koe** paused at 6,672 ms and the headset level at 34. There were zero new connection events. We stopped this run and restored both Wi-Fi settings.

**Read-only reproduction of the page shape.** In `d18fav99` the adapter opened Downloaded → Playlists, read forward and back, and opened the pinned Favourite Songs. The first view exposed positions 1–5 with a playlist check available. The next view contained 1–7, with the same header, a count of seven and a duration of 31 minutes. Apple Music still offered a backward action. This complete view lacked the playlist check. The previous test had recorded zero such checks. The earlier empty-list recovery recognized Add Music and had no rule for the distinct Favourite Songs message.

**Adapter check on Companion 100.** The same offline read in `d18fav100` advertised the check for both views. A local replay of the captured public screens matched the exact control fingerprint from the failure. The updated validator recognized the failed screen as empty and all four top and full views from builds 99 and 100 as intact. It matched the visible owner locally. Local debug snapshots did not record whether a node was enabled. The replay assumed enabled nodes, while live checks read the actual flags. No account label or raw capture is included in this report.

**Verified on Companion 100 with phone 47.** In `d18four100` the installed pair repeated selections 15–18 with the DX340 asleep before each tap. The Pixel opened the album, started **NEW**, then opened Favourite Songs and played **Koe**, **Fleeting Girl** and **Birthday Song**. Their paused positions were 6,302, 6,329, 6,581 and 6,371 ms respectively. The phone retained the exact row positions and enabled controls throughout. All 25 Bluetooth requests succeeded without a new connection event. The last two selections each began with a fresh verification of all seven rows, taking 2,169 and 2,102 ms. Neither needed an empty-screen return. Each tap sent one play command. The source, artist, progress and Pause control were verified. These are observed playback results.

**Verified on the same installed pair in the full run.** In `d18mx100` the Pixel selected all 20 downloads on five albums and two playlists from a sleeping DX340. Seven were missing from their entire preceding queues, including **MAGIC** from a queue of 101. The paused readings were 6,371–7,195 ms. Each selected row had the same bounds and stayed enabled before the tap, while playing and after pausing. Mango stayed paused. All 99 additional Bluetooth requests succeeded on one connection. They comprised 39 reads of the library and 20 each for selection, state and Pause. The median reply for a selection was 5,004 ms, excluding any earlier library read.

The checks before **Fleeting Girl**, **Birthday Song** and **MAGIC** took 2,426, 2,563 and 2,067 ms respectively. The first two checked the complete short list. The third checked the top of a longer playlist. On selection 17 the title and artist matched and **Fleeting Girl** reached 6,497 ms. The counter rose from two prior checks to five, with no empty screen in this run. The earlier failure, the offline replay of its screen and successful device runs are distinct evidence.

**Verified on Companion 101 with phone 47.** In `d18mx101` all 20 selections played offline from a sleeping player across the same five albums and two playlists. Seven were outside their entire previous queues, including **Kuchibirukara Romantica** and **MAGIC** against 101 tracks each. Positions advanced from zero to 6,256–7,214 ms by Pause. All 20 selected rows stayed enabled with the same bounds at each check. Mango remained paused. All 99 requests completed without reconnecting, including 39 library reads and 20 each for selection, state and Pause. The median reply for a song request was 4,589.5 ms, excluding the preceding library read.

| Later selection | Playlist check | Song request | Additional interrupted reads |
| --- | ---: | ---: | ---: |
| Fleeting Girl | 2,379 ms | 3,344 ms | 0 |
| Birthday Song | 2,402 ms | 3,258 ms | 1 |
| MAGIC | 2,156 ms | 4,132 ms | 0 |

The interrupted tree counter rose by one between the Fleeting Girl and Birthday Song samples. Each tap had one song command. The three checks found populated lists and did not need to navigate back through Downloaded.

**Read-only return through Downloaded.** After that run, `d18reread101` opened Playlists, Favourite Songs and its final page once, then repeated the three local adapter reads three times from the footer. The eight folder rows, five initial tracks and seven final tracks matched at the same positions with the same page fingerprints. The four passes issued 104 distinct controls. The sums of the three read durations were 6,962, 7,096 and 6,727 ms on the returns. Both sources stayed paused. This tests the individual steps on a populated playlist. The automatic return from an empty playlist still needs a live observation.

### Full playlist returns to the top

**Failed on Companion 101 and phone 47.** In `d18top101` the Pixel opened Favourite Songs offline and selected **Koe** from outside a queue of 101. At Pause it had reached 6,378 ms. We deliberately scrolled the player to the top in the same window, leaving the phone’s list untouched. Apple Music showed five complete tracks and a sixth title without an artist. The full list had seven. With the player asleep again, one tap on **Fleeting Girl** returned `STALE_LIBRARY` in 1,604 ms. The Pixel disabled the list. The request history showed nine requests and no connection change. The final request was a read. No second song command was sent and both paused sessions stayed unchanged.

**Change in Companion 102.** The host can recognize the exact first page of a previously verified full playlist. The new case requires two observations of the same first page. The original section, playlist owner, title, full order, all downloads and footer must match after a fresh return through Downloaded. A clipped label cannot provide a control. The phone still checks the returned list before sending a single song request for the current tap. A changed list or a mix of empty and first-page readings cannot start this return.

The saved first page, the full view and the failed second tap replayed on the JVM as first page, intact and first page respectively. All three included enabled flags. The older passive empty screen stayed classified separately. The local Android build passed 539 tests including 14 for playlist checks, with warnings and zero lint errors. We updated Companion in place. The approved Pixel was connected 3.19 seconds after starting the install with the display still off. The headset level, settings and paused sessions were unchanged. Before the repeat the phone played **MAGIC** from the AAA playlist outside the preceding seven entries and paused it at 6,420 ms.

**Verified return on Companion 102 and phone 47.** In `d18top102` the Pixel selected **Koe** from outside 101 tracks and paused it at 6,645 ms. The test stopped twice before the next selection. A swipe exposed the playlist’s Search bar, and the next swipe left the list one pixel from the top with a previous control still present. The observer required the original first page. We kept the paused song and reestablished that layout in the same window. After another sleep, **Fleeting Girl** started on one tap and paused at 6,400 ms. The row stayed enabled and in place. One check found the original first page, one return succeeded and the empty count remained zero. The read took 9,317 ms. One song request followed and completed in 2,661 ms. The first matching Playing observation was 11.11 seconds after the tap began. All 12 requests succeeded on one connection. The individual tests were offline, with Wi-Fi restored between setup attempts.

**Failed with the Search bar visible on Companion 102.** A second offline run `d18top102b` left the player with the Search bar visible, four complete rows and the fifth artist clipped. The Pixel still had the full list. **Koe** reached 6,378 ms. The next tap on **Fleeting Girl** failed the list check in 1,715 ms. No second play was requested and neither source changed. There were nine requests and no connection change.

**Changed in Companion 103.** A playlist that still has songs can be recovered without going through Downloaded again. The host checks which part of the list Apple Music is showing, checks it again after 200 ms, then verifies the live scroll control. When all three observations agree it scrolls once. To restore the phone list it must find every original song with its correct position and controls, the original title and owner, and the matching count and duration at the bottom. A clipped title counts only as a check on the next track. Neither the partial row nor Search can be tapped by this recovery. A genuinely empty view still uses the separately verified return through Downloaded.

**Verified with Search visible.** In `d18top103` the Pixel first played **Birthday Song**. We scrolled the DX340 up to Search and put its display to sleep. All 37 nodes in the playlist subtree matched the failed Search case on 102, including text, paths and actions. One **Fleeting Girl** tap now completed a 4,003 ms read and one 3,109 ms playback request. The Android session reported playing after about 5.91 seconds, before the request completed. It reached 6,825 ms by Pause. The phone kept the row enabled and in place. All 14 requests succeeded offline without reconnecting. See `shortPlaylistToTop` for both failed and successful trials.

**Verified from the original top.** All 40 playlist nodes in `d18top103b` matched the Companion 101 failure and the slower Companion 102 repeat, using the same fields as above. After **Koe**, a single **Fleeting Girl** tap caused one scroll and one playback request. The list check took 3,744 ms, compared with 9,317 ms on 102. Playing was observed after about 5.48 seconds, compared with 11.11 seconds in the previous trial. The track reached 6,800 ms. All 12 requests succeeded and the connection stayed up. These are individual measurements on this player.

**Verified just below the top.** In `d18offset103b` Apple Music exposed both scroll directions, five complete tracks and the clipped next title. This time the Pixel played **Birthday Song**, then **Fleeting Girl**. Only one scroll and one new playback request followed the second tap. The observed playing time was about 5.52 seconds after that tap. Pause showed 6,722 ms. All 14 requests succeeded and both Wi-Fi settings were restored.

### Playlist changes during wake

**Failed on Companion 103 and phone 47.** In `d18offset103` the Pixel played **Koe** and paused at 6,413 ms. A test swipe left Favourite Songs at its top. We stopped setup before sending the second tap and restored both Wi-Fi settings. On a separate offline wake the same Apple Music window showed **No Songs Added** with zero tracks. Setup stopped again with no phone request. We next opened the same cached phone list offline and selected **Fleeting Girl** once in `d18empty103`. That read returned `STALE_LIBRARY` after 1,854 ms. No song request followed, both paused sessions stayed unchanged and the row was disabled. The nine requests spanned one Bluetooth connection.

On the player after rejection all 40 playlist nodes matched the successful first-page case. The accepted playlist check counter did not advance. The evidence establishes that the list changed during the sequence. It cannot identify what the adapter read at the instant of rejection. See `playlistAfterWake`. Build 104 adds local stage and layout counts for that decision. No songs, artist or account labels go into this diagnostic.

**First song rejected on Companion 104 and phone 47.** In `d18wake104`, seven offline reads succeeded. The very first **Koe** tap stopped at validation in 1,756 ms. The original and rejected views had the same window, title, Back path and seven ordered playable rows but different control signatures. Fleeting Girl stayed paused, the Pixel disabled the rows and the connection stayed up. This happened before the check that covered later taps. In the recorded screen, dropping just the RecyclerView’s scroll-up action reproduced the rejected signature. Dropping the footer, count, menus or download badges separately did not. The unmodified screen matched the issued signature. This is a local replay of a measured difference, with no change to the player. See `firstTapWake104`.

**Separate repeat on the same builds.** In `d18wake104b` **Koe** started and reached 6,362 ms by Pause. The intervening wake showed a populated top, with the sixth row clipped. The next **Fleeting Girl** tap checked two matching readings and used a single scroll. The request history contained a 3,970 ms read, a single 2,820 ms play request, a state read and Pause. The song reached 6,201 ms. The 14 requests had no reconnect. This repeat did not encounter the empty message.

**First-tap check on Companion 105 and phone 48.** The first selection of a complete short playlist can now start with the read-only check. After wake, the original window must remain in focus 250 ms later. A missing scroll-up flag can justify discarding an otherwise matching full reading. Only an intact fresh one can replace it. The ordinary control signature remains required before Play. The older Companion path is unchanged unless it advertises the new first-read hint. The seven new Flutter cases failed before implementation because the old phone sent Play immediately. The extended focused suite passed 107 tests and the full phone suite passed 513.

**Failed in `d18wake105`.** Seven reads succeeded. One tap on **Koe** requested the new check. The initial reading had a header, zero rows, zero titles and zero song badges. It ended in `STALE_LIBRARY` after 2,036 ms, with no playback request. The player then showed **No Songs Added**. Fleeting Girl stayed paused at 6,201 ms. The Bluetooth connection was unchanged. This time the check captured a specific stage of the failure. See `firstTapWake105`.

**Changed on Companion 106.** On a wake request for a previously verified full playlist, the original title and owner can be visible before there are songs or an empty message. That specific gap can cause one 300 ms wait. It cannot authorize navigation or playback. A second gap or a mismatch stops the tap. Two new, matching readings are still required before returning through Downloaded or scrolling. Tests cover a conflicting owner, the wrong tab, an incomplete message, lost focus, cancellation and a changed row. A local replay used the saved 105 screen with the message removed to model the initial gap, followed by two complete readings of the captured screen. The decisions were wait, confirm, then accept the empty state. The first observation was simulated.

**Verified on Companion 106 and phone 48.** In `d18wake106` **Koe** started in about 4.55 seconds and reached 6,360 ms at Pause. The new first read took 2,611 ms and found an intact list. After moving the player to the top, putting it to sleep and returning twice, the second tap checked two matching first pages, scrolled once, read the whole list and played **Fleeting Girl**. The phone kept the row enabled and in place. Pause showed 6,640 ms. All 15 requests succeeded over one Bluetooth connection with Wi-Fi off for each trial interval. The header-only gap did not occur during this repeat.

**Verified a changed list before the first tap.** For `d18initial106` the Pixel loaded Favourite Songs. Before any song tap we scrolled the DX340 to the Search bar and put its screen to sleep. Both devices were offline. One **Koe** tap checked the visible header twice and caused a single scroll. The complete verified list returned in 4,071 ms. The following play request took 2,629 ms. **Koe** reached 6,560 ms. After sleep the second tap found the list intact and played **Fleeting Girl** to 6,672 ms. The phone kept both rows enabled and in position. The 13 requests included exactly two playback selections and no reconnect. See `beforeFirstSelection`.

## Selecting an album through Artists

**Verified on Companion 107 and Remote 51.** In `d18artist51`, the Pixel opened **Artists → AAA → AAA 10th Anniversary Best (2008)** and played Blood on Fire. Playback advanced to 6,197 ms at Pause. The previous 101 titles include a capitalization variant, so this is counted as a match within the queue. All 11 requests succeeded over the same offline connection.

**Return to Artists with Queue in the way.** On the DX340 we scrolled five times in Recently Added and opened Queue. The Pixel's Library tap from sleep closed Queue, reached Downloaded and reopened Artists in 9.9 s. Our test expected an AAA playlist. It reached AAA’s artist page instead, matching the last section used. We stopped that attempt before playback and restored Wi-Fi. We continued offline from the same grid, chose AAA’s 2009 album, sent the player Home and turned its display off. The Pixel started Zero from outside the previous 27 entries, then paused at 6,197 ms. All nine requests succeeded with no connection changes. See `d18qdeep51`, `d18qdeep51artist` and `queueToArtists51`.

**Verified offline with Companion 107 and phone 49.** The Pixel opened Artists → AAA → AAA 10th Anniversary Best → **Blood on Fire**. We let the display sleep again before entering the artist, before opening the album and before the song tap. The title was outside the previous 101 entries. Apple Music advanced from zero to 6,135 ms by Pause. The row stayed enabled at the same coordinates on the phone. All 11 requests succeeded. See `artistSelection49`. An earlier setup attempt expected the artist as the subtitle. The actual grid shows the year 2008. That attempt stopped before selecting any song and is recorded separately.

## Albums and cover reuse

### A disc heading appears after the album opens

**Reproduced on host 106.** The same Apple Music window displayed a 29-element album with tracks 1–5, then 36 elements with **Disc 1** inserted before tracks 1–4. Those counts include non-song elements. All four track paths moved and track 5 left the screen. Separate local reads of the same album without and with network access reproduced both exact control fingerprints. The first item on the next online page was track 5 with the numeral clipped, followed by track 6. All five opaque song identities matched across the two views. No playback was requested in those local checks.

**Host 107.** Only a forward read of the first page of a verified Downloaded album can use this transition. It checks the same focused window, selected Library tab, album, artist, heading, numbered rows, download badges and row controls. One scroll must expose the displaced song followed by the next number. Old Play actions expire. No click on the disc heading, automatic song retry or reuse of the old first page. A local replay using the two captured fingerprints and the next page passed. Unit cases also reject a changed album or artist, a wrong badge or menu, a second disc, an ambiguous boundary and a Play command.

**Live timing still unverified on host 107.** Ten independent online reads through the local adapter (`d18discLive49r01` through `r10`) each returned four songs on the first page and showed the heading in the same window. Both recovery counters stayed at zero. These attempts verify the normal layout. Only the captured replay exercises the late insertion on 107.

### Reloading a changed list on the phone

**Verified on Companion 107 and Remote 51.** In `d18named51` we scrolled the album on the DX340 from Winter Lander!! to Aitairiyuu, without changing the window. A phone tap on Blood on Fire stopped at a read with `STALE_LIBRARY` in 1,766 ms. The Pixel dimmed the old rows in place and offered **Reload Albums**. Playback and the player’s scroll position did not change. One reload from sleep opened a fresh album grid in 5,983 ms. After selecting the album and song again, Apple Music played Blood on Fire and reached 6,141 ms by Pause. This song was already in the previous 101 entries. Across both taps there was one song command, one intentional stale rejection and no connection change. See `reloadAlbums51`.

**Verified again with Companion 107 and phone 50.** While the phone still offered the first song of AAA 10th Anniversary Best, we moved the player from the rows beginning with Winter Lander!! to rows beginning with Aitairiyuu. The phone tap on **Blood on Fire** led to a page check. The stale read was rejected at 1,632 ms. The phone displayed **List changed** and disabled the old song at the original coordinates. Neither player started. One **Reload Albums** tap from sleep opened a fresh grid in 6,758 ms. A new album and song selection then started Blood on Fire and the Pixel paused it at 6,284 ms. This track was in the prior queue. Only one song command appears across the two taps. See `reloadAlbums50`.

**Verified on Companion 107 and phone 49.** In `d18named49`, we moved Apple Music's album list on the DX340 while the Pixel still showed the first song. When the Pixel tried to return to it, the eighth request, a backward read, correctly failed with `STALE_LIBRARY` after 2,156 ms. The phone kept the rows in place, disabled Play and displayed **List changed** beside **Reload Albums**. The stale attempt caused no play or scroll. Reload opened the album grid in 5,803 ms. The two sources stayed paused until we chose the album and tapped **Blood on Fire** again. One playback request succeeded. The position advanced to 6,305 ms at Pause. This title already appeared in the previous queue. The same row bounds were measured before expiry, while disabled, after reopening, while playing and at Pause. All 17 requests were on one connection with the devices offline.

**Verified in shared UI tests.** Both layouts expose the section name for Playlists, Artists, Albums and Songs when space permits. A compact layout or enlarged text keeps the accessible icon. A specific source warning remains visible. A saved action for an expired view cannot open the replacement list. The iPhone layout tests do not establish iPhone Bluetooth operation.

### Grid and artwork checks

**Verified in a local adapter comparison.** Three 69-page passes over the same Albums grid retained the same 333 ordered position and row-identity pairs. Host 63 also returned six clipped entries with no position. Pages 6, 43 and 65 each ended with two of these. They appeared again with artists on the next page. Hosts 71 and 79 returned 333 rows with zero such extra entries. A repeat on the Pixel confirmed Afterglow and Ai No Katachi appeared once at the earlier problem scroll position. The check covers the observed grid only.

The same passes supplied 162, 181 and 208 small previews. Host 71 missed 25 previously visible pictures. The right edge of some tall tiles intersected a floating control by three pixels. Host 79 kept the crop inside the tile and clear of that control. Its 208 included every previous preview position. Ambiguous or obscured images can still be blank. The adapter count is independent of the Pixel’s saved cache size.

**Verified over BLE.** With host 80, phones 35 and 36 each reopened Playlists four times offline. Excluding the first visit with a different starting screen, median elapsed time from starting the first request to completing page two went from 6,827 to 5,909 ms. Median last-write acknowledgment for those six requests went from 507 to 174 ms. Each second page still referred to five saved images and sent zero thumbnails. The indexed phone sent 15 known prefixes there instead of filling all 96 slots. These small samples describe library reads only.

**Verified on album tracks with host 90.** We restarted Remote with the DX340 asleep and both devices offline. Each phone build connected using the existing approval, with the player still asleep. We opened Playlists, then visited the same three AAA albums twice in the same order. Both sessions completed all 32 reads without a new controller event. Both players stayed paused.

| Measurement | Phone 42 | Phone 43 |
| --- | ---: | ---: |
| Artwork prefixes on the last track page in each visit | 96 | 8 |
| Median write acknowledgment for those six pages | 517 ms | 223.5 ms |
| Median reply for those six pages | 2,818.5 ms | 2,490 ms |
| Median from first track request to third page reply | 7,334 ms | 6,565.5 ms |
| Last write acknowledgment across all 32 reads, p95 | 538 ms | 250 ms |
| Complete reply across all 32 reads, p95 | 4,211 ms | 4,110 ms |

Phone 43 prioritizes the saved header and limits the hint list for tracks opened from Albums and later numbered album pages. The grid and playlists retain their larger allowance. All six settled 1080 × 2424 screenshots matched pixel for pixel below the top 126 pixels, including the album covers and track rows. This comparison used saved images. A missing hint may cost another preview transfer. Page three did not supply a picture in any visit. The phone 42 test’s final file check initially compared the installed version with the newly built phone 43 output. Before installing 43, we verified the device hash against the archived phone 42 package and its exported report.

**Playing image on a scrolled playlist.** Host 86, offline. On phone 38 the Pixel played Break Down, No cry No more and Hallelujah but the temporary row picture was missing when the updated metadata came later. Phone 39 allowed the next distinct state sample within five seconds. It showed the matching picture for Break Down and No cry No more and the previous picture cleared on the next selection. The selected row positions matched before, during and after playback on both builds. Neither report added an artwork request. This is a temporary display of a verified current image, independent of the saved library preview count.

## Repeated controls from a sleeping player

**Verified on Companion 107 and Remote 51.** The Pixel sent real commands from the Player screen with both devices offline. For each run, the player’s display was off and Companion’s window was closed. Each tap used an enabled phone control. We inspected both media sessions and required matching metadata, queue position, state, the new phone title and the next available control before continuing. For each Pause, the observed position had advanced. The inactive source had to stay unchanged. The [procedure](../phone-reliability-runbook.md#repeated-controls-without-touching-the-player) counts 20 cycles of Next, Pause, Play, Pause and Play. The initial Play and final Pause are separate.

| Source and operation | Confirmed | Bluetooth write response, p95 | Matched reply, p95 | First matching DX340 state, p95 | Slowest observation |
| --- | ---: | ---: | ---: | ---: | ---: |
| Apple Music · all | 100/100 | 158 ms | 655 ms | 703 ms | 1,047 ms |
| Apple Music · Next | 20/20 | 133 ms | 173 ms | 1,000 ms | 1,047 ms |
| Apple Music · Play | 40/40 | 159 ms | 694 ms | 500 ms | 703 ms |
| Apple Music · Pause | 40/40 | 155 ms | 562 ms | 484 ms | 485 ms |
| Mango · all | 100/100 | 149 ms | 627 ms | 500 ms | 515 ms |
| Mango · Next | 20/20 | 150 ms | 161 ms | 485 ms | 500 ms |
| Mango · Play | 40/40 | 154 ms | 653 ms | 500 ms | 515 ms |
| Mango · Pause | 40/40 | 127 ms | 555 ms | 485 ms | 485 ms |

**Apple Music.** In `d18controlsA51` the queue went from 27 entries starting at **Blood on Fire** to seven starting at **Winter Lander!!**. The active ID stayed at 0. Each Next matched the next distinct title, and the first three final titles matched the expected 20-place shift. The phone recorded 122 successful requests including the two additional controls and 20 state reads, with no connection change. The player wake markers and both app processes were unchanged. No volume command was issued.

**Mango.** In `d18controlsM51` the same 28-entry queue went from **白日夢** to **砂の城**. Each step matched the expected public queue ID and title. The trial included a 24.984 s intermission. Across all measured intervals that began with active playback, even the smallest estimated time remaining at the first matching sample exceeded 5.7 s. All 124 requests succeeded, including the two extra playback commands, two source changes and 20 state reads. Apple Music stayed paused at the same position. No new connection, wake or volume adjustment occurred.

The two Bluetooth timings run from native request registration. The PC interval starts before injecting the Pixel tap and ends with the first matching public media session sample. It includes input and polling overhead. A Next reply only confirms dispatch. Its state can change later. Play and Pause wait for the source before returning a confirmed result. These measurements exclude rendering and acoustic latency. See `currentPlaybackControls51` in the linked record. T03 and T04 for iPhone, library delays, hearing and other operations remain separate.

## Saved phone returns

**Verified on Companion 108 and Remote 52.** In `d18saved52` all ten offline launches authorized the saved player on the first attempt. The two requests were HELLO and AUTHORIZE, with median authorization time 1,500 ms and maximum 1,734 ms from launch. All ten returns from Home submitted just GET_STATE, at a median 406 ms and maximum 454 ms. These times measure request submission for the warm return and completed authorization for the fresh launch. They exclude opening Apple Music.

All 20 visits showed Play and Refresh. No player wake, changed paused position or volume change. Both services remained available and the Companion window was closed. The phone used the saved approval at a desk. This is separate from Bluetooth discovery at walking distance.

**Verified with host 93 and phone 44.** We started Remote from a stopped process ten times and returned from Home ten times with both devices offline. The DX340 was asleep with the Companion window closed. The saved phone needed no pairing step, player tap or manual refresh. In `d18saved93` all 20 attempts passed on the first try.

| Return | Observed event | Median | Slowest |
| --- | --- | ---: | ---: |
| Ten fresh launches | Player authorization after HELLO and AUTHORIZE | 1,312 ms | 1,750 ms |
| Ten warm returns | Phone submitted its single GET_STATE | 414 ms | 468 ms |

These intervals end at different events. We separately checked the selected Player tab, paused source and enabled Previous, Play and Next buttons. Refresh was below the fold on this title. Both paused positions, headset output, player process and service remained unchanged. The display was off at the three checks for each trial and the player wake markers matched before and after the run.

The [saved player procedure](../phone-reliability-runbook.md) uses `scripts/verify-saved-player-return.py`. This is a nearby saved-phone test. Fresh discovery at bag distance and the physical iPhone still need their own trials.

## Powered sleep and return

**Verified on Companion 108 and Remote 53.** In `d18hold53`, Remote had AAA’s 3rd Anniversary Live album open behind Home. Both displays stayed off on USB power and both devices were offline. All **62 samples over 1,830.016 s** passed without a read retry. No Remote commands, disconnects, reconnects, process or controller changes, display wakes or changes to playback or output appeared in the interval. The Companion window stayed closed. This test covers a powered, stationary pair.

**Return from Home.** Remote read state once (290 ms) and resumed **akai ito** by yutori (516 ms). A phone Pause (369 ms) left it at 11,882 ms, up from 6,370 ms. The DX340 display remained off. From that same phone album, one tap on **Zero** by AAA woke the DX340 and started the track. It was absent from the full previous 101 entries. The single Play request completed in 4,906 ms. We checked the title, artist and Pause control in Apple Music and paused at 6,634 ms. The phone row stayed enabled and still throughout. Mango remained paused and the wired level stayed at 34. Both devices regained their original Wi-Fi connections. See `poweredSleep53`.

**One-minute check on Companion 108 and Remote 52.** We left a different album open on the phone, put Remote behind Home and turned off both displays. In `d18pocket52` all three samples over 60 s matched. There were no phone writes or Bluetooth changes during sleep. Opening Remote triggered one state read. The album and enabled first row were in the same place. From the bottom bar Blood on Fire advanced from 7,437 ms to 12,989 ms while the DX340 stayed asleep. The next tap on the album started Kuchibirukara Romantica, absent from 27 prior tracks. The position reached 6,311 ms. The row stayed enabled and in place. This short check does not meet the 30-minute acceptance interval.

**Verified on host 93 and phone 44.** Both apps were paused at wired level 34. We put Remote behind Home, left the Companion window closed and turned off both displays. With USB power connected, `d18hold93` recorded 62 checks over 1,829.829 seconds with no read retries. Each check saw both displays off, both foreground services running, one Bluetooth controller, unchanged sessions and no change in the wake or sleep markers. No controller writes, new connections or disconnections were recorded in that interval.

Opening Remote brought one state read in 373 ms. The Pixel resumed **MAGIC** by AAA and paused it again. The two observed replies took 633 and 604 ms from request registration. Apple Music advanced from 6,545 to 12,728 ms. The phone showed Pause during playback and Play after pausing. Mango stayed paused at 6,721 ms and the DX340 stayed asleep. See `poweredSleep` in the linked JSON. This is session-control evidence with the normal network settings. Running unplugged or with the player moving in a bag needs a separate test.

## Ordering of phone events

**Reproduced in Flutter.** With the phone 44 code we delayed the native method return while the event stream supplied a valid Apple Music startup response. On two variants the shared app discarded its one opportunity to read Playlists. In one of them a normal state update also arrived before the method returned. A separate pair of tests showed that a pending switch could open a library after the selected player changed or its identity disappeared. These injected orderings do not identify the original field failure.

**Verified in tests for phone 45.** The phone remembers only the confirmed section request until the native method succeeds. It then checks the time limit, player, foreground tab, new session and permissions again. The only follow-up is a fresh page-zero read. A failed method call, a change in player, a conflicting page or an intervening action drops the request. A source switch also requires the same player and visible Library tab. The full Flutter suite passed 486 tests. Compare the event-order tests in [apple_library_test.dart](../../phone/test/apple_library_test.dart) and the [source switch tests](../../phone/test/library_navigation_test.dart).

**Checked on local phone reports.** We compared the [ordered report output](../phone-reliability-runbook.md#apple-music-opens-or-plays-intermittently) with five recorded intervals covering 222 requests. During `d18deep93` the first Apple Music read reported a new session after 3,557 ms. The next read began 1 ms later and completed in 7,361 ms. No connection transition occurred during those 15 requests. The phone selected one song. These timings describe the request history. They exclude time before the native request and do not measure when sound starts.

## Implementation checks

A phone can ask to browse. No state event can press Back, start playback or clear an app prompt. The host checks a live controller, source, screen, focus and the same track before each global Back. It requires two matching observations and an expected change of the underlying page before another step. When the source window changes, a narrowly scoped previous-page read can reenter Downloaded and compare the first viewport and any eligible direct child. New controls are always issued. The same album name or matching text alone is insufficient. See the [protocol](../../protocol/specification.md#optional-apple-music-ui-assisted-browsing).

Android references used for these checks include [activity recreation](https://developer.android.com/guide/components/activities/activity-lifecycle), [window focus](https://developer.android.com/reference/android/view/accessibility/AccessibilityWindowInfo#isFocused()), [root prefetch](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#getRootInActiveWindow(int)), [reading a child](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo#getChild(int,%20int)), [invalidating a cached subtree](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#clearCachedSubtree(android.view.accessibility.AccessibilityNodeInfo)), [global actions](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#performGlobalAction(int)), [scrolling back](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo.AccessibilityAction#ACTION_SCROLL_BACKWARD) and [scrolling to a position](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo.AccessibilityAction#ACTION_SCROLL_TO_POSITION). The Apple Music layouts and timing results come from this device.

## Interrupting Library while it opens

**Inconclusive setup attempts on Companion 107 and phone 49.** In `d18finalOff49` we requested display sleep immediately after Library woke the player. Android recorded sleep at 14:05:49.304 local time and an application wake at 14:05:49.375. We did not observe a sustained display-off state during the request. Playlists opened with two successful reads and the paused sessions were unchanged. A later visit in `d18offFocus49` reused those rows without sending a request, leaving nothing to interrupt. In a third attempt, `d18offFocus49b`, the focus check exited during a window change before it sent Sleep. These three attempts are retained separately in `interruptedOpening`.

**Reproduced offline with Companion 107 and phone 49.** We opened Library from sleep and waited until the player had woken for the request. The two intentional interruptions below left the phone without a usable list. Both sessions stayed paused. Neither interruption repeated the original browse or sent a song command.

| During the first read | Phone 49 | Recovery from the phone |
| --- | --- | --- |
| Display turned off while Apple Music had focus | `UI_SCREEN_UNLOCK_REQUIRED` at 3,195 ms. The message instructed us to wake and unlock the player even though wake was still available. | One new Library tap from sleep opened Playlists in 4,500 ms. The next read took 2,619 ms. |
| Player Bluetooth temporarily off | Link lost at 1,545 ms. The saved controller reconnected about 10.8 s after Bluetooth was enabled. The phone offered small section tabs and a hint. | With the display off again, one new Library tap opened Playlists in 5,442 ms. The next read took 2,864 ms. |

**Changed on phone 50.** When the player still advertises Apple Music browsing and wake, both clients suggest trying Library again before going to the player. This applies only to a failed browse. The shared interface offers **Open Playlists** on an empty library after reconnect. Receiving a new connection snapshot does not start a read. The action requests a new section from the beginning and passes no previous song, parent or revision.

**Verified in Flutter on Android and iPhone layouts.** The original interface had no large open button after reconnect. A test then caught a held tap crossing two Bluetooth events in the same rendering frame. Replacing the callback alone did not cancel the gesture. Tests now cover the large action, section tabs, reload control, a different player with the same visible page, disabled capabilities and a valid tap spanning a routine state refresh. Inspect [the gesture cases](../../phone/test/apple_library_test.dart).

**Verified on Companion 107 and phone 50.** The offline tests started with the DX340 asleep and the two source apps paused. In `d18focus50` we observed Apple Music holding focus, then put the display to sleep. After the interrupted request ended at 3,931 ms the phone suggested trying Library again. One tap on **Open Playlists** woke the player. The first list returned in 6,622 ms, followed by another page in 2,490 ms. No new connection occurred.

In `d18radio50` we turned player Bluetooth off during the first read. It ended in `connection_lost` at 1,481 ms. We restored Bluetooth. The phone automatically connected again in 10,296 ms from the enable command. The phone sent only HELLO and AUTHORIZE during that recovery. We let the player sleep again. **Open Playlists** was visible along with all four section tabs. One tap brought back Playlists in 5,208 ms, followed by the next page in 2,386 ms. No song or volume command occurred in either run. Both original app processes, paused positions, wired output and saved approval were retained. See `interruptedOpening` in the JSON.

**Verified on Companion 107 and Remote 51.** We repeated both tests with unchanged source positions, setting the DX340 to sleep again before a single **Open Playlists** tap each time. In `d18focus51`, the read interrupted by display sleep ended in `UI_SCREEN_UNLOCK_REQUIRED` after 3,072 ms. The first new page arrived in 3,972 ms and the next in 1,998 ms. In `d18radio51`, the first request lost its connection after 1,328 ms. Remote reconnected automatically 10,672 ms after enabling Bluetooth. The first new page took 5,215 ms and the next took 2,617 ms. No old request replayed. No playback or volume command was issued.

## Bluetooth drops during a song selection

**Reproduced on Companion 107 and Remote 50.** We opened an album on the Pixel, let the DX340 sleep, selected a song once, then switched player Bluetooth off and on. The wired headphones stayed connected at 34. Both devices were offline. The phone lost the reply in both trials. The Bluetooth result alone could not tell us whether the song had started.

| When we interrupted the selection | Observed on the player and phone | Time from enabling Bluetooth to controller connection |
| --- | --- | --- |
| `d18early50` during the wake for **Zero** | The previous song, **Ai o Mitsukete**, stayed paused at 6,709 ms. The mini player offered Play. | 10,610 ms |
| `d18late50` after **Kuchibirukara Romantica** started | The selected song kept playing. The phone showed its title and Pause. The position advanced and we paused it at 23,310 ms from the phone. | 10,094 ms |

In each run the Pixel sent one `PLAY_ITEM`. Only HELLO and AUTHORIZE followed during reconnection. Neither restored screen let us tap an old song. The new action worked but took us to **Playlists** both times, even though we had been using **Albums**. These were failed returns to the original section. See `interruptedSong` in the JSON.

**Reproduced in tests and changed on Remote 51.** An album’s track list does not contain a section name. When the link dropped, the phone forgot which section led to it. The shared interface can now offer a fresh read of that section if the same player, Apple Music session and expired page return during automatic recovery. Only the section name can be used for a new request. The original song, album and scroll actions stay unavailable. Leaving Library, putting the phone app in the background during the interruption or ending the connection cancels this hint. The [Android and iPhone layout tests](../../phone/test/apple_library_test.dart) both reproduced the original **Open Playlists** button and passed with **Open Albums**. Tests also cover changes in identity, authority, source session and page.

**Verified on Companion 107 and Remote 51.** In both completed repeats, **Open Albums** and the **Reload Albums** arrow appeared on the Pixel. No song button from the expired page remained. We let the DX340 sleep again before requesting a fresh list. Each deliberate tap reopened the Albums grid without changing the paused track. Mango, controller approval, the app processes and the wired output stayed unchanged.

| Offline repeat | Lost selection reply | From Bluetooth enable to controller connection | First list after the new phone tap |
| --- | ---: | ---: | --- |
| `d18early51` during wake for **Zero** | 971 ms | 10,062 ms | **Reload Albums** in 6,003 ms. The previous song remained at 23,310 ms. |
| `d18late51b` after **Kuchibirukara Romantica** started | 3,668 ms | 10,391 ms | **Open Albums** in 5,597 ms. We paused the new song from the Pixel at 23,802 ms before opening the list. |

**Incomplete repeat kept separately.** In `d18late51`, the DX340 USB connection dropped briefly while the test read the connection log. Wi-Fi was restored before the follow-up. The phone showed **Paradise Paradise**, Pause and **Open Albums**, and a phone tap paused the song at 38,561 ms. The report contains one selection, a lost reply, HELLO, AUTHORIZE and the observed Pause. This run cannot establish offline recovery time. See `incompleteSongInterruption51`.

## Finding a downloaded song

**Failed on Companion 110 and Remote 54.** The Pixel lost keyboard focus on the first letter. After 57 swipes and 406 loaded songs, `d19filter110` ended with **Ap** in the search box after entering **Aporia**. All 44 library reads succeeded, with no playback request or connection change. Trying again did not complete the word. In `d19focus54` the first letter a removed focus, so the next letter p never reached the field. The test script also looked for the empty field’s hint after typing. A separate read of the saved UI trees verified the actual text and focus. Remote 55 keeps the same field and list alive when filtering.

**Verified separately on the DX340.** In `d19songField110` the test stopped at an unexpected control class, before editing. Direct tests `d19songField110b` and `d19fieldCases` then used Apple Music 7.1.0’s own **Search in Songs** control under Downloaded, offline. The temporary test helper was removed. Each search produced matching visible titles on two reads. Aporia appeared once from a deeper page, AAA and A each showed nine visible titles, Aizou Ni Lemonade showed two, 春 showed three and an invented name returned none. Clearing the field brought back the first eight songs. No selection was made. Counts describe visible rows only.

The Companion uses Android’s [set text action](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo.AccessibilityAction#ACTION_SET_TEXT) on one visible, enabled, unfocused field. It checks the [field hint](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeInfo#getHintText()), the previous value, the Library tab and the same Songs window before acting. It never writes into a field edited locally on the player. A new search requires an explicit phone action. The result IDs belong to a new list and cannot play anything by themselves.

**Verified and failed cases on Companion 111 and Remote 55.** The list now kept focus through a one-letter filter. In `d19stable55` all six letters stayed in the field. A second, independent bug affected the surrounding toolbar. In `d19search55` the field lost focus. In `d19key55` a Gboard tip enlarged the keyboard while the phone was displaying two typed characters and the field then reset. On both simulated phone layouts, increasing keyboard height to 452 logical pixels in a 400 × 820 viewport discarded the focused field. Keeping the results area in place through the toolbar switch fixed both failing tests. `d19search55b` stopped before submitting because the script expected a different player shortcut label.

| Offline phone action | Observed result |
| --- | --- |
| `d19search55c` · Type Aporia in Songs with the DX340 display off | No matches among the 18 loaded songs. Typing did not wake the DX340. |
| Submit with the keyboard | **Verified** in 4,394 ms. Both devices showed Aporia by Yorushika with artwork. The earlier song stayed paused. |
| Put the DX340 back to sleep and tap the result | **Verified** with one Play request. Aporia was absent from the preceding 101 queue entries. The player showed the right track and Pause. The session advanced from 0 to 6,175 ms before the phone paused it. Mango stayed paused. No reconnect or volume change. |
| `d19search55d` · Replace the search, first with an invented word and then with AAA | **Verified** empty result, followed by several artist matches and one automatic page read. |
| Tap All songs from that scrolled result | **Failed** in 2,392 ms with `STALE_LIBRARY`. The same 106 visible nodes and window were present before and after. No playback request. |
| `d19search55e` · Tap Library again from Player | **Verified** recovery. A new unfiltered list appeared in 5,425 ms followed by one automatic read. Both music sessions stayed unchanged. |

### Artist search after an automatic scroll

**Failed on Companion 112 and Remote 56.** Three separate offline connections used the saved Pixel. The first search in the first run, the empty result and the artist list all arrived. Each failure below ended during Browse, before any Play request. Both sessions stayed paused at 6,175 and 6,721 ms respectively, with wired output at 34.

| Local run | Action from sleep | Observation |
| --- | --- | --- |
| `d19search56` | Clear AAA with All songs after one automatic page read | `STALE_LIBRARY` at the page comparison in 2,578 ms. The snapshots on either side had the same window and 106 visible nodes. |
| `d19search56p` | Submit AAA directly from the unfiltered list | The field changed. Apple Music kept a scroll offset with a 10-pixel slice of the leading row visible. The Companion withheld that page. The phone recorded `OTHER` after 6,848 ms. |
| `d19search56q` | Tap accel. on the first screen after a second screen of matches loaded | `STALE_LIBRARY` during the return read in 2,203 ms. The snapshots on either side again matched. They cannot show every intermediate frame during wake. |

**Companion 113 and Remote 56.** We invalidated the accessibility cache of the same focused Apple Music window after waking into a search. The issued rows, active term, field and selection still needed to match.

| Local run | Status | What happened |
| --- | --- | --- |
| `d19pick113` | Failed | An artist search from the scrolled list used ten samples and two backward scrolls. The right first screen appeared on the player but the phone received `STALE_LIBRARY` in 8,956 ms. No Play was sent. |
| `d19flow113` | Verified | Starting each action from sleep, Aporia took 4,430 ms, no matches 4,517 ms, AAA 5,702 ms and All songs 6,696 ms. The Pixel showed A・RA・SHI first. All ten reads succeeded. Both paused positions and the connection held. |
| `d19header113` | Failed shortcut | The Songs heading was marked clickable. Tapping it on the DX340 left the list scrolled with the same visible nodes and window. The app does not use this gesture. |
| `d19pick113m` | Verified | After a no-match query and then AAA, the DX340 had advanced past **accel.** on the Pixel. We turned off the player display. One tap located that earlier result in 4,025 ms and sent one Play. Apple Music and Remote showed **accel.** by AAA. The position advanced to 6,004 ms before Pause. The preceding queue contained only Aporia. No Bluetooth connection change. |

### Direct artist query and incomplete list during wake

**Companion 114 and Remote 56.** The phone asked to search from a scrolled Songs page. After checking the full issued page and exact field value, Companion returned through **Downloaded → Songs** in the same window. The ordinary Library shortcut with the same name cannot authorize that step. It verified the first screen and empty field before setting the term once. Clearing a scrolled filter uses the same route and checks the unfiltered start without setting text. Search does not click any song, Play or Shuffle control.

* **Verified search.** `d19pick114` submitted AAA directly from the second screen. The Pixel received the correct first matches in 7,928 ms, then loaded another page.
* **Failed selection.** With the DX340 asleep, tapping **Aishiterunoni Aisenai** returned `STALE_LIBRARY` during the backward read in 2,171 ms. The two 106-node snapshots around the tap matched. The intermediate read exposed only nine of ten parsed rows. Two internal paths were missing, row 3 lost its download proof, and the first five titles appeared again at paths 6–10. No Play was sent. Both paused positions were preserved. The row on the Pixel moved up **126 physical pixels** when All songs disappeared, from y=1,362 to y=1,236.
* **Verified clearing.** All ten reads passed in `d19flow114`. From sleep the phone searched Aporia in 6,838 ms, tried a miss in 4,209 ms, found AAA in 4,852 ms and restored the list starting at A・RA・SHI in 5,536 ms. No playback, reconnect or volume change.
* **Reproduced in software.** Invalidating the list while holding a song moved a row by 48 logical pixels in the Android layout and 44 in the iPhone layout. The tests now require the same rectangle, a visible reload option, and no action on release or a tap on disabled controls. Both passed after reserving the search controls’ space.

### Selection and changed results on Companion 115 and Remote 57

* **Verified selection.** In `d19pick115` we repeated the artist search and selection that failed on 114. AAA returned in 7,467 ms. After the automatic second page, the earlier row took one checked backward read (4,178 ms) and one Play request (2,782 ms to dispatch). The phone and Apple Music showed **Aishiterunoni Aisenai** by AAA, with a Pause action and elapsed time advancing to 6,522 ms before Pause. The same song was present in the preceding 100-item queue. The enabled row stayed at y=1,362–1,514 throughout. The page was complete on the first read, so this run did not exercise the partial-read retry.
* **Verified rejection and recovery.** In `d19staleArtist115` we deliberately scrolled the DX340 list after the Pixel had received the AAA matches. The window stayed the same. From sleep, a tap on **accel.** returned `STALE_LIBRARY` in 2,252 ms. The changed player list stayed in place. The phone kept the row at y=1,210–1,362, disabled it and All songs, and offered Reload Songs. The reload returned **A・RA・SHI** at the beginning of the unfiltered list. All nine requests were reads. No Play, changed position or reconnect.
* **Verified outside the queue.** In `d19unique115` the Pixel submitted **Ayatsunagi** with the keyboard while the DX340 display was off. The initial pages did not contain it. Apple Music and the phone both returned one match, by harha, in 6,536 ms. The song was absent from all 100 preceding queue entries. From sleep, one tap dispatched Play in 4,320 ms. The source and phone showed that recording and Pause. Playback advanced to 6,062 ms before pausing. No connection change.
* **Verified changes of filter.** In `d19flow115`, Aporia, a term with no results, AAA and All songs returned in 6,446, 4,105, 4,717 and 5,277 ms. Ten successful reads including initial pages and automatic continuations, with no playback commands or connection change.

All four tests ran offline with the wired output at 34. Mango stayed paused. Both devices returned to their starting network settings.

### Keeping the first Songs page ready

[Remote 58](https://github.com/JimmyLeung-GNS/DX340Remote/commit/99f17a9bba00fb4b906a0fd173a7b6b0d0f761aa) with Companion 115. A page request also scrolls the list in Apple Music. When a searchable first screen already fills the phone, Remote leaves the player there until a scroll. Short screens still fill automatically. Subsequent pages still load as the user scrolls. The Android and iOS layout tests initially requested page two without a scroll in four cases. All four now wait until a drag, and two short-list cases load automatically. Analysis, 652 Flutter tests, release assembly and lint passed.

| Offline Pixel test | Observation on the phone and player |
| --- | --- |
| Test setup `d19first58` | **Blocked** before Library. A Windows ADB client briefly failed to reach its daemon. The connection report contained HELLO and AUTHORIZE only. Both paused positions and network settings were restored. |
| First song `d19first58b` | **Verified** eight rows on the player. The first, **A・RA・SHI** by ARASHI, was absent from the previous one-song queue. One tap from sleep reached playing state in 3.55 s. The row stayed enabled at y=779–934 through Pause at 6,646 ms. |
| Artist search `d19pick58` | **Verified** AAA in 4,859 ms. Both devices still showed **Aishiterunoni Aisenai** as the fourth match. It was absent from the full prior 101-item queue. One tap from sleep reached playing state in 3.64 s, compared with 6.34 s for the same recording on Remote 57. The phone row stayed at y=1,362–1,514 through Pause at 6,402 ms. |
| Filter changes `d19flow58` | **Verified** Aporia, no matches, AAA and All songs from sleep in 3,994, 4,062, 4,682 and 4,497 ms. Seven successful reads including the opening pages. The sum of request durations was 28,787 ms, compared with 40,556 ms across ten reads in `d19flow115`. No Play or change of position. |

Each selection sent one Play without a backward read. The session could already show playback before the completed Play reply (4,595 and 4,546 ms respectively). The timings describe individual trials. Neither required a reconnect or changed Mango or wired volume 34. The phone and DX340 returned to the original network settings.

### Returning after All songs

**Failed on Remote 58.** Clearing the Aporia filter returned an unfiltered first page. After 17 downward swipes and five back, the first song **A・RA・SHI** was still at y=779–934 on the Pixel. In `d19allReturn58`, 11 successful reads took 25,892 ms and the original gesture expired. Neither app played or moved its paused position. The phone had kept the search request as the parent of the cleared list. It skipped the faster return to the first page.

**Verified on [Remote 59](https://github.com/JimmyLeung-GNS/DX340Remote/commit/41fa8baa0e4f67033f8529989bc9f79f30fb93e0) with Companion 115.** The first attempt, `d19allReturn59`, was blocked by loss of USB inspection during the fourth swipe back. After USB returned, the report showed 18 library reads, two state reads and no Play or Bluetooth reconnect. On the repeat, `d19allReturn59b`, all 11 titles visible on the DX340 before returning matched the failed 58 trial. The first row stayed in place. From sleep the first-page read took **4,663 ms**, with one Play request at 4,687 ms. Apple Music showed the right recording playing at 6.91 s after the tap. It was outside the complete preceding 100 entries. The Pixel paused it at 6,152 ms. Wired level 34, Mango and connection unchanged. A cleared search is eligible only with the player’s hint, an unfiltered first page and the original source checks. A live query cannot use this shortcut.

### The heading between A and B

**Failed on Companion 115 with Remote 59.** On swipe 32 of `d19filter59`, 25 successful reads were followed by `UI_TREE_CHANGED` in 796 ms. The detector treated a gap in the numbered song rows as a partial read. Two later snapshots each had 101 nodes, including a non-interactive **B** heading between **Azure** and **b r o k e n**. The second read also saw the gap. No Play or reconnect.

**Verified browsing on [Companion 116](https://github.com/JimmyLeung-GNS/DX340Remote/commit/f4829c5fb6d18193466cfde2f347fd0aef23d6ff).** A gap of one may contain an exact header container and its single matching heading label on the unfiltered English list. An absent row, a misleading label, a clickable control and an active search do not qualify. Tests still reject a missing title or badge inside a row. On the repeat with Remote 59, `d19filter59b`, the Pixel crossed the same heading and reached **406 loaded songs** after 57 swipes. All 44 reads succeeded. It took 14 upward swipes to return to the field. **Selection blocked in the test** because the visible player titles changed between the end of the downward scroll and the filtered result. The captures do not establish when that change occurred. The phone showed **Aporia** by Yorushika, no Play was sent and the two paused positions stayed unchanged.

### Getting back to Search in Songs

[Remote 60](https://github.com/JimmyLeung-GNS/DX340Remote/commit/2fdd6464008f1bc33295af9f1ab1cb0201bc5a9e) shows a magnifying glass in the navigation bar after scrolling past the search field. One tap brings the field back and focuses it. **Search downloads** and a song tap remain separate actions. On both phone layouts the shortcut was missing before this change. A second test found it missing again after a tab change restored the scroll position. Both cases now pass. Tests also cover active filters, a held tap across list expiry, the compact layout with Save covers and typing without a phone request.

### Offline checks with Companion 116 and Remote 60

**Verified shortcut, failed first lookup.** In `d19filter60` the Pixel loaded 396 songs in 57 swipes. The magnifying glass brought the field back in one tap, without scrolling back through the phone list. Typing **Aporia** left the keyboard focused and the result stationary. Neither opening the field nor typing issued a Bluetooth command or scrolled Apple Music. This was a local filter, without submitting **Search downloads**.

The first tap on the local match at position 167 exceeded the 25 s gesture budget. The last of six read-only requests finished after 29.09 s. Twelve screens were checked and no play was sent. Both sessions stayed unchanged. A new tap checked five more screens in three requests, then sent one Play at 11.88 s. **Aporia** by Yorushika, absent from all 101 preceding entries, advanced and was paused at 6.29 s. There was no reconnect. For a distant song use **Search downloads** and choose a fresh result.

**Verified stale rejection.** In `d19stale116p60` the view on the DX340 deliberately differed from the one on the phone. The stale request was rejected after 1.73 s, without play or navigation. **Reload Songs** took 5.56 s. A fresh tap after scrolling started **accel.** by AAA outside the full previous 101 entries. It advanced to 6.51 s. There was one play request, no connection change and no shift of the tested row before reload or during selection.

| Offline test | Observed result |
| --- | --- |
| Apple Music · `d19mx60` | 20/20 selections with the player asleep before each tap, five albums and two playlists. Seven were outside the preceding queue. All selected rows stayed enabled and stationary. Four playlist checks. All 100 requests completed, with no new connection event. Playback advanced by at least 6.22 s. |
| Music folders · `d19music60` | 20/20 selections through Mango in four local folders, 17 FLAC and three WAV. All 20 rows held their positions and all pauses were observed. The Apple Music session was unchanged during each selection. No new connection event. |
| Saved connection · `d18saved60` | 10/10 cold launches and 10/10 warm returns with the DX340 asleep, no new player wake marker and both players still paused. Nine cold launches succeeded on the first attempt and one recovered automatically. Cold median 1.37 s, maximum 2.55 s. Warm median 0.44 s, maximum 0.50 s. |

For these runs the wired headset route was at 34. Both devices were powered by USB. Wi-Fi was restored after the offline checks. Playback was observed from source state and advancing position. These tests did not measure the headphone signal.

## Start and shuffle a downloaded playlist

**Verified on Companion 117 and Remote 61**, 19–20 December. On the Pixel, **Play from start** and **Shuffle** used the two controls in Apple Music’s playlist header over Bluetooth. Each tap sent one selection. The header stayed at the same coordinates through playback, pause and the next selection. We checked the source screen, the phone’s mini player, Apple Music’s queue and advancing playback. The DX340 was asleep before all taps except the return from active Shuffle on the large list.

| Playlist and local run | Start | Shuffle | Play from start again |
| --- | --- | --- | --- |
| Favourite Songs · `d19pl61b` | **Birthday Song** after 3.58 s | **Fleeting Girl** after 4.08 s. Same seven songs in a different order. | **Birthday Song** after 4.14 s. All seven titles back in their original order. |
| AAA · `d20large61` | **One Night Animal** after 4.06 s. The first six titles matched the opening view. | **BLOOD on FIRE (15thbest)** after 4.48 s. The 101 visible entries changed. | While Shuffle was playing, **One Night Animal** returned after 2.70 s. All 101 visible titles were back in their original order. |

The times are the first observed playing states after tapping. For AAA, Apple Music exposes a window of the queue. We could not compare the entire playlist membership. During active Shuffle the Android media session held its original position until pause. Two samples of the same active Apple Music audio track showed an increase of 380,160 frames at 44,100 Hz over 8.74 s. The other five selections advanced to paused positions between 7.99 and 9.26 s. Both runs were offline, with no connection change. Mango stayed paused, the wired level stayed at 34 and Wi-Fi was restored. These checks establish observed playback. They do not measure the headphone signal.

**Earlier test stops.** `d19pl61` stopped before the first tap because the test compared a normalized title against a mixed-case string. In `d19plLarge61` Apple Music started **One Night Animal**, then **SAVE YOUR SOUL** on Shuffle. The test required an advancing position before pause. It stopped while that field still said zero. Cleanup via the local adapter paused at 9.29 s. The new run above sampled the active audio track directly and used the phone to return from Shuffle.

### Returning to a playlist after scrolling

**Verified on 117 and 61.** `d20scroll61` exposed the end of the seven-song list on the DX340. The Pixel returned to the top and shuffled to **Fleeting Girl** in 3.99 s. **Play from start** restored the seven songs with **Birthday Song** first in 4.08 s. The buttons stayed in place through both taps. In `d20scrollAAA61` two swipes moved the AAA header off both screens. The phone returned to the beginning while the player stayed on later tracks. Shuffle brought the player back to the verified header and started **Mikansei** in 11.30 s. **Play from start** restored the 101 visible entries in 4.13 s.

**Slow on 117 and 61.** In `d20deep61` the Pixel scrolled 12 times down and four times back to the buttons. Shuffle required seven separate reads over Bluetooth. The phone issued the selection 19.33 s after the first read began. **Circle** was first observed playing 21.86 s after tapping. It advanced to 7.61 s before pause. A new **Play from start** tap returned to **One Night Animal** and the first 101 titles in order.

**Failed on 117 and 61.** In `d20deepLong61` the phone scrolled 22 times down and eight times back. The DX340 still showed later songs. From sleep, **Shuffle** led to ten BROWSE requests. All returned successfully, but the last finished at 27.28 s, past the 25 s tap limit. The phone reported “Couldn’t verify this playlist” and offered **Reload Playlists**. No playback command was sent. Both paused positions, the entire 101-entry queue and the connection were unchanged. This failure occurred while Bluetooth was healthy.

**Verified on 118 and 62.** In `d20deepLong62` the Pixel repeated 22 swipes down and eight back on AAA. With the DX340 asleep, **Shuffle** needed one read. Companion verified the last visible rows before returning through Downloaded to the same playlist and checked the opening rows and both controls again. The phone sent one selection after 8.15 s. **Kuchibirukara Romantica (Mitsuhiro Hidaka Ver.)** started in 10.83 s and advanced to 8.03 s. **Play from start** restored the previous 101 visible titles with **One Night Animal** first. The buttons stayed in place. The connection stayed up.

**Changed list rejected on 118 and 62.** In `d20stale62` the Pixel scrolled six times down and back to the header. We then scrolled the DX340 itself within the same window and put it to sleep. One Shuffle tap ended with `STALE_LIBRARY` in 1.77 s. The player stayed on the moved rows. The phone showed **List changed** and **Reload Playlists**. Neither the tap nor reloading and reopening AAA started a song. Both paused positions and all 101 queue titles stayed unchanged. A separate **Play from start** tap started **One Night Animal** after 4.09 s. It advanced from zero to 8.72 s before pause. Both runs were offline on the wired output at 34, with Wi-Fi restored afterward.

### One tap back to the controls

**Verified on Companion 118 and Remote 63.** In `d20short63` the phone scrolled 22 times down AAA, then the DX340 display was turned off. Tapping the arrow beside the title on the Pixel exposed both playlist buttons and the opening rows. We observed no Bluetooth writes for 10.58 s. The DX340 stayed asleep, both paused positions matched and all 101 visible queue titles were unchanged.

With a separate tap, **Shuffle** issued one read and one selection. **I’ll Be There (15thbest)** by AAA was playing after 11.39 s and advanced to 7.60 s. **Play from start** restored **One Night Animal** and the 101 visible titles in their original order. It was playing after 4.52 s and advanced to 9.16 s. Both buttons stayed in place. Wi-Fi was off on both devices, the connection stayed up, the wired level was 34 and Mango remained paused. The test restored Wi-Fi and left both sources paused. The Android and iPhone widget tests also cover the shortcut across a tab switch and a tap held while the list expires.

## Offline checks with Companion 118 and Remote 63

**Verified Apple Music.** In `d20mx63` the Pixel started 20 of 20 downloads from sleep across five albums and two playlists. Seven were outside the complete preceding queue, including **Kuchibirukara Romantica** by AAA after a 101-title queue. All 20 selected rows kept their bounds and remained available before, during and after selection. We observed the requested track and advancing position, then paused between 6.37 and 7.10 s. Neither device had a default network. No reconnect was recorded. Wi-Fi was restored afterward.

All 96 requests succeeded. These included 36 browse requests, 20 selections, 20 reads of current state and 20 pauses. The median, 95th percentile and longest request-to-reply times were 2.05, 4.65 and 6.14 s for browsing and 4.60, 5.31 and 5.37 s for selections. Reply times measure the protocol. Timing playback and checking the source are separate steps.

**Verified all 20 Mango selections in two runs.** The Pixel opened Music and chose 17 FLAC and three WAV files in four folders through Mango. The DX340 display was off before each choice. The requested title, artist and album matched and each track advanced from zero to 5.99–6.79 s before pause. The phone row stayed in place. Apple Music did not change. We observed one selection and one pause per file, with wired output at 34.

**Interrupted cleanup.** `d20music63` finished nine Gold Symphony and four WAY OF GLORY files. Case 20 was the 13th selection in this order. After pausing and checking **Next Stage**, ADB lost the player during cleanup. Wi-Fi was restored. We retrieved the report on the existing connection and verified 47 successful requests. Both paused positions were unchanged through the interruption. We intentionally reopened Remote and started a new offline session, `d20music63b`, for the seven remaining tayori files in two concert folders. All 32 requests succeeded. No new connection was recorded during either measured interval. The 20 files were not one uninterrupted run.

**Verified reopening the phone app.** In `d20saved63` all ten fresh launches authorized the saved Pixel without manual steps. Eight succeeded on their first attempt. Two recovered automatically. Median time to the authorization event was 1.76 s and the maximum was 3.66 s. The ten foreground returns each sent one state read, with a median of 422 ms and a maximum of 484 ms. All 20 had visible playback controls. The DX340 process, wake and sleep times, paused positions and output did not change. Both devices were offline for the checks.

### Powered sleep on 118 and 63

**Interrupted.** `d20hold63` stopped at the ninth sample, 239.985 s after the first. The Pixel display came on. Android logged `WAKE_REASON_TAP`. The phone app was still in the background. The DX340 display remained off, its Bluetooth link and both foreground services stayed up, and both paused positions were unchanged at all nine samples. The report contained seven browse requests and one state read across setup and cleanup, with no reconnect or playback command. Wi-Fi was restored. The planned 30 minutes and return controls did not complete in this run.

**Verified on a separate repeat.** `d20hold63b` ran offline for 1,829.907 s with both devices powered by USB. We checked both displays off, the Companion window closed, Remote behind Home, wired volume 34 and both tracks paused. All 62 samples passed. Neither device recorded a display wake. The phone sent no commands. The controller stayed connected to the same Companion process.

Reopening Remote returned to the same album and made one state request. **Blood on Fire** continued from 7.57 s and paused at 13.16 s without waking the DX340. The Pixel then selected **Zero** with a fresh tap. The song was absent from all 27 previous entries. Apple Music woke and played the requested recording. Pause held at 6.54 s. The phone row stayed enabled and at the same position. Unplugged sleep remains untested on this pair.

### Changing the audio output on 118 and 63

**Verified at the desk with Windows as the second Bluetooth device.** In `d20route63` the already paired Windows 11 PC opened its audio receiver while the Pixel controlled the DX340. Wi-Fi remained available. The DX340 display was off during the switch. Its output changed from wired at 34 to Bluetooth audio at 50. Both sources stayed paused at their previous positions. The Pixel opened Albums and **AAA 10th Anniversary Best** with that route active. The player display came on for browsing.

After closing the receiver we confirmed wired output at 34 and put the player back to sleep. The Pixel selected **Blood on Fire** by AAA in one tap without Refresh or manual playback. It was absent from all 101 previous queue entries. We saw it playing after 5.25 s and paused it at 7.57 s. All nine requests succeeded on the same connection. No track was started through the PC. Windows mute and volume were unchanged and the test sent no volume commands.

**Verified Restart after a stopped session.** Disconnecting the receiver changed Mango from paused at 6.31 s to stopped at zero. In `d20restart63` the Pixel switched to Mango and tapped **Restart** once. **白日夢** by tayori started from zero, with a reply after 3.11 s. Pause held it at 6.55 s. The DX340 stayed asleep, the last wake and sleep times stayed unchanged and Apple Music stayed paused. All four requests, including the return to Apple Music, succeeded without a reconnect. This covers starting over when the previous position is unavailable.

## Editing a search while the player is responding

**Reproduced in both phone interfaces.** The phone could still send the original song selection after the person changed the filter during a long lookup. Editing a search queued behind an automatic page could also send the earlier query. A press held across a text change could activate a still-matching song or submit a different query on release. Tests with a delayed read and a simulated bridge reproduced these failures on the Android and iPhone layouts. These are distinct from the hardware reports above.

**Changed in [Remote 64](https://github.com/JimmyLeung-GNS/DX340Remote/commit/cbaa33b2d341a7e9619b7147cd1592976f010887).** An edit retires the earlier tap, cancels an unsent song query and stops automatic paging. An already sent read must finish with a valid reply. It cannot continue the old selection. A new, explicit search can wait for that read. A further edit cancels that queued query. A timeout, expired list, changed track, lost permission or session, leaving the tab or putting the app in the background cannot trigger a delayed Play. These changes cannot recall playback that was already sent.

When the first local match is at least six screenfuls from both the opening and the live rows, the phone offers **Search downloads may be faster.** This is a hint based on the current player’s visible row count. The hint stays in place during the lookup. Typing alone sends no query. A fresh tap still chooses which result to play.

**Local verification.** All 303 tests in `test/reopen_section_test.dart` passed. The full suite passed 750 tests and `flutter analyze --no-pub` was clean. Physical iPhone behavior remains unverified.

**Verified on the Pixel and DX340 while offline.** In `d20filter64`, the Pixel reported 396 loaded songs after 57 swipes. The captures showed 382 positions as we scrolled. The search shortcut returned to the field. Typing **Aporia** found row 167 and displayed the new hint with no Bluetooth write. The Apple Music view on the player stayed in place.

With the player asleep, we tapped **Aporia** and replaced the text 3.77 s after starting the tap. After 31.69 s the new text remained. The only read finished after 5.09 s, after the edit. No Play or automatic search followed. Both paused sessions and all 21 queue entries were unchanged.

We typed **Aporia** again and deliberately tapped **Search downloads**. The single read returned in 4.68 s. Apple Music and the Pixel showed the same one result. A fresh tap from sleep played **Aporia** by Yorushika outside the previous queue. The position advanced from 0.00 to 6.10 s. The row stayed enabled and in place. One selection, one Pause, no reconnect. The original [long-filter timeout](#finding-a-downloaded-song) remains a separate result.

## Twenty offline selections on Remote 64

In `d20mx64` the Pixel and Companion 118 completed 20 of 20 selections from sleep across five albums and two playlists. Seven were outside the entire preceding queue. In each case we checked the selected row before, during and after playback, read the source title and advancing position, and paused. The rows stayed enabled and in place, including **Winter Lander!!**. The observed pause positions ranged from 6.37 to 7.47 s.

All 96 requests completed without a reconnect, page retry or extra selection. The following times are phone request to terminal reply. They measure a different interval from advancing playback or time to audible sound.

| Request | Count | Median | 95th percentile | Longest |
| --- | ---: | ---: | ---: | ---: |
| Browse | 36 | 2.036 s | 4.557 s | 4.568 s |
| Play selection | 20 | 4.506 s | 4.949 s | 5.038 s |
| Read state | 20 | 0.267 s | 0.347 s | 0.598 s |
| Pause | 20 | 0.436 s | 0.468 s | 0.488 s |

## Bluetooth drops during a downloaded song search

**Reproduced on Remote 64.** In `d20drop64` the Pixel submitted **Aporia** in Songs with the player asleep. After the first browse request reached Companion, the player woke and we interrupted Bluetooth on the DX340. With Bluetooth back on, the saved connection returned in 10.063 s. The large recovery button said **Open Playlists**. The old draft had gone. A separate tap on the **Songs** tab opened the unfiltered list in one request (5.225 s). Both apps stayed paused at their original positions. The wrong prompt and successful reconnection are separate observations.

**Changed in [Remote 65](https://github.com/JimmyLeung-GNS/DX340Remote/commit/df932e6e4c049e798a9094fd06fd63d92d86febc).** The two native bridges can discard a loading page on a disconnect. Remote remembers which section to offer while Library is still in front. It checks the saved player, source session and browsing permissions again on return. It keeps no search term, page, folder identifier, row or playback action to resend. A different player or session starts with Playlists. Backgrounding or leaving Library clears the shortcut.

**Local verification.** Both phone layouts initially failed the lost-search test. Further tests caught a stale hint after leaving Library, after backgrounding, and after an unexpected loading frame. All 455 tests in `apple_library_test.dart` and `reopen_section_test.dart`, the full 778-test suite, Dart analysis, and the signed Android release build passed after the changes. Physical iPhone tests remain open.

**Verified on Remote 65.** With Companion 118 unchanged, `d20drop65` repeated the offline test on the same paused track. The interruption ended the pending request with `connection_lost`. After 9.969 s from the command to enable Bluetooth, Companion logged the new controller connection. Until a new tap, Remote sent only HELLO and AUTHORIZE.

The main button now said **Open Songs**. Tapping it once issued a fresh request that completed in 5.020 s. Both screens showed the unfiltered list starting at **A・RA・SHI**. No search term, selection or Play returned. Both positions, processes and the wired level were unchanged. The DX340 was asleep before the interruption and before the new tap. The two connection times describe individual observations.

## Offline checks with Companion 118 and Remote 65

### Playlist controls after a cold start

**First attempt stopped.** We stopped Apple Music while it was paused, with Mango also paused. The Pixel offered **Choose a song** from the player screen. One tap reopened Playlists from sleep. In `d20cold65`, Apple Music restored the same track at 6,803 ms instead of 6,806 ms. The strict position comparison failed. No Play or Shuffle was tested in that run.

**Verified repeat.** For `d20cold65b` we kept a separate comparison of the reported position across process restart, allowing a difference up to 20 ms and recording the exact values. Both readings were 6,803 ms. Wi-Fi was off on both devices. After one tap on **Choose a song**, the first request started the missing Apple Music session. Remote received the first successful Playlists response 10.75 s from the original request. An additional page loaded and the phone capture showed AAA by 18.29 s. All three requests were reads. Nothing played until the playlist action.

After 22 swipes in **AAA**, the player no longer showed the header. With the player asleep, the up arrow on the phone restored **Play from start** and **Shuffle**. There were no writes over 10.402 s and all 101 visible queue entries stayed unchanged. The player remained asleep. We then tapped each action separately, once, starting with the player asleep both times.

| Phone action | First observed playing | Track on the DX340 | Paused position | Queue comparison |
| --- | ---: | --- | ---: | --- |
| Shuffle | 10.812 s | Music!!! | 7.416 s | All 101 positions differed from the ordered reference |
| Play from start | 4.047 s | One Night Animal, AAA DOME TOUR 15th ANNIVERSARY | 8.896 s | All 101 visible titles matched the ordered reference |

Each action used one read to verify the playlist and one play request. The phone buttons stayed in place. We confirmed both tracks on the source with advancing position. Mango stayed paused and the link stayed connected. The comparison uses the [previous ordered queue](#start-and-shuffle-a-downloaded-playlist). It covers the 101 titles exposed by the source.

### Losing Bluetooth before Shuffle

After six swipes in AAA, the phone returned to the playlist buttons. We tapped **Shuffle** with the DX340 asleep and turned off the player’s Bluetooth during the verification read. The read was accepted and then lost its connection. The phone had not sent a selection. In `d20shuffle65`, Companion recorded the returning link 10.078 s from the command to enable Bluetooth. Only HELLO and AUTHORIZE followed the lost read.

After 38.156 s the same track was paused in each source at the original position. All 101 visible queue entries were unchanged. Neither old playlist button could trigger playback. One fresh tap on **Open Playlists** brought back the list, with both sessions and the queue still unchanged. Neither app process restarted. This case interrupted verification before playback. [A selection can already have reached the player when a connection drops](#bluetooth-drops-during-a-song-selection).

### Twenty Apple Music downloads from sleep

The Pixel completed 20 of 20 selections in `d20mx65`. Fifteen were from five albums and five were from two playlists. Each started with the player asleep. The selected row was usable at the same coordinates before the tap, during playback and after pausing. Apple Music showed the intended song and the position advanced in all 20 cases. **Kuchibirukara Romantica** was absent from all 101 entries in the preceding queue. Six other songs were outside their respective prior queues.

There were 96 successful requests, no reconnects and no page retries. The play request reply took a median of 4.774 s. The 95th percentile was 105 ms to the Bluetooth write response and 5.343 s to the final reply. These readings exclude time to find the album. The observed pause positions were 6.284–7.077 s. Mango and wired volume 34 were unchanged. [Compare the other build pairs](../phone-reliability-runbook.md#compare-the-recorded-android-builds).

### Reconnect during an album selection

Before each trial the player was asleep. We used Albums to choose a song on the Pixel, then turned Bluetooth off and back on at the indicated point. Both single selections reached the player. Both lost their replies. The only automatic requests on return were HELLO and AUTHORIZE. The phone showed the current song and offered the original section. Old song rows were unavailable.

| Moment of interruption | From Bluetooth enable to connection | State on return | First new list request |
| --- | ---: | --- | --- |
| `d20early65` while waking for **Zero** | 11.156 s | **MAGIC** stayed paused at 7.077 s. The phone showed Play. | **Reload Albums** in 5.949 s |
| `d20late65` after **Kuchibirukara Romantica** started | 10.312 s | Apple Music kept playing. The phone showed Pause. We paused at 23.264 s before opening the list. | **Open Albums** in 5.660 s |

The selection replies were marked `connection_lost` after 1.359 s and 8.971 s respectively. Both sessions stayed on the wired route at 34. No Mango change, extra selection or process restart. The disconnect was intentional. See [the older failures and fixes](#bluetooth-drops-during-a-song-selection).

### Reopening Playlists after the first request fails

The approved Pixel opened Library with the DX340 asleep on the wired output. We interrupted the first request after the player woke, then put the player to sleep before the next tap if needed.

| Test | First read | Connection | Fresh tap on Open Playlists |
| --- | --- | --- | --- |
| `d20focus65` forced display sleep | `UI_SCREEN_UNLOCK_REQUIRED` in 3.621 s | Stayed connected | First page in 4.416 s, next in 2.486 s |
| `d20radio65` player Bluetooth off and on | `connection_lost` in 1.272 s | New controller connection in 11.469 s from enabling Bluetooth | First page in 4.917 s, next in 1.954 s |

Neither test repeated the original request on its own. The phone waited for the new tap. Both processes, paused positions and volume stayed unchanged. We made no playback request. These are controlled interruption trials on an unlocked DX340. A secure lock still requires local attention.

### Twenty local Music files on 118 and 65

**Verified in a single offline run.** In `d20music65` the saved Pixel connection carried all 77 requests without an error or reconnect. The phone opened **Internal storage → Music** and selected 17 FLAC and three WAV files with the display off before each tap. Mango reported the exact title, artist and album. The selected row stayed enabled at the same coordinates before playback, while playing and after Pause. Each position advanced from zero to 5,993–6,647 ms. Apple Music stayed paused. Wired output remained at 34.

| Folder | Selections | First selection in the folder | First matching playing state from that tap |
| --- | ---: | --- | ---: |
| Gold Symphony | 9 FLAC | CALL | 8.73 s |
| WAY OF GLORY | 4 FLAC | OPENING VTR | 6.48 s |
| 1st Live | 3 WAV | Intro | 11.34 s |
| LIVE TOUR “magic” | 4 FLAC | envision | 6.48 s |

The phone returned to the first song of Gold Symphony after eight later tracks, then selected the first song in WAY OF GLORY. The two recordings of **白日夢** each matched their respective album. The player reopened Apple Music Playlists at the end without starting it. See `mangoFiles65`. The [earlier USB interruption](#offline-checks-with-companion-118-and-remote-63) remains a separate two-part run on Remote 63.

The 11 Music folder reads took 210–615 ms. Selection replies took a median 3.05 s and a maximum 10.266 s. The 95th percentile was 101 ms for write responses and 7.972 s for selection replies. PC observations include tap injection and polling. Median time to the first matching playing state was 3.73 s. The slowest was the first WAV, when Mango navigated five steps to a different artist. No observation measures time to first sound.

### Opening Music without waking Apple Music

**Verified in `d20categories65`.** The Pixel was on Player with Apple Music selected. It switched to **Mango Player**, opened **Library** and then **Mango categories**. The root was **Internal storage → Music**. The DX340 display was off throughout these steps, with unchanged sleep and wake times. The two reads took 471 ms and 247 ms.

Choosing **Playlists · assisted** instead woke the player and opened Mango. The list took 6,881 ms. Mango showed **New Playlist** with no existing playlists. Remote showed **Mango playlists** and an empty folder. We created nothing. The five requests included the source change back to Apple Music. Neither song, position nor volume changed. The existing Apple Music playlist actions do not establish support in Mango. See `mangoPlaylistInventory65`.

### Repeated controls on 118 and 65

**Interrupted first Mango run.** On `d20controlsM65` all 70 controls through 14 cycles matched the expected source, row, title, state and phone buttons. Tap 71 sent Next. The DX340 reported **花がら** playing in 469 ms, but ADB lost the Pixel while reading its screen. The local cleanup paused Mango at 1,831 ms. We excluded tap 71 from fully verified controls and stopped that run.

**Bluetooth did not disconnect.** When the Pixel returned, `d20abort65` found the same two app processes. The matched phone report had 88 successful terminal replies, including Next at 119 ms, with no connection change. This interval includes setup, state reads and the source change. Sleep and wake times were unchanged at the interruption. The same title was then visible paused on the phone. See `interruptedControlsMango65`.

**Queue preparation.** The Pixel navigated to **04. 白日夢.flac** in Music with no change to the DX340 sleep and wake times before the tap. Selecting the file woke Mango. It advanced to 6,153 ms at Pause. The preparation check for `d20seedM65` expected the screen off too early, before putting it back to sleep. All seven requests completed. We confirmed the display was off, both sessions paused and output 34 before beginning a new run. On the repeat, the same tap 71 showed **花がら** playing on the phone with Pause available. The first matching DX340 observation took 422 ms.

**Verified on a fresh Mango run.** `d20controlsM65b` began on **白日夢** and finished on **砂の城**. All 20 Next, 40 Pause and 40 Play controls matched the expected song, public queue ID, media state and phone UI. No screen capture needed a retry. The closest tap was an estimated 6.118 s before the song would have ended on its own. Apple Music stayed paused at the same position. All 124 requests succeeded, including the starting Play, final Pause, two source changes and 20 state reads outside the 100. No connection, sleep or wake change. The DX340 stayed on wired output at 34.

**Verified on Apple Music.** `d20controlsA65` began on **Blood on Fire** (27-item queue) and finished on **Party It Up** (7-item remaining queue matching the expected 3-title prefix **Party It Up**, **Love Is In the Air** and **Koiototoamazora**). All 20 Next, 40 Pause and 40 Play controls matched the expected ordered title, shifted active row `0`, media state and phone UI, with zero screen-capture retries. Minimum estimated remaining duration before any natural track end was 168.932 s. Mango stayed paused on **SHOUT & SHAKE** at 6,895 ms throughout. All 122 requests succeeded, including the setup Play, cleanup Pause and 20 automatic state reads outside the 100. No connection, process, host-epoch, sleep or wake change occurred, and wired output remained at 34.

| Source and action | Confirmed taps | Write response p95 | Reply p95 | First matching DX340 state p95 | Slowest state observation |
| --- | ---: | ---: | ---: | ---: | ---: |
| Apple Music · all | 100/100 | 96 ms | 445 ms | 657 ms | 1,062 ms |
| Apple Music · Next | 20/20 | 98 ms | 138 ms | 906 ms | 1,062 ms |
| Apple Music · Pause | 40/40 | 95 ms | 361 ms | 469 ms | 469 ms |
| Apple Music · Play | 40/40 | 92 ms | 451 ms | 484 ms | 485 ms |
| Mango · all | 100/100 | 100 ms | 461 ms | 500 ms | 532 ms |
| Mango · Next | 20/20 | 94 ms | 134 ms | 485 ms | 500 ms |
| Mango · Pause | 40/40 | 97 ms | 359 ms | 500 ms | 532 ms |
| Mango · Play | 40/40 | 101 ms | 477 ms | 500 ms | 516 ms |

These observations start when the PC issues the tap and include polling. A phone reply to Next confirms dispatch. We checked the resulting song independently on the player and phone. See `currentPlaybackControls65` and [the offline checks](../phone-reliability-runbook.md#repeated-controls-without-touching-the-player).

### Reopening the saved player on 118 and 65

**Verified at the desk with both devices offline.** In `d20saved65` we alternated ten launches of a stopped Remote with ten returns from the phone’s Home screen. All ten fresh launches authorized on the first attempt with only HELLO and AUTHORIZE. All ten Home returns submitted exactly one GET_STATE. No manual connection, browse, Play or Pause was needed.

| Android observation | Verified | First attempt | Minimum | Median | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Launch to authorization observed by Companion | 10/10 | 10/10 | 938 ms | 1,343.5 ms | 1,734 ms |
| Return from Home to phone submitting a state read | 10/10 | 10/10 | 360 ms | 406 ms | 484 ms |

We checked visible controls separately after each event. All 20 showed Play and Refresh. These timings end at the authorization event or state request. They exclude rendering and the time waiting for a state reply after submission. The same Companion process stayed in the background. The DX340 sleep and wake timestamps, paused sessions, wired output and volume 34 were unchanged. See `savedPhoneReturns65`. This measures a nearby saved player on USB power. Bag distance, new discovery, walking out of range and a physical iPhone remain separate.

### Switching apps while music plays on 118 and 65

**Verified in `d20live65`.** The Pixel selected Mango Player from Player, entered Music and reached the album with the DX340 still asleep. The wake and sleep timestamps matched the ones before switching apps. To reproduce a cold start we stopped Apple Music while it was paused. No selection was sent until the phone tapped **CALL**. One early observation showed the new queue ID and the previous title. The next showed CALL. We required a matching song and advancing playback.

Mango kept playing CALL while the phone opened Apple Music and browsed an album. The first read returned `APPLE_SESSION_STARTED` in 3.394 s. The follow-up read succeeded in 7.467 s without a second user tap. **Winter Lander!!** played after the selection. Its title appeared in the preceding 21-item queue, so this run only covers switching sources. While it was playing we browsed back to Music on the phone with the DX340 asleep. **SHOUT & SHAKE** started on the next tap.

Across 69 samples during three transitions, we never observed two simultaneous playing sessions. The outgoing song was paused when each new title reached Playing. That sampling cannot exclude brief acoustic overlap. All three rows retained their coordinates and remained available. The last tap on Pause stopped progress at 6,895 ms. A fresh visit to Apple Music reopened Playlists with the sessions unchanged. There was one new-session reply among 28 requests, no additional selection and no reconnect. See `activeSourceSwitches` for first and later position estimates and the final paused readings.

### Consecutive Apple Music selections on 118 and 65

**Verified in `d20flow65`.** All eight selections started with the DX340 display off. After the first, we browsed and selected seven more times while the previous song played, without an intervening Pause. The complete visible queue immediately before each choice contained 25, 27, 25, 72, 5, 4, 7 and 101 entries respectively. Five titles were outside that queue.

| Downloaded collection | Selection order | Outside the immediately preceding queue |
| --- | --- | --- |
| AAA 10th Anniversary Best | Blood on Fire, Winter Lander!! | Blood on Fire |
| AAA 15th Anniversary All Time Best | Friday Party (15thbest) | Friday Party (15thbest) |
| Favourite Songs | Koe, Fleeting Girl, Birthday Song | Koe and Birthday Song |
| AAA | One Night Animal, MAGIC (both live) | One Night Animal |

The phone showed the matching song and Pause control, kept the same row enabled in place and received a refreshed list after every selection. The player showed each title and its estimated position advanced. The only Pause was at 10,652 ms on MAGIC. Mango stayed unchanged. All 39 requests succeeded, including 22 browses, eight song selections, eight state reads and one Pause. No reconnect. See `activeSongChanges65` for recorded names and position samples.

### Transfer state on 20 December

**Verified at 04:30 Hong Kong time.** After the eight-song sequence, `d20seed65` selected **Blood on Fire** from AAA 10th Anniversary Best, outside the 101 entries of the prior queue. All nine requests succeeded. The row remained enabled in place. Apple Music was paused at 6,328 ms. Mango was still paused on SHOUT & SHAKE at 6,895 ms. See `seedApple65`. This prepares the queue for a future run. It is not the 100-control Apple test.

Both installed APKs matched the recorded hashes. The DX340 display was off and the approved Pixel had Remote in front. Companion ran in the background. Both devices had Bluetooth on and Wi-Fi restored. Wired volume 34, storage mount, access and preferences matched the baseline. After transfer, the two outstanding 118/65 trials (`d20controlsA65` above and `d20hold65` below) were completed on the unchanged installed APKs without reinstalling or altering approvals.

### Powered sleep on 118 and 65

**Verified offline on USB power.** Following `d20controlsA65` (paused on **Party It Up** at 20,396 ms with a 7-entry remaining queue), `d20hold65` opened **Albums → AAA 3rd Anniversary Live 080922-080923 Nihonbudoukan** on the Pixel, confirmed **Track 1, Zero** enabled at `[47,1367][1033,1520]`, turned off the DX340 display, placed Remote behind Home and put the Pixel display to sleep with the Companion window closed.

All 62 samples over **1,830.125 s** passed with zero read retries. Neither display woke, the phone submitted zero Bluetooth writes, and Companion logged zero disconnects or reconnections. Host and phone PIDs, host session epoch, wake and sleep timestamps, both paused sessions and wired output 34 remained unchanged throughout.

Reopening Remote returned directly to **AAA 3rd Anniversary Live 080922-080923 Nihonbudoukan** with **Track 1, Zero** at identical bounds `[47,1367][1033,1520]` and submitted one `GET_STATE` (86 ms write acknowledgement, 240 ms reply). Using the bottom bar, Play and Pause advanced **Party It Up** from 20,396 ms to 25,876 ms (473 ms and 342 ms replies) while the DX340 display stayed off with unchanged wake and sleep timestamps. A single fresh tap on **Track 1, Zero** then woke Apple Music and started **Zero** outside all 7 entries of the preceding queue (`PLAY_ITEM` write acknowledgement 97 ms, reply 4,904 ms; first observed playing at 3.06 s). Pause stopped **Zero** at 6,398 ms (456 ms reply) with the row still enabled at `[47,1367][1033,1520]` and `renewal` published. Mango stayed paused on **SHOUT & SHAKE** at 6,895 ms, wired volume stayed at 34, all 13 requests after authorization succeeded without a connection change, the DX340 display was turned off and Wi-Fi was restored on both devices. See `poweredSleep65`. Unplugged continuous sleep remains separate.

**Handoff state rechecked at 22:26 Hong Kong time on 20 December.** Both installed APKs still matched Companion 118 and Remote 65, Apple Music remained paused on **Zero** at 6,398 ms, Mango remained paused on **SHOUT & SHAKE** at 6,895 ms, wired output was at 34, DX340 display was off with Companion running in the background, Pixel Remote was connected on Apple Music, both Wi-Fi and Bluetooth radios were enabled, and mounted SD storage plus all preference digests matched the baseline.

## Remaining scope

The original street accessory, walking range, unplugged sleep, a personally signed physical iPhone and Watch remain separate tests. Other Apple Music versions, locales, locks, app notices and unsupported screens can still require the player. Recheck the installed hashes and layout before testing another build. Keep the SD Card setting and live output. A queue skip, screenshot by itself or successful Bluetooth write cannot establish that a downloaded selection played.
