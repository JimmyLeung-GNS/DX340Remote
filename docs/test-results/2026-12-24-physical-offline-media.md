# Offline lyrics and cover checks on the DX340

24 December 2026, Hong Kong time. This follow-up to the [first offline build](2026-12-24-offline-lyrics-covers.md) uses the Windows checkout at `b2d1b5ead461c7ea14b4d4e4b1cec1dcb27ef977` plus local changes. The [phone guide](../connection-guide.md#read-lyrics-on-the-phone) explains when to select a recording and how to keep a copy before going out.

## Physical results

**Current builds at 15:44 HKT.** Remote `c037201d…` and Companion `8d90079d…` were installed in place. The [physical Pixel checks](#offline-bluetooth-on-the-pixel-9a) verified both current covers and a saved Mango recording across restarts. Apple Music returned the expected empty state for an instrumental. The phone checks for vocal tracks and library thumbnails remain open.

**Player checks at 10:20 HKT.** Companion `8d90079d…` is installed. The [latest trials](#return-from-lyrics-to-downloaded-songs) confirmed both current covers with the display off, 75 timed lines for the chosen Mango file, two Apple Music vocal excerpts and an offline return from Lyrics to Songs with five previews. The [20-page offline check](#twenty-offline-pages-and-save-covers) found previews for 102 of 159 distinct rows. The earlier results below apply to `cef8c82f…` unless another build is identified. The [measurement file](2026-12-24-physical-offline-media.json) separates the builds.

**Updated in place on the DX340.** The iBasso DX340 runs Android 13 (build `eng.iBasso.20260812.181952`), Mango Player 4.1.37 (240) and Apple Music 7.1.0 (1635). Compared the package names, version codes and signing certificate digests with the installed APKs before using `adb install -r`. Read back each installed SHA-256. Only Companion and its existing, separate test runner were updated on the player. The two music apps stayed at their original versions.

**Earlier Pixel USB issue, resolved at 15:31 HKT.** Windows retained a USB device entry from 22 December. The USB interface did not return its string descriptors, ADB saw only the physical DX340, and no wireless debugging endpoint appeared. ADB restart and endpoint resets did not restore it. Windows denied a targeted device restart. The installed ADB 36.0.0 could not read the serial number. An isolated ADB 37.0.3 session also returned Windows error 31 for both descriptor reads and a USB write. It exited without replacing the system SDK or changing the driver. Bluetooth controller connectivity on the DX340 cannot establish the phone's installed build or what its screen shows. No phone installation was attempted during this failure. The Pixel returned on a fresh USB connection.

### Paused sources with no internet

The DX340 reported Bluetooth on, Wi-Fi off, mobile data off and no default network. The test APK used the installed source adapters with an isolated test session. It inspected two existing paused sessions without sending playback, seek or volume commands. Two complete repeats after the fix started and ended with the display off and unchanged sleep and wake timestamps. These measurements cover the player side. See the separate [Pixel trial](#offline-bluetooth-on-the-pixel-9a) for Bluetooth delivery.

| Paused track | Verified current cover | Offline lyric result |
| --- | --- | --- |
| Mango · ONE OK ROCK · The Beginning | Decoded JPEG, 256 × 256, 11,587 bytes | **Passed by explicit choice twice.** The album tag omits “TOUR” from the 2026 folder name. Automatic matching declined. **Find in Music** offered 15 candidates, marked partial, with that concert first. Selecting `04. The Beginning.flac` from the exact folder returned its 3,733-byte file with 75 timed lines. |
| Apple Music · Yorushika · 夏、バス停、君を待つ | Decoded JPEG, 256 × 253, 17,192 bytes | **Instrumental.** Both local reads found no match. The folder search returned zero choices and was complete. A separate visible-panel check returned zero lines on both builds. |

Both JPEG digests matched the public session's artwork key. The sample grids had 40 and 78 distinct colors respectively. The Mango folder list itself reported 22 neighboring lyric files among 25 entries. It supplied names and lyric indicators, without per-file cover thumbnails. The current-track picture is a separate feature. No automatic match was inferred from a title or a similar concert name.

**Additional Mango screen check at 08:42 HKT.** With no default network, reopening Mango’s existing activity showed the matching song, artist and album at 01:58 of 06:22. The custom lyric view exposed zero characters through the accessibility tree. An in-memory check of the rendered area was insufficient to confirm the current cue. The verified lyric result above comes from the neighboring file. No screen text was retained. Both session positions and level 35 were unchanged, and Wi-Fi and the launcher were restored.

**Original Apple Music screen check.** [Yorushika’s official track list](https://yorushika.com/news/detail/10371) identifies this song as an instrumental. It is a useful empty case. The vocal results below address offline lyric availability. A separate request could wake the player. The current title and cover matched the source UI. The selected lyrics control had no visible lyric rows. After a direct check it was disabled, still with no lines. The first two timed reads returned `LYRICS_UNAVAILABLE` after 6,733 and 7,293 ms. A later check from the mini-player returned no lines in 7,382 ms. The song’s nine-item menu had no separate lyrics option. With the same song explicitly expanded, the selected lyrics control still exposed zero lines after 6,776 ms. No matching file appeared in the earlier 1,481-file inventory. The local Japanese artist folder did not have a lyric file for this song. No online lyrics search was performed. The earlier [iPhone panel results](2026-12-23-iphone-volume-apple-lyrics.md) involved other tracks and conditions.

### Apple Music vocals with the player offline

**Six of six panel reads returned matching excerpts.** At 09:20–09:25 HKT the installed Companion checked two vocal tracks from the existing Apple Music queue. Bluetooth stayed on. Wi-Fi and mobile data were off with no default network. The DX340’s own Next and Previous buttons moved between paused songs. The test never tapped Play. The table counts returned lines, which can include translations. It does not measure full-song availability.

| Paused vocal track | Panel already open | Starting with the display off | Additional check |
| --- | --- | --- | --- |
| 1 · Yorushika · 藍二乗 | 5 lines, 233 bytes in 914 ms | 5 lines in 3,038 ms with Apple Music in front | Returning from the second song gave 5 lines in 950 ms |
| 2 · Yorushika · 八月、某、月明かり | 7 lines, 286 bytes in 650 ms | 7 lines in 3,031 ms from Home | With the panel closed, Home in front and the display off, Companion opened the panel and read 7 lines in 3,587 ms |

All three requests from sleep **woke the DX340**. The first track exposed individual words. The second exposed whole lines and translations. Both showed an album thumbnail in the panel and the same session artwork key for that album. Closing the panel on the second track revealed the full cover. These UI observations are separate from the two decoded JPEG checks above. No lyric text, screenshots or download files were saved. The returned excerpts are temporary. A matching local file or a saved phone copy is the way to read with the DX340 display off.

A separate attempt to open Downloaded Songs from the launcher returned `UI_SETUP_REQUIRED` after 5,727 ms. Direct inspection found the expanded player above the library. After collapsing it, the downloaded song menu offered sharing and no separate full lyrics action. No sharing action was used. That attempt is excluded from the eight completed preview pages and the paused queue results.

### Apple Music library previews

**Verified on the player.** The first two pages per section were read offline with previews enabled and no phone cache hints. The capture diagnostic reported stable labels and layout, and completed on all eight pages. A row counts each appearance, including overlap between pages. This sample does not measure coverage across the entire library.

| Downloaded section | Page 1 with image | Page 2 with image | Total |
| --- | ---: | ---: | ---: |
| Albums | 2/4 | 4/4 | 6/8 |
| Songs | 5/8 | 7/10 | 12/18 |
| Playlists | 5/8 | 5/8 | 10/16 |
| Artists | 7/11 | 7/10 | 14/21 |
| **All** | **19/31** | **23/32** | **42/63** |

The DX340 produced all 42 planned references. There were 41 distinct verified JPEGs and one repeated artist picture. The [redacted measurements](2026-12-24-physical-offline-media.json) record each page separately. The other 21 appearances were outside the verified capture plan. No new image is available from those rows alone. For example, two album pictures appeared only in part above the mini-player. Opening their details offline did not yield a usable header cover. The capture rules continue to exclude text, controls and obscured areas. Earlier checks of Albums, Songs and Playlists yielded the same 28/42 on both builds.

### Initial failures and recovery

* The first instrumented pass sampled Mango before its browser had connected. That sample is incomplete. The runner now waits for readiness and records whether the browser connected.
* On the first installed checkpoint, the version search hit `SOURCE_TIMEOUT` at 4,546 ms. The updated picker checks its eight-second budget between directories. It keeps verified choices with `limited=true` if time runs out. An eleven-second hard timeout still cancels a stuck provider. Ordinary file reads retain their 4.5-second timeout. The two final searches completed in 4,870 and 4,796 ms. Reading the chosen file took 421 and 411 ms.
* Two delayed album continuation requests returned `STALE_LIBRARY` after intervening inspection. Clean consecutive reads passed. A failed or stale result was never counted as a cover.
* Android instrumentation interrupted the service. An assisted album read then returned `UI_PERMISSION_REQUIRED`. Both optional accessibility services were enabled but unbound. Rechecked the signer and reapplied the **same** updated Companion APK in place. The services rebound, the controller reconnected and assisted reads worked again. No permission or approval was toggled. Use [the instrumentation procedure](../installation.md#paused-offline-media-probe) only during a separate diagnostic session.

**After the initial display-off tests.** Both media sessions, positions (Apple Music 12,891 ms, Mango 118,287 ms), headset level 35, app grants, four approvals, browsing preferences, shared Music grant and mounted storage matched the starting checks. Apple Music's own download selector showed **SD Card**. This does not verify every download. Wi-Fi was restored to on and a default network returned. Bluetooth stayed on. No private Apple storage was read. No listening, playback, acoustic quality or street Bluetooth result is claimed.

**After the vocal checks at 09:27 HKT.** Apple Music returned to the original paused track, artist, album and cover. Its 101-item queue had the same revision and identical first 50 entries. The player’s seek bar restored 13,000 ms, 109 ms later than the starting position. Mango stayed paused at 118,287 ms. The two browsing services were bound and the GATT link was active. Headset level 35, controller approvals, grants, storage and source settings matched the initial check. Wi-Fi and the default route returned. Only the 15 new diagnostic receipts for this follow-up were removed after verifying their names, timestamps, operations and track identities.

### Return from Lyrics to Downloaded Songs

**Reproduced and fixed on the DX340.** Apple Music 7.1.0 sometimes leaves the lyrics button selected while showing the cover of an instrumental. The expanded player then covers the Songs list. Three cards can also sit above the category list when the Library heading has scrolled off the top. The adapter now recognizes both layouts after two matching samples. It verifies the current track, window, controls and underlying screen before each Back. It never acts on a covered row or taps one of the cards.

| Companion | Offline request | Result on DX340 |
| --- | --- | --- |
| `cef8c82f…` | Songs under the empty lyrics panel | `UI_SETUP_REQUIRED` after 6,261 ms. A Windows replay rejected the captured 101 nodes. Changing only the selected flag identified the normal player. |
| `44caba89…` | Same 101 nodes after the first fix | Two Back steps, then `UI_SETUP_REQUIRED` at 6,892 ms. The Library behind the player showed three cards. |
| `f51e9e23…` | Same 86 nodes at that second stop | Returned to Songs in 5,540 ms. The short reply allowance skipped previews after 4,200 ms. An ordinary repeat took 4,591 ms and provided five pictures. |
| `8d90079d…` | Empty panel over Songs, starting at Home | All three Back steps, eight song rows and five verified previews in 8,489 ms. Starting at Home with the display off also passed in 9,397 ms. Only the selection flags of the title and artist differed from the original screen. |
| `8d90079d…` | Visible lyrics of 八月、某、月明かり | Eight song rows and the same five pictures in 6,608 ms. Both sessions stayed paused with the same positions. |

The latest source checks used the existing `appleGridReturn` option through the debug receiver, with zero known covers. Android and iPhone controllers can negotiate a 20-second reply on the first page of a downloaded section. After a return through the player or a scrolled Library, the updated Companion can use that allowance for previews up to 12,200 ms into navigation. The normal 12-second request retains its 4,200 ms cutoff. Both preserve 7.8 seconds for wake, image checks and delivery. No request, wake or capture timeout was extended. These times measure the installed adapter. No Bluetooth phone response time is implied.

**Display-off starts on the latest build.** Each of the four distinct sections woke the DX340, reopened from Home and supplied every eligible preview on its first page. All sampled pictures decoded and matched their keys. Rows under the mini-player or outside the measured image region can still lack pictures.

| Downloaded section | Adapter time | Verified references / rows |
| --- | ---: | ---: |
| Songs under the empty lyrics panel | 9,397 ms | 5/8 |
| Albums | 5,635 ms | 2/4 |
| Artists | 5,349 ms | 7/11 |
| Playlists | 5,259 ms | 5/8 |
| **First pages combined** | | **19/31** |

The artist page reused one image, giving 18 distinct JPEGs. These samples overlap the earlier eight-page check. Do not add them to the 42/63 figure.

**Reruns on `8d90079d…`.** The isolated display-off test decoded both current covers with the same sizes and sample counts. Mango again required an explicit version. The 15-result partial list took 4,606 ms and the first choice returned all 75 timed lines in 436 ms. The display wake markers and both playback positions stayed unchanged. The initial Apple track was still an instrumental with no local match. Instrumentation again interrupted both assisted services. After verifying the signer and reapplying the identical APK in place, Android showed both services bound, the controller reconnected and Songs returned five covers in 5,839 ms from sleep. The two paused vocal tracks then returned the same five-line and seven-line excerpts in 1,111 and 3,040 ms. The latter woke the display.

**Restored at 10:01 HKT.** Rechecked the installed digest, approval preferences, grants, services, Bluetooth link, mounted volumes, restored Wi-Fi and default network. The original Apple track was paused at 13,000 ms, with the same 101-item revision and the same first 50 entries before and after the final vocal trial. Mango remained paused at 118,287 ms and headset volume at 35. Validated and removed only the 40 device receipts from this follow-up. Earlier diagnostics were preserved. No phone, audio quality or physical street claim follows.

### Twenty offline pages and Save covers

**Physical DX340, 10:10–10:18 HKT, Companion `8d90079d…`.** Each section opened once and supplied four more consecutive pages. All 20 reads completed with the display on, Bluetooth on, Wi-Fi and mobile data off and no default network. The installed adapter received no cache hints. Every JPEG decoded and matched its SHA-256. Three rows appeared twice. An image counts only if it belongs to the same section, position and source row key.

| Section | Row appearances | Distinct rows | Rows with a picture | Distinct JPEGs |
| --- | ---: | ---: | ---: | ---: |
| Songs | 47 | 47 | 30 | 29 |
| Albums | 24 | 24 | 14 | 14 |
| Artists | 51 | 49 | 34 | 32 |
| Playlists | 40 | 39 | 24 | 24 |
| **Total** | **162** | **159** | **102** | **99** |

**Limit.** Three overlapping rows still had no picture on the next page. For example, the last three songs on the first page had no visible preview and the following page began after them. The 57 blank rows in this sample do not establish how many covers exist in Apple Music. The earlier four and eight pages overlap this sample.

**Album detail check.** Opened the third and fourth albums whose pictures were partly hidden and the first album whose grid preview worked. On two consecutive checks of each detail layout, the expected album title was present but Apple Music exposed no named image. The settled interior regions yielded 9, 1 and 1 distinct colors on a 32 × 32 sample respectively. No header picture passed verification. No screen or image bytes were kept in this report. Opening an album offline cannot guarantee a missing picture.

**Software replay on Windows.** Passed those 20 pages to the Flutter Remote using a test bridge. Each of the four `Save covers` actions issued exactly four requests with the expected page and parent. All 102 available previews matched their source digests. The phone code stored 99 distinct images. Fresh Remote instances read the same 102 previews with no new image bytes, and again with neither bytes nor thumbnail keys. All other 57 rows stayed blank. The adapter and Flutter measurements are separate. The physical Pixel library preview check remains open.

**Restored at 10:20 HKT.** Confirmed both paused tracks and positions, level 35, controller and browsing preferences, grants, mounted volumes, launcher, Bluetooth connection and both bound browsing services. Wi-Fi and a default network returned. Removed only the 43 new debug receipts after checking the test inventory, device, source, operation, time, paused state, title digest and file hashes.

### Offline Bluetooth on the Pixel 9a

**Updated and verified in place.** Windows registered a new Pixel connection at 15:31:47 HKT. The unlocked Pixel 9a ran Android 17 and Remote 0.2.0 (2). Its package name, version and signing certificate matched the candidate. The APK bytes differed. Ran `adb install -r` on the phone and verified the installed SHA-256 at 15:32:54. The app UID and granted permissions matched. Remote reconnected using the existing approval. The DX340 still ran `8d90079d…`.

**Offline conditions.** Both endpoints reported Wi-Fi off, Bluetooth on and no default network. The DX340 reported mobile data off. The Pixel had no active data subscription or cellular network. Its global mobile data flag remained 1 after a disable request. Restored Wi-Fi after that initial preflight, then verified the absence of a default network throughout the test samples. This is a no-internet Bluetooth result. Strict cellular-off T01 remains open.

| Physical check | Result |
| --- | --- |
| Apple Music current cover | The Pixel showed the matching title and artist. After a Remote process restart the existing controller reconnected by about 2.4 seconds. The sampled 230 × 230 cover interior reduced to a 32 × 32 grid matched before and after, with 940 distinct colors. The DX340 stayed asleep. |
| Mango current cover | Switching to Mango changed the album picture. The matching sample had 598 distinct colors. The same sample returned after a second Remote restart and a reconnect by about 2.6 seconds. Both reconnect times include observation delay. |
| Mango lyric choice | The automatic check declined an album mismatch. **Lyrics → Find in Music** put the 2026 concert first and indicated partial results. Chose `04. The Beginning.flac` after checking the artist and album. Its FLAC header duration and Mango session both gave 382,000 ms. Nine visible lines matched the 75-cue file and the selected line agreed with the paused time of 118,287 ms. |
| Saved Mango lyrics | **Save offline** created a new copy on the Pixel. After restarting Remote and opening Lyrics, the same nine lines, selected cue and saved indicator returned. The new process logged only `HELLO` and `AUTHORIZE` up to this point. No new lyric or artwork request was observed. The DX340 sleep and wake timestamps stayed unchanged from the initial screen-off check. |
| Apple Music empty case | Switched back to the original instrumental at 13 seconds. Two lyric requests checked the local file and Apple Music. The phone reported no lyrics and offered a recording choice or import. No stale Mango lines appeared. Reading the panel woke the DX340. |

**Interrupted before the Apple Music vocal and library tests.** The DX340 was removed from USB at 15:42:44 HKT. Testing stopped at the owner's request. No phone trial claimed the five or seven vocal lines from the earlier player checks. The Pixel's Wi-Fi and default route returned by 15:44:35. DX340 Wi-Fi was last observed off, originally on. Its restoration could not be confirmed after disconnection. One local queue baseline receipt (`px24startQueue`) remained on the unplugged player. At the next authorized diagnostic session, check its exact source, timestamp and operation before cleaning it up. The last phone view showed the original paused song and level 35. Both sources stayed paused at the paired checks. No volume, playback, storage or controller approval change was requested. No listening test was performed.

## Software checks, separate from physical results

* **Windows replay.** The Flutter reader decoded and cached all 42 picture references from the real eight-page sample. Fresh instances restored them first without image bytes and then without bytes or thumbnail keys, using the same player and verified row identities. The other 21 remained blank. An earlier six-page replay restored 28/28 available images. A separate replay of the latest first pages restored all 19 available references after restarting without receiving image bytes or keys. The other 12 stayed blank. Temporary caches were discarded. After verifying the summaries, removed the 48 private debug receipts generated on the DX340 during this run. Filename, operation, timestamp, source and track digest matched the test inventory. Older diagnostic files were preserved.
* **Lyric replay.** The chosen Mango document reopened with 75 cues without a second request. Switching to the unmatched Apple song showed no Mango text. For another test, a real Apple Songs row for MY FIRST STORY’s “ACCIDENT” was combined with a simulated session, missing album and synthetic duration. The local matcher offered three recordings. One explicitly chosen file parsed into 61 cues, reopened offline and did not appear for a different album. This does not identify the correct concert for that Apple row or prove a physical Apple lyric success. An initial Windows harness comparison retained a carriage return. Trimming its control fields fixed the replay.
* **Android 15 emulators.** Two headless instances used simulated Bluetooth, the exact release Remote and a separate test-only source package. Wi-Fi was off and there was no default network. Telephony reported user data disabled, while the global mobile data setting remained 1. This is outside strict cellular-off T01. The first host boot failed to open its temporary image. A separate launch succeeded. Without playback access the fixture hid local reading. Enabling it on the emulator exposed the picker. Each simulated source used 73 synthetic recording folders. The matching 2025 concert appeared first. A partial list could be reloaded, previewed and explicitly saved. After restarting Remote, both saved copies reopened with no `GET_LYRICS` in the new process. Playlist and album content matched pixel for pixel across rows 671–1934 on the 1,080-pixel-wide display. The simulated host stayed asleep at the checks. No app crash appeared in either crash buffer. Both emulators were shut down.
* **Local builds.** Android Gradle tests and debug builds including the test APK succeeded. The lyric picker build passed 726 tests. The final Android run passed 734 tests with zero failures, errors or skips. The three new empty-lyrics tests and two card-layout tests each failed before the corresponding fix. Lint reported 42 warnings and zero errors. Flutter analysis was clean, 135 targeted tests passed and all 1,528 tests passed in the full run. The Android release build succeeded. GitHub results for the earlier commit do not verify these local changes.

## Build identity and follow-up

| Build | SHA-256 | Status |
| --- | --- | --- |
| Earlier Companion | `cb50d619aa66a314f655aa68fd241513c004f071a2ba36180e6afa84a76b7ad3` | Installed at start |
| Checkpoint Companion | `62aff0d6a608effc41c25615da1f4c4eed3f9badcd8932edb394b25653fd7879` | Reproduced the timeout, superseded |
| Lyric search fix | `cef8c82fafadcc31e11b8874c56c3cb6bb341f9910f9e2dda34c2d58573dfe60` | Verified, superseded |
| Empty lyrics recognition | `44caba891db2189824660c2be6f38e1080be31ba1d3baa28a254736ba2a7fd3f` | Verified, stopped at Library cards |
| Library card recognition | `f51e9e2311d98c4340e5eb0e8042bc0031b37ae45796287f29938ad9932f8dca` | Verified, skipped previews on slow return |
| Companion 0.1.0 (1) | `8d90079d2cfb8ea224c7488cd6edcda4c954bdc5c530176f0df70bf408bbc3b4` | Latest installed on DX340, read back and matched |
| Earlier Pixel Remote | `1fca8ba0f3820ed38b5318a3253050859ae8e38b8359de8810018b837b18c32a` | Installed before the phone update |
| Remote 0.2.0 (2) | `c037201ddd576c3f78c10d86c201789a755fc0e687aff03b55c9d261c3c32f73` | Installed on Pixel 9a with matching signer and verified readback. Also checked on an emulator. |
| Instrumentation only | `b92bd3ff3fd1b36a835010b3b651e10b6c2fbfbac4f82ee4d627c9f0f610c8a1` | Separate test package on DX340 |

The local install folder is `artifacts/dec24-physical/Android/`. Use only production app packages for the two devices. The test fixture is emulator-only. The APK version labels have not changed. Check file hashes, package names and the installed signer before any update.

1. At the next authorized test, recheck current settings and the installed digests. Check the DX340 Wi-Fi preference with the owner if it has changed since unplugging. Keep approvals, level and SD Card downloads. No reinstall is needed for matching builds.
2. With both devices offline, compare the two vocal tracks on the Pixel against Apple Music’s visible panel. Verify that temporary lines clear when closed. Try a downloaded track with an exact local match. Distinguish the saved file path from the panel that wakes the display.
3. Check real Pixel library thumbnails, **Save covers** and restart on the same rows. Keep the player-only preview counts and the Flutter replay separate. The street accessory, strict cellular-off T01, unplugged sleep, iPhone and Watch checks remain separate.
