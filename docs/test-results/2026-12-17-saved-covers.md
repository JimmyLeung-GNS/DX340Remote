# Saved covers and player recovery · 17 December 2026

[Measurements and APK digests](2026-12-17-saved-covers.json) · [Instructions](../connection-guide.md#browse-once-reuse-covers-offline) · [Original report and source research](2026-12-17-street-library.md) · [Four Mango audio changes](2026-12-17-bluetooth-output.md)

The DX340 ran Android 13, Companion 0.1.0, Apple Music 7.1.0 (1635) and Mango Player 4.1.37 (240). The Pixel 9a ran Android 17 and the shared Remote 0.2.0. The numbers below identify exact APKs. Both Android apps lack the internet permission. Apple Music manages its own network, storage and playback.

## What the phone can keep

**Verified on host 57 and phone 23.** Apple Music showed the third album on the first screen only partly above the mini-player. The first two cells were visible enough to capture. The third tile stayed blank even after opening AAA 10th Anniversary Best on host 54. That layout put the art inside a wide header. A separate AAA 15th Anniversary layout already worked. Host 57 recognized the confirmed interior of the wide header and returned a 112 × 112 JPEG of 1,922 bytes. The other layout returned 2,276 bytes. Only these verified app versions, dimensions, labels and unobscured areas are accepted.

1. Online, the Pixel opened the third album and returned to Albums. That tile filled. The other three interior regions matched the earlier screen exactly.
2. We stopped Remote, disabled only the DX340’s Wi-Fi, checked for no default network, turned off its display and reopened Remote. The new Pixel process connected at 1,802 ms without waking the player. Apple Music browsing then woke it under the existing opt-in.
3. All four 448 × 448 interior regions matched the online grid byte for byte in RGB. A central 350 × 350 crop of the opened album image matched too. The last diagnostic frame had 22 known prefixes, three references and zero new thumbnails. Those numbers describe one frame. The phone was still online.
4. The phone selected Getchuuu! from the sleeping player. The track was absent from all 101 previous public queue entries. Apple Music showed the selected track and an active session. Its playing position read zero twice. Pause confirmed a later position of 11,061 ms. Mango remained paused at 5,993 ms. The report had 12 successful requests including seven browse requests, selection at 4,412 ms and Pause at 421 ms. The wired number stayed 36 and Wi-Fi was restored.

**Failed approach.** The Albums grid offered forward scrolling but no supported scroll-to-position action on this screen. Moving forward skipped the partial row. The experiment on hosts 55 and 56 was reverted. Companion does not scroll or open every album in the background. Opening details can supply an unobscured cover. Some tiles can remain blank.

## Selected app after a service restart

**Verified on host 58 and phone 23.** A successful controller selection records only the supported package name. Companion tries that app first on restart and checks availability. A failed selection, local diagnostic or volume check cannot replace the saved choice. Connection recovery still requires controller authorization. A fresh process never replays the previous song request.

| Trigger while paused | Recovered target | Service recovery seen | Approved link seen |
| --- | --- | --- | --- |
| Debug process loss | Apple Music | 2,016 ms | 2,719 ms |
| Debug process loss | Mango | 5,157 ms | 6,188 ms |
| Same APK installed in place | Apple Music | Package replacement, 500 ms install | 2,047 ms from install start |

The player service process and epoch changed each time. The Pixel process, DX340 sleep timestamps, both paused positions, controller file and accessibility configuration stayed the same. We observed only HELLO and AUTHORIZE writes during each recovery window. The Mango run included two retry phases. These measurements include observer delays and exclude an explicit user stop, a reboot and the firmware’s Recents swipe behavior.

## Apple Music with a second Bluetooth device

**Verified on host 58 and phone 23.** We used the already paired Windows Bluetooth receiver. The DX340 display stayed off with one BLE control connection. Windows opened and released its receiver. No volume request was sent.

| Pixel action or event | Apple Music, Getchuuu! | Mango, MAGIC | Output |
| --- | --- | --- | --- |
| Before connection | Paused 11,061 ms | Paused 5,993 ms | Wired 36 |
| Connected, Play once | Playing 11,714 ms | Paused 5,993 ms | A2DP 50 |
| Receiver disconnected while playing | Paused 21,721 ms | Stopped 0 | Wired 36 |
| Play once, then Pause | Playing 22,420 ms, paused 29,463 ms | Stopped 0 | Wired 36 |
| Choose Mango, Restart once, then Pause | Paused 29,463 ms | Playing from zero, paused 6,895 ms | Wired 36 |

**Failed expectation retained.** The test initially required the inactive Mango session to remain paused. It stopped and reset to zero when the receiver disconnected. The guard halted before another command. A second observation confirmed the change. The first new Apple Music Play then resumed successfully in 504 ms. The first Mango Restart took 3,241 ms. No Refresh or local tap was used. The receiver meter had 47 of 47 samples above 0.001, with a peak of 0.4425. Other Windows sounds can contribute to the meter. The receiver’s audio, wired headphone audibility, quality and the owner’s original street accessory remain separate questions.

## Sleep and return

**Failed observer on host 58 and phone 23.** A powered attempt collected six samples over 165.76 seconds before the Pixel USB observer went offline. That attempt ended after 199.003 seconds. It cannot establish a 30-minute hold or a Bluetooth loss. Only the USB observer was reconnected. The next measurement used a new window without adding time from this attempt.

**Verified powered repeat on host 58 and phone 23.** Both devices were USB-powered on a desk. With the DX340 display off, Companion window closed and Pixel on Home behind its sleeping lock screen, 62 observations spanned 1,829.938 seconds from 05:54:26 to 06:24:56 local. Both screens read OFF throughout. Both pairs of power timestamps, foreground services, processes, service epoch, one GATT connection, paused positions and output number were stable. No read retries were needed. No phone command or host reconnection appeared during the hold.

We woke only the Pixel and returned to Remote. The same report grew from 29 to 32 entries with no eviction, errors or new connection event. GET_STATE took 404 ms, one Play 555 ms and one Pause 421 ms. MAGIC advanced from 6,895 ms to an active sample at 7,598 ms and then paused at 13,040 ms. Apple Music stayed paused at 29,463 ms. The DX340 power markers still matched and wired output stayed 36. This demonstrates return from sleep on this pair under USB power. The unplugged, walking and physical iPhone cases are open.

## Covers across updates and an offline player

**Verified on host 58 and phone 24.** After the in-place phone update, Setup reported 22 saved previews with Clear available. Clear was left untouched. The controller approvals, optional access and both paused sessions were unchanged. The count measures distinct saved JPEGs. It can include different sizes for one album. Cached previews can be removed by the OS. On this build we found the count under Connection help.

* With the Pixel online and the DX340 off Wi-Fi with no default network, a fresh Remote process connected at 1,321 ms while the player display remained off. The four album regions matched the earlier online grid exactly, as did the central 350 × 350 region for AAA 2nd Anniversary Live. The last album frame referred to three covers and sent no new thumbnail bytes.
* From display off the phone selected Virgin F, absent from all 24 entries in the previous queue. The two playing samples showed the requested Apple track with position zero, followed by Pause at 11,225 ms. Mango stayed paused at 13,040 ms. Another request from sleep for Lyrics returned 78 lines and 2,412 bytes on the Pixel with the correct title and a Close action. The paused position did not advance. No lyric text is included here.
* The report had 14 successful requests. The selection took 5,315 ms, the state read 582 ms, Pause 522 ms and the lyrics request 4,120 ms. The DX340 rejoined Wi-Fi. At 06:31 Apple Music’s own Downloads screen still showed **SD Card** selected. Its Update Images setting was left alone. No transfer, deletion or full download audit.

## With both devices off Wi-Fi

Each trial below started a fresh Remote process while the DX340 display was off. Before and after each trial both devices had Wi-Fi and a default network. During connection and at the recorded intermediate checks both reported Wi-Fi off, Bluetooth on and **no default network**. The Pixel reported no ready SIM and its stored mobile data preference was 1. We did not change that preference. These checks leave the separate strict cellular-off part of T01 open. All trials used the wired output at 36. The observed connection times are elapsed times from the phone report, not radio-only latency.

| Pair and case | Connected | Requests | Result |
| --- | ---: | ---: | --- |
| 58 / 24, playlist covers | 1,119 ms | 7 | Reused images. Albums was disabled during a read. |
| 58 / 25, first observation | 1,179 ms | 7 | Incomplete. The observer captured the loading screen before the tracks arrived. |
| 58 / 25, switch while loading | 1,339 ms | 12 | One tap reached Albums. No playback attempt. |
| 58 / 25, album selection | 1,160 ms | 12 | Played the requested offline Apple track outside the prior queue. |
| 58 / 25, two local folders | 1,133 ms | 15 | First row stayed in place and Mango showed both requested files. |

Each report shows one connected event, no disconnect, no failed request and no eviction. A successful delivery alone cannot prove playback or audibility.

### Apple Music navigation and pictures

* **Verified images and failed interaction on phone 24.** Six playlist crops and two track thumbnails matched the online reference exactly. The larger playlist header differed slightly from the online reference and matched the previous offline view exactly. The last frames for Playlists and the opened playlist referenced five and nine covers respectively, with zero new thumbnails. The Albums control looked the same during and after the next read but was disabled in the first capture. We stopped before tapping it.
* **Verified interaction on phone 25.** Section navigation can wait for the current automatic page read. Leaving Library, losing authorization or changing the player or library cancels the request. The phone showed **Opening Albums…** after one tap. The tap fell between 2,788 and 2,878 ms after the previous write. That browse finished at 4,444 ms from request registration. The Albums request began 25 ms later and finished in 4,560 ms. No selection was sent. Blood on Fire was already in the 19-entry queue, so it could not demonstrate selection outside that queue.
* **Verified offline playback on phone 25.** Six playlist crops, all four album interiors and the AAA 10th Anniversary Best header matched the previous online view. The last Albums frame used 22 known prefixes and referenced three images with no new ones in that response. From the sleeping DX340 the Pixel requested track 5, Kuchibirukararomanchika, absent from all 19 immediately preceding queue entries. The Apple Music screen showed the correct highlighted row, mini-player and Pause action. Two active session samples reported zero. Remote Pause left 10,874 ms. Mango stayed paused at 13,040 ms. The selection took 4,717 ms and Pause took 572 ms. Setup still counted 22 saved previews after the update.
* **Incomplete coverage.** On the AAA playlist the mini-player obscured the third and following pictures. Scrolling forward exposed a later block of songs. Some pictures never appeared unobscured in either frame. The phone leaves the note icon when it has no verified picture. It does not borrow a nearby cover, look up a song by title or download a library in the background.

### Switching local albums during playback

**Verified on host 58 and phone 25.** After an Apple Music read, we let the DX340 sleep and chose Music on the Pixel. The screen stayed off while the phone listed Internal storage / Music → AAA → Gold Symphony. Selecting the first FLAC woke Mango. The DX340 highlighted Intro -GOLD SYMPHONY- and its matching mini-player offered Pause. While it was playing, the Pixel backed out to AAA, opened WAY OF GLORY and selected OPENING VTR on its first row. Mango highlighted that file, showed its title and again offered Pause. In all four pre-selection and active snapshots the first row was at the same bounds, x 53–1028 and y 580–719. There is no continuous touch trace between those snapshots.

The two selection requests took 8,329 and 4,081 ms. Mango reported active sessions at position zero until the switch or pause. The first track changed without a separate paused cursor measurement. The second paused at 9,995 ms after a 645 ms Pause request. Apple Music stayed paused at 10,874 ms. No phone volume command or listening confirmation.

### Return from a second powered hold

**Verified on host 58 and phone 25.** Following that two-album session, we put the Pixel behind Home and turned off both displays. The devices remained on USB power. From 06:56:04 to 07:26:34 local time, 62 observations covered 1,830.062 seconds without a read retry. Both panels, power timestamps, service epoch, processes, two foreground services, the single GATT link, paused cursors and wired output 36 remained unchanged. Available event logs showed no phone writes, disconnect or reconnection in the interval.

Opening the phone again added a 399 ms state read to the same report. Play took 617 ms and Pause took 483 ms. Mango went from paused at 9,995 ms to playing at 10,358 ms and paused at 15,800 ms. Apple Music stayed at 10,874 ms. The DX340 stayed asleep throughout. The report grew from 15 to 18 successful requests with one connected event. Both successful holds were stationary and powered. They leave unplugged, walking and deeper idle conditions untested on these builds.

## Saving new pictures on the Pixel

**Verified on host 58 and phone 26.** An in-place phone upgrade preserved both paused sessions, the player service, its sleep markers, the chosen music app and the controller file. The first automated view check ran during the install transition, before the app held focus. The next read found Remote in front. No reinstall was needed. Opening Library returned to the last Mango folder. The observer first expected the Music root, then used the visible Apple Music choice.

1. Setup showed **22 previews saved on this phone** under **Apple Music covers** without opening Connection help. Cover options exposed the Clear action. We did not clear the phone. The new check verifies the length and hash of saved files on a visit to Setup. A matching reference can save an in-memory image again after a temporary storage failure.
2. With a default network on both devices, the first Playlists frame referenced five covers and sent none. After a swipe, the next measured frame sent five new thumbnails. Setup showed **27**. The two differently capitalized playlist names had different covers. The report showed one connection at 1,090 ms and six successful requests.
3. We turned both Wi-Fi radios off, checked the absence of default networks, let the DX340 sleep and restarted the phone app. Connection at 1,135 ms left the DX340 asleep. After browsing, the first six playlist picture regions and five new 132 × 132 interiors matched their online versions exactly. Each new interior was distinct. The two measured frames each used 27 known prefixes, five references and zero new thumbnails. Setup still showed 27. Four album tile interiors and the AAA 2nd Anniversary Live header matched earlier online captures.
4. With both still offline, we requested **Virgin F** from that album with the DX340 display off. It was absent from the whole preceding public queue of 23. The Apple Music screen showed its title, active row and Pause action. Two active session readings showed zero before Pause confirmed 10,933 ms. Mango stayed at 15,800 ms. The phone requested Lyrics from sleep and displayed the matching title, 78 lines and a Close action. Closing the sheet returned to the paused song. Only the counts and state are recorded. The report contained 14 successful requests. Selection took 4,834 ms, state 585 ms, Pause 514 ms and lyrics 4,438 ms.
5. A separate offline phone restart connected at 1,080 ms. Music listed the two local folders without waking the DX340. The Pixel selected **Intro -GOLD SYMPHONY-** from sleep, then **OPENING VTR** while Intro was playing. Both Mango screens identified the requested files and showed Pause. The four first-row bounds matched the earlier phone 25 trial. Selection took 8,167 and 4,160 ms. A 612 ms Pause left 9,995 ms. Apple Music stayed at 10,933 ms. All 15 requests succeeded.
6. Both trials restored Wi-Fi and a default network. Wired output stayed at 36. Pixel cellular preference and hearing limits above still apply. In additional online scrolling the same report grew to 25 successful requests. The combined screen samples included 31 distinct playlist labels and 16 album labels. Setup showed 39 saved previews after collapsing the still-expanded Connection help. This count includes earlier visits. The phone requested no playback when scrolling.

## Saving a section of Albums

**Verified on hosts 59 and 60, phone 26.** We updated Companion twice in place with the DX340 asleep and the same approved controllers, Pixel process and paused positions. During each restart we saw only HELLO and AUTHORIZE. These measurements use the installed Apple Music 7.1.0 (1635), the English layout and the tested DX340 display.

* The local adapter read the same five Downloaded Albums pages on hosts 58, 59 and 60 with an empty set of known images. All 24 positions, labels and source row keys agreed. We checked JPEG content, dimensions and SHA-256 for each thumbnail. Host 58 returned 9 pictures. Host 59 recognized more unobscured album interiors around the mini-player and floating controls and returned 12 of 14 eligible pictures. Some covers lose a narrow edge. Other cells can be too clipped for a reliable picture.
* Host 60 split the same 10,500-byte allowance among eligible album crops independently of cache hits. All 14 eligible pictures fit on their respective pages. The five page estimates were 6,075, 9,947, 6,266, 9,774 and 6,088 bytes including Base64, 150 bytes per image for fields and an additional byte per slash for JSON escaping. No extra page was opened to get those images.
* With both devices online, the Pixel reconnected in 2,017 ms. After eight swipes it showed 47 saved previews. After restarting the phone app with both devices off Wi-Fi and no default network, it connected in 1,156 ms with the player asleep. Setup still showed 47. Both reports included ten successful requests, eight of them BROWSE. The nine screenshots per visit included the same 24 album labels. Two were too clipped to compare. Of 22 comparable 428 × 428 interiors, 16 showed pictures and six had placeholders. Eight pictures matched exactly. Across the others the largest mean absolute difference was 0.824 per RGB channel and the maximum was 7 on the 0–255 scale.
* We restored both networks and explicitly opened each of the six albums from the Pixel without starting music. Setup reached 49 after two, then 53 after the other four. The first report grew from 10 to 17 entries, all seven additional requests BROWSE. The second connection took 1,103 ms with 21 browse operations among 23 successes. Returning from details can land at the player’s current scroll position.
* A new offline phone process connected in 1,077 ms while the DX340 slept. Setup showed 53, and all six previously blank tiles now showed pictures. The same 22 measurable interiors had 22 distinct pictures. On both offline visits the nine samples of the last diagnostic frame had zero new thumbnail bytes. A visible screen can reuse an earlier response. This does not measure every packet in the session. These counts cover visited items only.

## Artwork while a song starts

The following Apple Music selections started from a sleeping DX340, with Bluetooth on, both devices off Wi-Fi and no default network. We verified absence from the complete immediately preceding queue. The player showed the expected title, active row and Pause action. The two active session samples each read zero, then Pause confirmed an advanced position. The wired number stayed 36.

| Pair | Track | Prior queue | Reconnected | Selection | GET_ARTWORK | Pause | Apple paused at | Mango held at |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 60 / 26 | No Way Back | 19 | 1,096 ms | 4,619 ms | 5,443 ms | 568 ms | 11,350 ms | 9,995 ms |
| 60 / 27 | Lil’ Infinity | 25 | 1,167 ms | 4,397 ms | 4,668 ms | 567 ms | 16,591 ms | 10,155 ms |

**Observed gap on phone 26.** The album header was available, but the phone’s playback bar showed a music note during a fresh track image request. The full picture appeared later. The same report had 13 successes.

**Verified change on phone 27.** We upgraded Remote in place. The player stayed asleep with unchanged service, approval settings and sessions. The phone reconnected at 1,159 ms, sent HELLO, AUTHORIZE and GET_STATE, and showed the same 53 saved previews. When a fresh album selection and current metadata agree, the phone can use its matching preview while the larger track image arrives. A different artist, album, title, failed renewal, unapproved player, missing key or expired list disables this fallback. A separate cache retains up to 100 verified playback images. Tests simulated failed disk reads and writes. A disk failure was not observed on the Pixel.

* The Lil’ Infinity report had 15 successes. Its artwork response completed 4,660 ms after the first write. The playback bar showed the album cover in two capture windows entirely before completion, 661–1,815 and 2,222–3,368 ms. The 92 × 94 pixel interiors were identical to each other. The 3,770–4,874 ms sample overlapped completion and was excluded from timing conclusions. Two later samples at 5,260–6,381 and 6,473–7,698 ms showed a different, stable rendition of the same cover.
* On a fresh offline launch Remote connected in 1,139 ms. With the player still asleep the 261 × 260 Pixel region inside the playback picture matched exactly. There was no GET_ARTWORK request. The ten successful requests were HELLO, AUTHORIZE and eight BROWSE operations. Setup showed 53. All 22 measurable interiors among 24 album labels still showed pictures. Six matched the earlier offline visit exactly. The largest mean difference was 0.702 per channel, maximum 7. No alignment correction was needed. Nine last-frame checks reported 53 known prefixes and no new image bytes.

## Music folder regression after the album tests

**Interrupted on host 60 and phone 26.** Pixel USB observation failed before the first full Mango sample. A local Pause on the DX340 left Mango at 2,538 ms and Apple Music at 11,350 ms. The Pixel returned over USB and both networks were restored. All ten reported requests, including one PLAY_ITEM and GET_STATE, succeeded. This attempt is excluded from the playback passes. It establishes neither a continuous connection nor a Bluetooth failure.

**Verified on the following fresh attempts.** Wi-Fi was off on both devices with no default network, then restored. Internal storage → Music → AAA → Gold Symphony listed without waking the DX340. The first FLAC started in Mango. During playback, the Pixel went back to AAA and selected the first file in WAY OF GLORY. Mango highlighted both requested filenames with the matching mini-player and Pause action. Both samples for each selection reported Playing with position zero. The first item changed to the second and the final Pause confirmed progress. The first row occupied exactly `[53,580][1028,719]` before and during playback in both albums on all four builds. Each report had 15 successes, no eviction or additional connection event.

| Pair | Reconnected | Intro -GOLD SYMPHONY- | OPENING VTR | Pause | Mango paused at | Apple held at |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 60 / 26 | 1,230 ms | 8,288 ms | 4,035 ms | 546 ms | 10,155 ms | 11,350 ms |
| 60 / 27 | 1,125 ms | 8,311 ms | 4,027 ms | 480 ms | 9,675 ms | 16,591 ms |
| 60 / 28 | 1,124 ms | 8,035 ms | 3,747 ms | 540 ms | 9,675 ms | 5,790 ms |
| 60 / 29 | 1,065 ms | 8,153 ms | 3,642 ms | 442 ms | 9,835 ms | 11,130 ms |

The selection times are end-to-end request completion times on the phone. In particular, selection from sleep took over eight seconds. The display can wake for the opted-in file selection. The local file list and BLE reconnection stayed usable while the player slept. These tests do not establish headphone audibility, exact timing of sound or the complete per-source acceptance targets.

## Background return on host 60 and phone 27

**Verified on USB power.** After the Mango trial, both devices slept with the phone behind Home and Companion’s window closed. From 08:54:25 to 09:24:55 local time, 62 checks covered 1,830.078 seconds without a read retry. Both pairs of sleep and wake markers, service epoch, app processes, two foreground services, one GATT server connection, wired output 36 and paused positions remained stable. No phone writes or connect or disconnect events appeared during the interval.

Only the Pixel was woken. Its existing report grew from 15 to 18 successful entries without a connection change or eviction. GET_STATE took 391 ms, Play 585 ms and Pause 543 ms. Mango’s OPENING VTR advanced from 9,675 ms through an active reading at 10,022 ms to paused at 15,624 ms. Apple Music stayed paused at 16,591 ms and the player display remained off. This is a desk test on the identified versions and power source.

## Save covers on the phone

**Verified with host 60 and phone 28.** The in-place update kept the player service, sleep markers, both paused positions, original approvals, browsing options and 53 saved previews. Remote reconnected at 1,199 ms. The figures below measure the whole visit from opening a section to checking the count. A cover can appear at several sizes, and several rows can share a cover. Save covers reads up to four more pages without starting a song.

| Selection on the Pixel | Player and phone network | Additional page requests | First request to last reply | Saved at end |
| --- | --- | ---: | ---: | ---: |
| Artists | Both online | 4 | 18,217 ms | 83 |
| Artists after restarting Remote | Both offline | 4 | 12,296 ms | 85 |
| Artists, then Stop on another restart | Both offline | 2 | 6,013 ms | 85 |
| Playlists | Only the DX340 online | 4 | 12,536 ms | 90 |
| Playlists after restarting Remote | Both offline | 4 | 10,978 ms | 90 |

We verified default network and Wi-Fi on each device. In the offline cases both were absent on the named device. Bluetooth stayed on. The Pixel reported no ready SIM and a mobile data preference of 1. Wi-Fi was restored after each trial. Both tracks stayed paused at their original positions throughout these reads.

* The online Artists action showed all four progress steps. From the first screen and three swipes we compared the same 25 fully visible rows using 108 × 108 RGB crops. We found pictures in 18 rows online. All 18 showed pictures after the offline restart and one more filled in. Nine interiors matched exactly. With at most one pixel of vertical alignment, the largest mean absolute channel difference was 2.88 on a 255-point scale, rounded up. The other six rows still had placeholders. We did not sample the entire collection. The final online frame included six new thumbnails and the final offline frame used six saved references without new image bytes. Earlier frames can add pictures that are available locally on the player.
* Stop was visible from the first page. The Pixel had submitted the second read by the time the test tapped Stop. The second reply completed. No third read or playback request followed.
* With Wi-Fi on the player alone, the last Playlists frame carried five thumbnails. We then tapped AAA. The observer incorrectly treated the disabled Reload control as an error and left the list during **Finding your selection…**. Three successful reads followed that tap. This interrupted test gives no result for opening the playlist. After correcting the observer we repeated the test offline.
* After reopening Remote with both devices offline, all six fully visible playlist thumbnails matched the earlier Pixel screen byte for byte. The last frame carried five references with zero new images. AAA occupied `[47,966][1033,1152]` both before and after saving. One tap opened AAA with One Night Animal first. The phone’s first five reads retraced the list, the sixth opened the playlist and one additional page loaded automatically. This exposed a long wait for an item near the top.

## Playback controls during image transfer

**Verified on host 60 and phone 28.** With Wi-Fi off on both devices and no default network, the Pixel reconnected at 1,122 ms while the player slept. It opened AAA Dome Tour 2017 - Way of Glory - Set List. We put the DX340 display back to sleep before choosing Magic, absent from all 10 entries of the immediately preceding public Apple Music queue. The selection completed in 4,912 ms. The player showed Magic by AAA with Pause available at wired volume 36. The session reported Playing at zero and Mango stayed paused at 15,624 ms.

The Pixel received a state reply in 633 ms and requested the track image. The phone’s Pause request began 3,146 ms after the first image write, inside the recorded touch interval of 3,065–3,171 ms. Pause completed in 589 ms with 1,949 ms left before the 5,689 ms artwork reply finished. Both apps showed paused controls, Apple Music at 5,790 ms. The 13 successful requests shared a single connection. This measures control availability during one transfer.

## Bluetooth audio after a Music selection

**Verified on host 60 and phone 28.** From the end of the offline two-folder trial we restored Wi-Fi and started OPENING VTR over the wired route using the Pixel. The paired Windows receiver opened while Mango was playing. The phone showed Bluetooth output 50, then wired 36 when the receiver closed. Mango went to Stopped at zero. No Refresh or player interaction was needed. A single Restart reached a Playing observation after 2.39 seconds on the PC’s clock. The phone got its confirmed reply in 3,166 ms and Pause in 507 ms. The final position was 6,153 ms. Apple Music remained paused at 5,790 ms.

The display stayed off with the same sleep and wake times, app processes and one GATT server connection. The phone’s existing report grew from 15 to 18 successful requests. The three new requests were Play, Restart and Pause. The DX340 reported active Bluetooth audio. The Windows system output meter had 47 positive samples out of 47, with zero positive samples before and after. We left Windows level and mute unchanged and sent no player volume request. This meter observes all PC audio. It cannot establish headphone audibility or fidelity. The original street accessory and walking conditions remain untested.

## Opening the first playlist after saving four more pages

The host 60 adapter read the first page, advanced four times and reopened the named Downloaded section in a separate read-only test. The first 8 playlists, 11 artists, 4 albums and 8 songs had the same order, positions, labels and keys on reopening. Every section had a new collection identity and new control IDs. These checks were local to the DX340.

**Verified end to end on host 60.** The phone 29 update preserved all 90 previews and reconnected at 1,248 ms without waking the DX340. Both trials below restarted Remote with both devices off Wi-Fi and no default network. We saved four more pages of Playlists, then tapped the same AAA row. Times start with the first phone request for that tap. They exclude the earlier Save covers time and the overhead of observing the screen.

| Phone | Connected at | Save covers | Reads including next page | Through first tracks | Through automatic next page |
| --- | ---: | ---: | ---: | ---: | ---: |
| 28 | 1,161 ms | 10,978 ms | 7 | 17,211 ms | 21,350 ms |
| 29 | 1,117 ms | 10,538 ms | 3 | 6,875 ms | 11,018 ms |

Phone 29 reopened the named section with one text request. The entire ordered first page had to match before Remote could open the live folder. The app discarded old controls. The playlist header interior and two visible song previews matched the phone 28 captures exactly. The first five tracks had the same labels and positions. No Play, Refresh or second tap occurred. Both runs ended at 90 saved previews. The time difference is one paired observation. It does not guarantee latency for other sections or players.


## Offline Apple Music on host 60 and phone 29

**Verified playback.** Each trial began with a fresh Remote process. Both devices had Bluetooth enabled, Wi-Fi off and no default network. We restored Wi-Fi after testing. Each track was absent from the complete immediately preceding public queue. We selected it with the DX340 display off. The player showed the expected song with Pause available. The two active session samples read zero and a later Pause confirmed progress. Mango stayed paused at 6,153 ms and the wired volume stayed at 36.

| Track | From | Previous queue | Connected at | Selection request | Pause request | Apple Music paused at |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Blood on Fire | AAA 10th Anniversary Best | 22 | 1,114 ms | 2,857 ms | 634 ms | 12,389 ms |
| A・RA・SHI | Songs | 27 | 1,116 ms | 3,055 ms | 555 ms | 11,694 ms |
| Virgin F | AAA 2nd Anniversary Live | 101 | 1,156 ms | 5,441 ms | 640 ms | 11,130 ms |

* **Albums.** Saving four more pages took 9,682 ms. The last reply referred to two saved images without sending a new thumbnail. The original AAA 10th Anniversary Best tile stayed at `[47,1480][522,1983]`. Rechecking the first page and opening the album took 5,472 ms in total. The large header on the DX340 was blank offline. The Pixel displayed the saved picture. Its 345 × 346 pixel interior at `[367,647][712,993]` matched before and during playback of track 1. Setup still counted 90 previews. The 17 successful requests included no GET_ARTWORK.
* **Songs.** Saving four more pages took 20,569 ms. Setup went from 90 to 123 previews even offline. The last page used 96 known image prefixes and carried seven references and five thumbnails. Apple Music can already have pictures available locally. A・RA・SHI by ARASHI stayed at `[47,779][1033,934]`. Playback uses live controls in the same collection. The phone made five read-only requests to find the original row in 14,036 ms. Through the single PLAY_ITEM result it took 17,104 ms. The faster first-page shortcut applies only to folders. Of 19 requests, only the separate lyrics lookup failed.
* **Lyrics unavailable for A・RA・SHI.** The paused song returned LYRICS_UNAVAILABLE after 8,657 ms offline and again after 8,904 ms with both devices online on the same control connection. The Pixel offered Close and neither paused position changed. This result is specific to the song, app and attempts.
* **Lyrics available for Virgin F.** The next offline launch retained 123 previews. After playing and pausing track 3 from a different album, the phone requested lyrics with the DX340 asleep. The sheet showed the title and 78 lines totaling 2,412 bytes after 4,482 ms. Closing it left both paused positions unchanged. All 13 requests succeeded. The phone discards the text on close. Only counts and outcomes are in this record.

## Audio change on host 60 and phone 29

**Verified with the paired Windows receiver.** We continued from the two-folder test after restoring Wi-Fi. Play from the Pixel took 529 ms. Windows joined during playback. The Pixel showed Bluetooth output 50. When Windows closed its receiver the phone showed wired 36, Mango stopped at zero and **Restart** available. One tap reached observed playback of OPENING VTR in 2.02 seconds by the PC clock. The phone received confirmation in 3,053 ms. Pause took 476 ms and left Mango at 4,872 ms. Apple Music stayed paused at 11,130 ms.

The original report grew from 15 to 18 successes. The only new requests were Play, Restart and Pause. The app processes, DX340 sleep and wake markers and single BLE connection stayed unchanged. There was no Refresh, volume command or player interaction. The DX340 reported active Bluetooth audio. The Windows output meter showed 47 positive readings out of 47 during the test and none before or after. The level and mute settings were unchanged. This checks the Windows audio route. The street accessory, independent headphone audibility and audio quality remain unverified.

## Background return on host 60 and phone 29

**Verified on USB power after the audio change.** Both displays remained off from 10:26:15 to 10:56:45 local time. The Pixel was behind Home and Companion’s window was closed. Across 62 checks covering 1,829.750 seconds there were no read retries, phone writes, disconnections or reconnections. Both foreground services, app processes, sleep and wake markers, service epoch, one BLE connection, wired output 36 and paused positions held.

We woke only the Pixel. GET_STATE took 464 ms, Play 694 ms and Pause 480 ms. The report grew from 18 to 21 successes without eviction or a new connection. Mango’s OPENING VTR advanced from 4,872 ms through an active reading of 5,222 ms to paused at 10,664 ms. Apple Music remained paused at 11,130 ms. The DX340 display stayed off. Unplugged, bag and walking tests remain separate.

## Local builds and verification through phone 29

Windows ran `scripts/build-android.ps1`, `scripts/build-phone.ps1` and `python -m unittest discover -s scripts -p "test_*.py"`. Both APK SHA-256 values after rebuilding matched the exact installed apps in the [trial record](2026-12-17-saved-covers.json). The development signer stayed the same. The apps were installed in place.

* **Android.** The JVM suites grew from 411 tests at host 58 to 414 at 59 and 417 at 60. With the later controller cache changes the reports covered 423 tests across protocol (113), controller (13), library cache (7), source adapters (201) and host (89), without failure or skip. Assembly and lint succeeded.
* **Flutter 3.41.4.** The shared suite passed 227 tests on phone 24, 241 on 25, 247 on 26, 266 on 27, 301 on 28 and 341 on 29. Analysis, Android release compilation and lint succeeded. Gradle 8.14 reported deprecated features. Python passed 94 tests. [Hosted results](../continuous-verification.md) cover separate simulator and unsigned iPhone jobs.
* **Earlier failures retained.** Tests on phone 27 needed to restore the simulated platform after a run and model an absent cover explicitly. Phone 28 analysis flagged an unnecessary import and a private type in a test. On phone 29 a pending-command test initially required the entire controller to be idle when an unrelated command was still active. The check now verifies the stale tap cannot open anything while that command stays pending. Test braces were corrected after analysis. The focused 101 tests and full suite passed.

## Reusing covers with 123 saved previews

**Verified on host 60.** The phone keeps up to 512 library previews, but one Bluetooth request can name only 96 images to skip. With 123 previews already saved, phone 29 sent the 96 most recently written hashes for that player. Apple Music on the DX340 returned five thumbnails in the sampled Playlists reply on each of two fresh offline launches. Those same images were already on the Pixel.

Phone 30 (`e840ba7`) remembers which verified images appeared on each page. It prioritizes the requested page and its neighbors within the existing allowance. The small local index carries no titles or playback controls. Entries must still match an image for the current player. A missing index, cleared data or a changed page can cost another transfer. No whole-library search or internet lookup runs on connection.

The in-place update retained all 123 previews. The Pixel reconnected at 1,229 ms and reported three successes. A follow-up ADB settings read failed. After USB returned, a separate check confirmed the same player process, service epoch, sleep markers, settings, selected source and paused sessions. Only the phone process changed.

| Phone and fresh launch | Linked at | First two Playlists reads | Thumbnails in second reply / references | Four Save covers reads | Successful requests |
| --- | ---: | ---: | ---: | ---: | ---: |
| 29, from Music | 1,148 ms | 11,476 ms | 5 / 5 | 14,797 ms | 9 |
| 29, from Apple Music | 1,250 ms | 11,246 ms | 5 / 5 | 15,300 ms | 8 |
| 30, learning pages | 1,170 ms | 11,484 ms | 5 / 5 | 15,272 ms | 8 |
| 30, returning | 1,078 ms | 8,055 ms | 0 / 5 | 10,366 ms | 8 |
| 30, returning again | 1,105 ms | 8,048 ms | 0 / 5 | 10,980 ms | 8 |

Both devices had Wi-Fi off and no default network during each browse. The Pixel had no active SIM and mobile data preference 1. The DX340 stayed asleep until the library request. All six visible preview interiors matched the online screen exactly before and after the four extra reads. Each final sampled reply had five references and zero thumbnails. The diagnostics cover the second and final replies, not all intervening images. The table times span the first submitted request in each group through its last result. They exclude the connection and user gestures. Both apps remained paused, and each count stayed at 123. Wi-Fi and default networks were restored after every run.

## Offline selection and an expired album on host 60 and phone 30

**Playback and covers verified. Subsequent controls failed.** From the Albums grid the Pixel saved four more pages in 15,127 ms. The AAA 10th Anniversary Best tile retained its position. Rechecking the first page and opening the album took 5,041 ms. Blood on Fire was already in the full 19-item queue. Track 2, Harikeenriri, Bosutonmari, was absent. A single selection with the player display off reached the correct Apple Music mini-player and a playing session. The two live position snapshots read zero. Pause showed 12,510 ms. Mango remained paused at 10,664 ms. The DX340 album header was blank. The phone kept the same album image before and during playback without a GET_ARTWORK request. Setup still showed 123.

Although all 17 requests succeeded, Remote displayed **Page expired. Reload Albums.** The player reported `redraw` and no usable page. Two post-click reads each passed the original album check, yet their live controls did not match one another. The phone disabled further taps. This failure is recorded separately from playback.

**Music regression passed.** On a fresh offline launch from Apple Music, switching to Music and listing AAA → Gold Symphony kept the display off. Tapping its first FLAC selected Intro -GOLD SYMPHONY-. While Mango was active, choosing the first FLAC in WAY OF GLORY selected OPENING VTR. Both first rows stayed at `[53,580][1028,719]` before and during playback. The source screens and public sessions matched both titles. The two PLAY_ITEM results took 7,973 and 4,131 ms. Mango reported zero in the live snapshots, then 10,155 ms on Pause. Apple stayed paused at 12,510 ms. The Pixel recorded 15 successes on one link. Wired output remained 36. No volume command was sent.

## Apple Music after Play and Pause

**Host 61 and phone 30.** We added a bounded read-only check when Apple Music moves matching tracks during the playing animation. Consecutive observations must agree before the phone receives fresh controls. This cannot dispatch playback. When the DX340 updated in place, the Pixel reconnected 3,704 ms after entering Connecting. The player stayed asleep. The only new phone requests were HELLO and AUTHORIZE. The Companion process and epoch changed. The phone process, player approvals, permissions, output and both paused positions were unchanged.

* **Verified.** The Pixel selected Virgin F from outside a 26-item queue, then Paradise Paradise and Kuchibirukara Romantica in the same album. The DX340 was asleep at each selection. The matching source screens had an active session, and the subsequent paused positions were 12,619, 11,117 and 11,257 ms. The three rows and the album image stayed in place. All 24 requests succeeded. These controls renewed without an additional redraw.
* **Failed on the next selection.** On AAA 10th Anniversary Best, track 2 was outside the full 21-item queue. Harikeenriri, Bosutonmari played. One redraw occurred. This time the host renewed the page and the Pixel still showed enabled tracks. Pause advanced to 12,617 ms. The subsequent tap on track 1, Blood on Fire, returned STALE_LIBRARY in 1,450 ms. There was no second tap or playback change. The report contained 17 successes and this one failure.
* **Diagnosis.** The window, album title, collection count (29) and five ordered song labels and actions still matched. The content layer had moved from `0.3` to `0.1`. In a separate online Play and Pause check on the same track, the DX340 exposed content at `0.1` when paused, `0.3` on both active reads, and `0.1` again when paused. In the measured song list the only difference after removing the layer prefix was that the playing row hid its number. The mini-player moved between the gradient and the album. The track advanced from 12,617 to 22,567 ms. Neither playback action requested a new song.

**Host 62 and phone 30.** The source adapter now recognizes this specific third layout. The album, artist and numbered controls must match in the same window before the host can translate an action. An unknown structure, changed label or ambiguous numbering cannot authorize a tap. The host still checks the exact live node and action. The local parser check matched five paths for each of 16 ordered pairs of the four observations. It used the public node fields in the debug snapshots with enabled flags assumed true because those flags were absent. Separate synthetic tests cover disabled nodes. No raw snapshots are included here.

The host update restored the link in 3,118 ms from Connecting. The DX340 remained asleep. The same phone connection report grew by two successful requests. Its earlier STALE_LIBRARY belongs to host 61. A setup script initially looked for a separate help screen when the phone was already showing the expanded options. It stopped before installing. We used the actual Setup screen for the subsequent successful update.

On a fresh offline launch, the Pixel selected Virgin F outside a 26-item queue. Four more album reads took 10,106 ms, and rechecking and opening the first album took 5,112 ms. The album picture persisted through playback with no GET_ARTWORK. Apple paused at 12,628 ms and Mango stayed paused at 10,155 ms. All 16 requests succeeded.


**Another failure retained.** Host 62 played track 2 of AAA 10th Anniversary Best from outside the full 19-song queue. Track 1 then worked on the same screen after Pause. Returning to track 2 also played the correct song. Paused positions were 12,884, 11,195 and 10,934 ms. Each selection started with the display off, the same album cover and the same three row bounds. Although all 23 requests succeeded, after that third selection the host reported `redraw` with no published controls. The list expired. Four more pages took 10,402 ms. Opening the album after rechecking the first page took 5,305 ms. Two additional page reads preceded the first PLAY_ITEM.

The host had been using the last issued layout as the comparison for renewal, even when it had verified a newer layout just before tapping. That matters after a pause or rapid change. Host 63 compares against the exact layout it verified immediately before the action, keeps the original revision and collection, and discards an intermediate animation only when the new view matches the validated controls and numbering. Two successive verified observations are still required. It reports only the layout category numbers and redraw count for local diagnosis. The in-place upgrade reconnected automatically after 3,068 ms from Connecting with unchanged sleep markers, approvals and paused positions.

**Host 63 and phone 30, first offline selection.** From a new Remote process, tapping Virgin F outside the complete preceding 26-song queue started the right song. Apple Music was active on both source samples and paused at 12,765 ms. The first three row bounds and cover interior stayed the same through playback. The phone had fresh controls and made no GET_ARTWORK request. All 12 requests succeeded. Mango remained paused at 10,155 ms.

**Offline lyrics after another restart.** With Wi-Fi off and no default network on either device, Remote reconnected to the sleeping DX340. HELLO, AUTHORIZE and GET_LYRICS were the only requests. The last took 4,650 ms. The phone showed the matching Virgin F title and 78 lines (2,412 bytes). Closing lyrics left both paused positions unchanged. Setup still counted 123 saved previews. The evidence records counts only. Lyrics are transient. Both Wi-Fi connections were restored.

### Five choices on one album

**Verified on host 63 (`1c7e447`) and phone 30 (`e840ba7`).** Both devices had Wi-Fi off and no default network. The Pixel had no active SIM. The mobile data preference remained 1. Four more pages took 10,362 ms. The final page referenced both covers and sent no new thumbnail. Rechecking the top and opening AAA 10th Anniversary Best took 5,707 ms. Two further page reads preceded the first selection.

We selected tracks **2 → 1 → 2 → 1 → 2**, pausing after each and switching the DX340 display off before the next tap. The first song was absent from the complete 19-item queue. All five source screens and sessions matched. Each phone tap produced one PLAY_ITEM.

| Track | Reply in ms | Position on Pause in ms | Next tap available |
| --- | ---: | ---: | --- |
| Harikeenriri, Bosutonmari | 3,307 | 12,227 | Yes |
| Blood on Fire | 4,208 | 11,285 | Yes |
| Harikeenriri, Bosutonmari | 4,302 | 11,125 | Yes |
| Blood on Fire | 4,223 | 11,339 | Yes |
| Harikeenriri, Bosutonmari | 4,322 | 11,076 | Yes |

Apple Music showed a blank header on the player. The phone kept the previously saved image through all five switches. The checked interior and the first three track bounds matched the opening screen after every selection and pause. There were no further artwork requests. All 29 requests succeeded on the same connection. The observed layer sequences alternated between `113` and `112`. Each pair of post-click reads passed without a further redraw. The additional read during an animation has unit coverage. We did not observe it in this run.

Both live position samples for each track read zero. The later pause showed the progress above. Mango stayed paused at 10,155 ms and headset output stayed at 36. Setup still showed 123. This covers five deliberate choices with pauses. It does not establish the result of rapid taps during an outstanding request or verify headphone audibility.

## Music folders and Bluetooth audio on host 63 and phone 30

**Verified on the Pixel 9a and DX340.** Remote opened from a new process with both devices off Wi-Fi and without a default network. The connection report reached Connected at 1,092 ms. We opened Apple Music, put the display back to sleep and switched to Music. Internal storage → Music → AAA → Gold Symphony listed the files without waking the player. One tap on the first row started **Intro -GOLD SYMPHONY-** in Mango. While Intro was playing, the Pixel went back to AAA and opened WAY OF GLORY. One tap on the first row started **OPENING VTR**. Mango highlighted both correct filenames and showed Pause. The four first-row bounds before and during playback were identical at `[53,580][1028,719]`. The PLAY_ITEM replies took 8,711 and 4,077 ms. The active samples read zero. Remote’s Pause left Mango at 9,835 ms. Apple Music stayed paused at 11,076 ms. All 15 requests succeeded. Both Wi-Fi connections were restored.

**Verified with Windows as a second Bluetooth device.** From the same Remote session we started OPENING VTR over the wired output with the DX340 asleep. Windows opened a paired A2DP receiver during playback. Remote showed 50 and the Android Bluetooth service reported audio playing. The Windows output meter had 46 positive samples in 46 readings and zero positive readings before and after. Its level and mute settings were unchanged. The meter can include other Windows sounds.

On receiver disconnect, the phone showed **Stopped**, zero elapsed, **Restart** and the wired output value of 36. One Restart from Remote brought the same title back to Playing in 2.36 seconds by the observer clock. The observed command reply arrived in 3,098 ms. Pause left Mango at 5,993 ms. Apple Music stayed paused at 11,076 ms. The report grew to 18 successes with only Play, Restart and Pause added. No Refresh, volume request, new connection event, phone process change or DX340 wake occurred. This test used a desk receiver. The owner’s original street accessory and walking conditions are untested on this build.

## Background return on host 63 and phone 30

**Verified on USB power after the audio change.** Companion’s window was closed. We sent the Pixel behind Home and put it to sleep with the DX340 already asleep. From 12:30:06 to 13:00:36 local time, 62 observations spanned 1,830.047 seconds. Both displays stayed off. Both foreground services, the app processes, host epoch, sleep and wake markers, one server connection, paused positions and wired output 36 were stable. There were no observer retries, phone command writes, logged disconnections or reconnections.

We woke only the Pixel and returned to Remote. The phone automatically checked the state in 440 ms. One Play and one Pause took 617 and 557 ms. Mango progressed from 5,993 ms to an active sample at 6,350 ms and paused at 11,952 ms. Apple Music stayed paused at 11,076 ms. The phone’s original 15 successful requests for the local file test, three for the receiver and three on return remained together with no error, eviction or new connection. The DX340 stayed asleep throughout. This powered test does not establish unplugged endurance.

## Quick taps in Music folders

**A test assumption failed first.** A fresh offline Remote process reopened WAY OF GLORY on Library. The observer expected the Music root and stopped before choosing a song. Both paused positions were unchanged and Wi-Fi was restored. On a new offline launch the Pixel opened the previous folder again. Tapping **Music** returned directly to the root, with AAA visible. Both folder screens were available while the DX340 was asleep.

**Verified on host 63 and phone 30.** We tapped the first file, then immediately tapped the second while the first command was outstanding. After the first selection took effect, we entered a different album and repeated the two taps during active playback. The extra taps below are timed from the first Bluetooth write on the phone. Each range includes the start and end of the second touch command. Request durations in the last column include submission.

| First tap | Extra tap | Extra touch in ms | Observed on Mango | PLAY_ITEM reply in ms |
| --- | --- | ---: | --- | ---: |
| 01. Intro -GOLD SYMPHONY-.flac | 02. CALL.flac | 435–556 | Intro -GOLD SYMPHONY- | 5,114 |
| 01. OPENING VTR.flac | 02. MAGIC.flac | 420–540 | OPENING VTR | 3,955 |

Both extra taps came after acceptance and before the matching reply. The phone showed a wait indicator on the first row. The first four filenames, bounds and enabled states matched before the selection and after confirmation. Each pair emitted exactly one PLAY_ITEM. The DX340 highlighted the right filename both times. The second selection began while the first file was playing. The session reported zero during playback and 10,635 ms on the final Pause. Apple Music remained paused at 11,076 ms. All 12 requests succeeded on one connection. Both Wi-Fi radios were off with no default network during the checks and restored after. Bluetooth stayed on and wired output stayed at 36.

## Quick taps on an Apple Music album

**Verified offline with host 63 and phone 30.** From a fresh Remote process the Pixel opened Playlists, chose Albums and opened AAA 2nd Anniversary Live. Virgin F was absent from the full preceding 26-item queue. We put the player display to sleep before selecting it. We then chose two more songs during playback, without pausing between tracks. In each case, we tapped the adjacent row after the first command had been accepted and before its reply. The timing convention is the same as for Music above.

| Intended and observed track | Extra tap | Extra touch in ms | PLAY_ITEM reply in ms |
| --- | --- | ---: | ---: |
| Virgin F | Red Soul | 446–551 | 4,469 |
| Kuchibirukara Romantica | Paradise Paradise | 433–583 | 4,154 |
| Paradise Paradise | Virgin F | 407–537 | 3,337 |

Each pair sent exactly one PLAY_ITEM and one state read. The player’s mini-player and active session matched the intended song each time. The phone kept the same saved album cover, showed the selected song and made the four rows available again without a reload. The verified layout sequences were `112`, `222` and `222`. Both active positions per song read zero. The final Pause showed 12,208 ms. Mango stayed paused at 7,273 ms. The Pixel connected at 490 ms and logged 17 successes. Setup counted 123 previews. Both devices had Wi-Fi off and no default network until the trial ended. Wi-Fi was restored. Wired output stayed at 36.

**Position checks for both libraries.** The first four rows of each of the five selections above had identical bounds and enabled states before the first tap and after confirmation. We also checked the pending screenshots. Comparing the light and dark pixels in each title area, with a separate brightness threshold for each crop, gave identical text bounds in all 20 comparisons. Zero to eight individual mask pixels per title changed as the progress indicator appeared. These samples cover the pending state, without measuring every animation frame.

## Reopening Remote with a Bluetooth audio device connected

**Verified with host 63 and phone 30.** We closed the Remote process, waited for the old BLE connection to clear, then connected a paired Windows A2DP receiver to the DX340. We reopened Remote with Bluetooth audio already connected. After one Play from the Pixel, we sent Remote behind Home and turned off the phone display. Windows disconnected the audio device while the phone was still asleep. We woke only the phone, returned to Remote, used the action it offered and paused after playback resumed. Companion’s window stayed closed. Neither the host process nor its service epoch, display sleep time or wake time changed. No volume commands were sent.

**Mango Player.** The initial check stopped before opening the receiver. At 7.343 seconds from the connected baseline, Remote’s process was gone while the player still reported one connection. At 28.875 seconds the server showed zero and was advertising. Those samples do not time the disconnect itself. We continued from that state. OPENING VTR remained paused at 10,635 ms through the audio change and the new phone connection. Remote reached Connected at 1,406 ms. It showed Bluetooth output 50 and Play. After Play the player reported active audio. The Windows output meter was positive in 47 of 47 readings and silent before and after. Other Windows sounds can contribute to the meter.

When Windows disconnected, Mango stopped at zero. The sleeping phone had no foreground activity and the observer stopped on a missing match. We resumed on the same phone and Companion processes, with one connection and the same power markers. Remote showed wired output 36 and Restart. One tap brought the same track back to Playing in 2.062 seconds by the observer clock. The reply took 2,953 ms. Pause left Mango at 7,273 ms. Apple Music stayed paused at 11,076 ms. All six requests succeeded, including one automatic state read and the three requested actions. There was no manual Refresh or replay.

**Apple Music.** Following the same sequence, the server had one connection at 7.203 seconds and zero at 9.140 seconds from the connected baseline. Paradise Paradise stayed paused at 12,208 ms through receiver connection and the Pixel’s fresh launch. The report reached Connected at 1,631 ms. The Pixel showed the saved image and Bluetooth output 50. After Play, the Windows meter was positive in 46 of 46 readings, with zero positive readings before and after. Both receiver tests left the Windows level and mute state unchanged.

On disconnect, Apple Music paused at 29,309 ms. Returning to the phone showed the same track, wired output 36 and Play. One tap resumed playback. The command took 407 ms. We saw a playing sample at 30,006 ms and paused at 38,720 ms. All six requests succeeded, including the automatic state read. The connection held. The inactive Mango session also reacted to the receiver disconnect, changing from Paused at 7,273 ms to Stopped at zero. The BLE results do not establish headphone audibility, in-motion use or the behavior of the original street accessory.

**Final device state.** On the same link the phone selected Mango, restarted OPENING VTR and paused it at 6,895 ms. Apple Music remained paused at 38,720 ms. The connection report grew to nine successes with no new connection event. The last checks found both devices on Wi-Fi with Bluetooth on, the DX340 display asleep, the headset at 36, Remote on Player, existing approvals and optional access retained, and storage mounted. No download location or music files were changed.

## Local checks on the installed pair

* **Companion and Android modules.** Windows ran `scripts/build-android.ps1` again after the host change. The SHA-256 of the resulting Companion matched the installed host 63. The XML reports list 113 protocol, 13 controller, 7 library cache, 206 source adapter and 99 host tests. All 438 passed without skips. Debug lint reported 42 warnings for Companion, 6 for the native reference Remote and 1 for the UI probe. Gradle also reported deprecated features.
* **Phone 30.** The focused 129 checks and the full 350-test suite passed. `scripts/build-phone.ps1` produced the installed Android development APK using the pinned Flutter SDK. Analysis, release compilation and lint succeeded. Release lint retained five warnings. `aapt dump permissions` found no INTERNET permission in the tested Companion or shared phone APK. `apksigner verify --print-certs` confirmed valid signatures and a matching signer.
* **Follow-up tests only.** `flutter analyze --no-pub` reported no issues and `flutter test --no-pub --reporter expanded` passed 355 tests after adding five regressions. Both Android and iOS widget layouts kept a local first row under a held touch while the previous title disappeared and returned. Tapping row two while the first command was pending sent no additional command. Five Apple Music choices used only the latest verified row IDs while the mini-player switched pictures. Each extra pending tap was ignored. The first test version omitted the platform reset before Flutter checked its invariants. Both platforms passed after restoring the test setting at the end of the case.
* **Synthetic capacity check.** In a temporary Windows directory, the real Dart store received 640 different test JPEGs across 160 pages. Reopening retained 512 entries with correct hashes, including 128 pages of hints. Each lookup named up to 96 known images and preferred the requested page. A second player could not borrow the first player’s covers. Clear left no entries. This did not erase the Pixel’s saved previews.
* **Tooling.** `python -m unittest discover -s scripts -p "test_*.py"` passed all 94 checks. [Hosted Apple verification](../continuous-verification.md) and [personal iPhone installation](../iphone-without-app-store.md) have separate evidence. The simulator tests do not prove physical iPhone control.
