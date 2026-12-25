# Apple Music offline on the Pixel 9a

25 December 2026, 00:21–01:00 HKT. [Measurements](2026-12-25-pixel-offline-apple.json) · [Phone instructions](../connection-guide.md#browse-once-reuse-covers-offline) · [Previous Android trial](2026-12-24-physical-offline-media.md) · [Shared Companion installation](2026-12-24-watch-pairing.md#third-shared-companion-installation)

**Verified on the physical phone over Bluetooth.** The Pixel showed the same visible lyrics as Apple Music on three paused songs. Reading those lines woke the DX340 every time. The Pixel showed matching pictures on 22 of 24 fully visible library tiles. All 22 returned after restarting Remote. The two remaining song pictures appeared in **Search downloads** and stayed blank in **All songs**.

## Test conditions

| Device | Installed software |
| --- | --- |
| iBasso DX340, Android 13, `eng.iBasso.20260812.181952` | Companion 0.1.0 (1) `bba400f2…`, Apple Music 7.1.0 (1635), Mango Player 4.1.37 (240) |
| Pixel 9a, Android 17, `CP4A.261205.008.B2` | Remote 0.2.0 (2) `c037201d…` |

Windows checkout `4e9363022a678d43fba231b60f503fd5764e41e0`. The installed APK hashes matched the prior installations and remained unchanged. No install, data clear or new approval. Both devices were connected over USB for observation. The phone issued its own commands over Bluetooth. No ADB reverse mappings were present at the final offline check.

Before the trial the Pixel disappeared from USB and restarted. Its boot reason was `reboot,ota`. A reply timeout and a bootstrap timeout around that interruption preceded the successful authorization. The offline observations below start after the phone returned.

**Offline verified at the sampled checks.** Both started with Wi-Fi on. During testing both had Bluetooth on, Wi-Fi off and no active default network. The DX340 reported mobile data off. The Pixel's data switch stayed on, with no active data subscription or cellular connection. No online lyrics lookup was used. This leaves strict cellular-off T01 open. USB power, physical movement, calls and Bluetooth audio accessories require separate trials.

## Visible lyrics

On each song, capture the visible panel in Apple Music before the remote request, turn the player display off and tap **Player → Lyrics** on the Pixel. Compare the title, artist and ordered lines on the phone twice against the player. Apple Music remained paused. These three samples were all by the same artist.

| Track | Paused position | Panel before display off | Matching lines on both reads | DX340 woke |
| --- | ---: | --- | ---: | --- |
| Sample 1 | 0:00 | Open | 4 | Yes |
| Sample 2 | 0:00 | Closed | 5 | Yes |
| Sample 3 | 2:56 | Closed | 5 | Yes |

The phone issued two `GET_LYRICS` requests per trial and showed **Visible lines on the player** with **Refresh player lyrics**. There was no save action for the panel text. Closing Lyrics cleared the lines in all three trials. A separate background and return check cleared the excerpt and offered **Open lyrics again**. This is temporary access to 14 visible lines across three tracks. Full-song lyrics, synchronization during playback and hearing were outside these checks.

**Interrupted first comparison.** During a concurrent DX340 UI Automator dump the first excerpt disappeared and the phone offered to reopen it. A separate concurrent dump during browsing coincided with **Library access paused**. Reloading Songs recovered. UI Automator can interrupt the accessibility service used by the adapter. The exact cause was not isolated. The successful comparisons read the player first, then observed the Pixel without a simultaneous player dump. Keep that order when repeating this trial.

**Still open.** The 43 queue titles yielded no exact title match in the inventory of 1,481 lyric filenames in shared Music. A filename comparison alone cannot identify the same recording. Test a known matching local file with the correct artist, album and version separately. The previous [saved Mango lyrics](2026-12-24-physical-offline-media.md#offline-bluetooth-on-the-pixel-9a) and the earlier Apple instrumental remain separate results.

## Library covers and saved previews

With the player display off, opening the Apple Music library brought the player screen on. The sample below counts fully visible Pixel tiles on the first view of each section. The phone already had 342 distinct previews saved. The results describe normal reuse with existing data. They do not estimate coverage of the entire library or an empty cache.

| Section | Matching pictures | Same pictures after restart | Blank | Save covers requests | Completion message observed by |
| --- | ---: | ---: | ---: | ---: | ---: |
| Playlists | 6/6 | 6 | 0 | 4 | 15.19 s |
| Albums | 4/4 | 4 | 0 | 4 | 18.28 s |
| Artists | 7/7 | 7 | 0 | 4 | 26.47 s |
| Songs | 5/7 | 5 | 2 | 4 | 19.77 s |

Each **Save covers** run completed four `BROWSE` requests. The phone-wide total was 342 after each of the first three runs, 347 after Songs and the first restart, then 350 after the search trial and both subsequent restarts. The count tracks distinct saved previews. A request can return images already on the phone. Timing includes observation delays.

**How the pictures were checked.** The phone's row labels and 32 × 32 interior RGB samples matched before and after restarting, including the two repeated placeholders. Separately, 14 preview images from the player adapter matched the phone in Playlists, Albums and Artists. For the last playlist and two lower album tiles, scrolling the player exposed the corresponding source pictures. One album required crop alignment. Its centered comparison was weak (0.527), but the aligned match scored 0.936 against that album and below 0.25 for the three other phone tiles. Five Songs pictures matched the source screen directly. These separate source inspections checked identity after the phone captured its own results. No extra adapter read counts as a phone request.

**Reproducible gap in All songs.** Rows 6 and 7 had identical placeholder samples. On the player their row bounds were 1666–1834 and 1834–2002 px. The mini-player began at 1724 px. The [source crop rules](../../android/source-adapters/src/main/kotlin/org/dx340/remote/sources/ApplePlaylistLayout.kt) exclude artwork behind other UI. Other placeholders were seen farther down the list, outside the table sample.

1. In **Library → Apple Music → Songs**, enter the shared title fragment for the two missing rows and tap **Search downloads**. This searches the player's downloads beyond the phone's local filter.
2. Five results showed matching pictures. The two missing entries appeared at positions 2 and 3. Their labels matched the original rows, and each picture matched Apple Music. The player reported five image references with four thumbnail payloads.
3. Return to **All songs**. Both placeholders remained. Restart Remote and check again. The placeholders remained in the list, while repeating **Search downloads** restored all five matching images with five references and zero new thumbnail payloads for that response.

The [phone cache](../../phone/lib/cover_store.dart) uses player identity, section, row key and position when no live image key is available. The observation is consistent with different positions in search and the main list. A fix should preserve protection against duplicate titles and changed editions. Recheck both views after a restart with the same recording and with a different recording of the same name.

## Reconnection and cleanup

Three Remote process restarts restored the saved connection and the matching paused track by 4.12, 3.98 and 4.09 seconds after launch. These are observation times. The new process logs showed only `HELLO` and `AUTHORIZE` through each check. The DX340 screen stayed off and its sleep and wake timestamps remained unchanged until the next action. This differs from opening the Apple Music panel or library.

Apple Music's own Next and Previous controls moved between paused songs. Its queue renumbered on advance. After returning, all 43 titles matched the original order, the queue revision matched and the same original song appeared on both devices. The seek control returned to 176,000 ms from an initial 176,341 ms. The reported duration also rounded from 305,674 to 305,000 ms. Mango's paused session remained unchanged at 118,287 ms. Headset level stayed at 35. No Play or volume command was sent.

Apple Music **Settings → Download Options → Downloads** displayed **SD Card**. The card remained mounted. This verifies the destination only. The approval settings, app grants, Music folder access, accessibility and notification settings matched the baseline. Only validated test receipts were removed, including the prior `px24startQueue` receipt. No lyrics, artwork, screenshots, raw logs or device identifiers are included here.

At the final check both devices were back on Wi-Fi with active default networks, Bluetooth on and their original mobile data settings. Remote was on Player and the DX340 was in Apple Music Library. The controller remained authorized. No emulator, CI or listening result is included in these measurements.
