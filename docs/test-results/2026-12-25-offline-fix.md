# Offline cover repair and timed lyrics

25 December 2026, Hong Kong time · [Measurements and APK hashes](2026-12-25-offline-fix.json) · [Phone instructions](../connection-guide.md#browse-once-reuse-covers-offline) · [Earlier trial](2026-12-25-pixel-offline-apple.md)

## What changed on the devices

The [earlier build](2026-12-25-pixel-offline-apple.md) displayed 22 of 24 first-view images and opened the Apple Music panel on a local lyric miss. Those results still describe that build. The changes here are based on `4e9363022a678d43fba231b60f503fd5764e41e0`. The APK hashes identify local development builds. The version numbers did not change.

| Device | Installed in place | Source versions |
| --- | --- | --- |
| DX340, Android 13 | Companion 0.1.0 (1), `866ffd2d…` | Apple Music 7.1.0 (1635), Mango 4.1.37 (240) |
| Pixel 9a, Android 17 | Remote 0.2.0 (2), `d095cc03…` | Flutter Android release, stage flutter9 |

The installed and candidate signer matched before each update. Both installed APKs matched the final files. No uninstall, data clearing, pairing change or download migration was needed. The earlier Remote stages in the measurements identify intermediate evidence, not additional release numbers.

**Offline at the sampled checks.** Both devices had Bluetooth on, Wi-Fi off and no active default network. The Pixel had no data subscription or cellular connection. Its mobile-data switch stayed on, so strict cellular-off T01 remains open. The final Remote reconnected from three new processes by 4.42, 4.42 and 4.34 seconds after launch. Each showed the current song with only HELLO and AUTHORIZE in the new client log and unchanged DX340 sleep/wake times. These are observation times on the desk.

## Physical cover checks

Apple Music sometimes draws a cover behind its own controls or omits row positions after a return or search. A single image can also appear in several lists. **Find missing covers** can now check up to four loaded targets. It gives visible gaps priority. It reads playlist headers or searches Downloads, checks the result against the original recording and returns through a fresh list. The phone preserves its scroll offset only with matching context. Ambiguous or changed rows can keep a placeholder. Thumbnail recovery never supplies a playback ID.

**Verified on the final Pixel release after process restarts.** The phone retained its existing and repaired previews. The list still came from the source over Bluetooth. Fresh assisted browsing and the independent source inspection used the DX340 display. The results do not establish complete coverage from an empty phone cache or a screen-off Apple Music library.

| Sample | Result | Comparison |
| --- | --- | --- |
| Playlists overview | 6/6 | Same ordered rows and six distinct Pixel crops as before the restart |
| First 25 tracks of a live playlist | 25/25 | Corresponding source images, RGB correlation 0.9037–0.9474 |
| First 29 All songs rows | 29/29 | Corresponding source images, RGB correlation 0.9014–0.9938 |
| Three pairs inside those 29 rows | 3/3 | Both members matched the correct image in each pair, including the original and alternate covers |

For the two track lists, capture the phone first, then inspect Apple Music independently. Scroll the source to expose rows hidden behind the mini player. Align each window by the ordered title and subtitle sequence, require one alignment and exclude clipped source rows. Trim 9% at the edges of each crop, resize to 14 × 14 RGB and compare corresponding image values. In each pair of identical labels the intended correlations exceeded 0.90 and the crossed correlations were below 0.39. The measurements include both directions. These checks cover sampled pictures, not every recording or every future sort order.

**Earlier stages that exposed the failures.**

* **flutter1–2.** Two All songs blanks out of seven had images in Search downloads. After repair, all seven survived a restart. A playlist went from two pictures out of four to four out of four. All four matched unobstructed source crops.
* **flutter3–4.** Fifteen playlist tiles matched their source images. Back still lost pictures when Apple Music omitted every row position. Matching complete page identities restored the overview and the two tested lower views. The source did not offer a direct scroll-to-position action on the inspected Songs list.
* **flutter5–6.** A partial search and a return without positions exposed more blanks. Two adjacent identical song labels needed distinct images. With a complete ordered pair, unique neighbors and fresh list checks, the two tested eight-row views went from two and one blanks to zero. Both retained their row order and bounds. The searches used nine and seven BROWSE requests and took about 38 and 41 seconds. A manually changed player view produced a stale request in a separate check. Reloading the list was required.
* **flutter7.** Longer playlists had a numbered beginning followed by unnumbered rows. Two additional views with a missing sixth and nineteenth track were repaired with eight BROWSE requests each. All six and nine visible rows retained their bounds. Only unambiguous overlapping pages can extend that display mapping. A USB interruption on an earlier attempt was excluded.
* **flutter9.** Setup showed 344 distinct saved previews after the final list tests. There is room for 512 distinct player-scoped images and up to 2,048 row associations. This count varies with the pictures and versions encountered. It is neither a count of songs nor a guarantee that all older previews survived intermediate cache changes.

## Physical lyrics checks

The DX340 reported unchanged last-sleep and last-wake times from the initial lyric miss at 05:22:16 through return from Mango at 05:29:48. Both sources stayed paused. Only the numbered fixture was added for testing. No Apple Music private files were used.

| Check | Observed on Pixel and DX340 |
| --- | --- |
| No matching file | One local GET_LYRICS, no automatic panel read and no display wake. The separate **Read Apple Music lyrics** option was visible. |
| Standalone Apple Music match | A temporary 1,952-byte enhanced LRC with numbered markers in a previously absent shared Music artist/album folder. One local read delivered all 61 markers. The highlighted number was 36 at 176,000 ms. |
| Restart without the source file | Saved only that test copy on the phone, verified and removed the player marker and empty test directories, restarted Remote and read all 61 numbers again. Opening the saved document issued zero lyric requests. |
| Word timing | On the selected line the underline center changed from x=52 to x=260.92 with a two-second earlier offset. Closing without saving and reopening restored x=52. The paused song stayed at 176,000 ms. |
| Tap a timed line | Cancel issued zero commands. Confirming line 33 moved to 161,000 ms. Confirming line 36 restored 176,000 ms. Each sent SEEK then GET_STATE. Both lines centered at y=1021 on the Pixel. |
| Cleanup | Removed only the temporary phone copy. A fresh request showed the original miss with one local read and no wake. |
| Real Mango file | The previously saved 75-cue document matched nine visible lines in the existing shared Music file. The selected line was cue 26 at 118,287 ms. Only the source changes to Mango and back to Apple Music appeared in the command delta. |

The Apple Music case proves delivery, rendering and reuse with controlled text. The current Apple Music recording had **no matching lyrics of its own**. The earlier inventory found no exact filename match for the 43 queued titles. The player panel only exposes temporary visible lines. It can wake the player and supplies no reliable timing for a whole song. To read a full song offline, use a matching LRC, add one in the phone reader or explicitly choose and save a synced result while online. The new Remote never starts an internet search automatically.

**File analysis.** A separate read-only pass through shared Music checked 1,481 LRC files in memory with the Kotlin validation and Dart parser. All 1,481 had line timing and round-tripped through the document representation. None had enhanced word timestamps. The largest accepted input was 33,937 bytes. This is a format check, not 1,481 Bluetooth reads or proof that those files match Apple Music. An interrupted USB pass was discarded and rerun.

## Silent timing tests

**Simulated.** Two isolated Android emulators used the same final release APK and a separate silent test Companion. Each source mode supplied 105 numbered cues at four-second intervals, with no default network. The app followed normal speed, a pause at 167 seconds, a backward jump, 1.5× speed, a forward jump and another pause. All 12 Mango and 13 Apple samples while following matched the elapsed time. The extra Mango sample while deliberately scrolled away showed Follow. The first Apple drag sample arrived after following resumed, so a separate check captured Follow and automatic return. The initial simultaneous emulator start failed in the virtual Bluetooth stack. Starting them in sequence recovered the lab.

An enhanced fixture on the same virtual link supplied two word timestamps per line. At half speed 39 frames per mode showed the underline move through words 1, 2, 1, 2, 1, 2 across three lines. Both modes ended on the expected line. The fixture, emulators and raw captures are separate from the installed DX340 build. **Physical continuous playback, headphone audibility and iPhone behavior were not measured in this run.**

The [bilingual word demo](../../phone/test_support/Glass-Harbor-words.lrc) uses the project’s existing sample text and a 25-second timeline. An isolated test adapter supplied the text, the Companion icon and a silent clock to the release APK. The local video `artifacts/DX340-timed-lyrics-demo.mp4` shows the in-app view at normal speed. The file contains one 720 × 1600 H.264 video stream and no audio. The demo and its regression test were added after the production build. No changes to the installed apps were needed.

## Local verification and final state

* In `phone`, `flutter pub get --offline --enforce-lockfile`, `flutter analyze --no-pub`, `flutter test --no-pub --reporter expanded --concurrency=3` and `flutter build apk --release --no-pub` succeeded. The full suite passed 1,660 tests. iOS-themed widget tests are included.
* In `android`, `gradlew.bat :host-app:assembleDebug`, `gradlew.bat --offline testDebugUnitTest` and `gradlew.bat --offline :core-protocol:test :library-cache:test` succeeded. JUnit reported 756 passing cases with zero failures, errors or skips.
* At the repository root, `python -X utf8 -m unittest discover -s scripts -p "test_*.py"` passed 111 tests. GitHub Actions and Xcode were not run for these local edits.
* After the sleep checks, Apple Music’s own **Settings → Downloads** row showed **SD Card**. This verifies the destination only. All 43 queue titles matched in order, but the revision identifier changed. Both original positions, wired level 35, controller preferences, folder access and storage mount were preserved. Of the sampled media-session fields, only the Apple Music update timestamp differed.
* Both Wi-Fi connections were restored. The final GATT count was two. An older single-connection diagnostic consequently returned false. Companion reported two controllers connected, both foreground services were running and a fresh Pixel GET_STATE returned the same paused track. The emulators were closed.

## Repeat on other recordings

1. Compare the installed APK hashes with the measurements before considering an update. Keep the existing controller approvals, volume and storage. Verify the no-network condition independently of strict T01.
2. Open **Playlists** or **Songs** and a longer playlist. If there is a gap, use **Find missing covers → Find covers**. Check the actual images against unobstructed player rows. Return, restart Remote offline and compare again. Leave uncertain matches blank. Check later pages and another playlist order separately.
3. For a recording with a known timed file, start with the DX340 display off. Open **Lyrics**, check the current line and save the correct version. Restart the phone app and compare the first, current and final lines with no new lyric read. Verify a miss separately. Keep the panel action separate from the sleep checks.
4. When the owner has already started playback, check continuous motion on the physical source, pause, seek and resume. Compare word timing only for an enhanced LRC. Repeat on a personally signed iPhone when a Mac and hardware are available. Keep street, audio accessory, unplugged sleep, Watch and strict cellular-off testing separate.
