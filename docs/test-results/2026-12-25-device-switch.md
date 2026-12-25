# Device switch · Offline covers and Apple lyrics

25 December 2026, 17:37 HKT · Implementation paused for a handoff. The source branch is `codex/source-recovery-checkpoint`. The last parent before this work was `4e9363022a678d43fba231b60f503fd5764e41e0`. Use the GitHub branch tip and the external handoff manifest for the exported revision. Check Actions by **branch and exact commit** before relying on its results.

## Physical observations on the installed versions

| Device | Last recorded installed APK SHA-256 | New local package SHA-256, uninstalled |
| --- | --- | --- |
| DX340, Android 13, Companion 0.1.0 (1) | `866ffd2dabcac1a4fdc82dfcfa69a7ef01dc288fd8d115c1152d11c5b3aec8b4` | `208d64a0a3e526dfbc426bc1c0fe8dae5e4b5be2b50f9f67a3d13b914b63e3ff` |
| Pixel 9a, Android 17, Flutter Remote 0.2.0 (2) | `d095cc0326713bcef01a9375afd32e7fe8c8308b3729141d4d75568e845cc0ad` | `20ac77207821b7430067b4f8f56c40d660551ada60dbe7db1c2d151b237442d9` |

**Verified earlier on Android.** Read the [05:32 report](2026-12-25-offline-fix.md), [measurements](2026-12-25-offline-fix.json) and [earlier failures](2026-12-25-pixel-offline-apple.md). The 29/29 figure covers the first 29 All songs rows after browsing and targeted repairs. The same trial checked 25 rows of one playlist and six playlist tiles. No complete library count or empty-cache pass exists. The owner still sees missing or incorrect art on later songs and playlists. A restart restored sampled images. New Apple UI browsing and searches can wake the player.

**Verified earlier for lyrics.** With the player asleep, the Pixel read a real timed Mango file and a temporary Apple recording match using 61 numbered markers. The source fixture was removed. The saved test copy reopened without a new read. Paused highlighting and timing adjustment worked. Continuous motion was demonstrated on silent emulators. This does not establish availability of real Apple lyrics or physical word synchronization. An earlier explicit panel check woke the DX340 and supplied excerpts only. The last in-app download setting was **SD Card** at 05:32. Leave it there.

**Observed again around 16:55–17:02 HKT.** Both devices had Wi-Fi and Bluetooth on. Apple Music 7.1.0 (1635) was already playing, with a change of track, two controllers, headset level 35 and Mango 4.1.37 (240) paused. The Pixel displayed “No offline lyrics yet” and later asked to reopen Lyrics after a change of track or connection. A shared Music filename scan found 1,481 LRC, 2,311 FLAC and 755 WAV files. There was no filename match for the sampled artist or title. A filename miss cannot exclude tagged lyrics or a differently named recording. This was an observation with network available. No listening result, new playback command, online lyrics request or fresh SD Card validation was recorded.

The owner disconnected equipment for the switch. The DX340 was absent in the last USB inventory. No new app was installed during this pass. Volume, approvals, music files, storage and radio settings were left alone. Recheck current conditions on the next host.

## Changes beyond the last installation

* Apple Music preview scrolling can request 58% of a page on two recognized RecyclerViews only when the live node declares granular scrolling support. This aims to expose obscured rows on overlapping pages. Other nodes retain normal scrolling. A rejected action is never replayed. Whether the installed player supports this argument remains untested.
* The iPhone shares the Flutter reader, saved documents, line and enhanced word timing with Android. With a compatible Companion, Watch build 5 can request an exact shared Music match directly over Bluetooth. A paired iPhone can also send a matching document to the open Watch reader once. Apple panel excerpts are excluded. Plain text stays readable and timed text follows by line on the Watch. See [Watch instructions](../apple-watch.md#read-lyrics-on-watch-build-5).
* The last physical [Watch trial](2026-12-24-watch-pairing.md) used build 4 and a different Companion. It verifies shared controls only. The new iPhone sender, Watch reader, same-song check and their behavior on dim, loss and reconnection need personally signed device tests.

## Release checks on Windows

* **Passed.** From `android`, `gradlew.bat --offline :host-app:assembleDebug :host-app:lintDebug :core-protocol:test :library-cache:test testDebugUnitTest`. JUnit reports total 757 with zero failures, errors or skips. An initial offline build lacked lifecycle-runtime 2.6.2. A normal dependency resolution and build succeeded before the repeat.
* **Passed.** From `phone` with Flutter 3.41.4, dependency resolution, `flutter analyze --no-pub` and `flutter build apk --release --no-pub`. Two initial analyzer findings about missing braces were corrected. The [preceding report](2026-12-25-offline-fix.md) records the earlier 1,660 Flutter tests and 111 Python tests on its own source version.
* **Passed within scope.** Swift parsing and 82 Windows XCTest cases, including four Watch lyric cases. The Windows subset excludes the CryptoKit artwork implementation and its tests. Portable Swift does not validate SwiftUI, a Watch extension or an installed app. Use the GitHub Mac results for the exported commit and retain separate physical gates.
* **Verified locally.** Both APKs passed `apksigner verify --print-certs` against their respective recorded signer digests. Local outputs are under `artifacts/dec25-wide/Android/` on the exporting Windows PC. No signing material, raw captures or APKs are tracked. Compare the actual installed certificate again before any in-place update. Do not uninstall to resolve a mismatch.

## Resume in this order

1. Recheck the checkout, radio state, source versions, app hashes, grants, SD Card selection and output. Preserve newer changes. Only update matching, approved devices for the specific tests. Keep all playback and controller checks over Bluetooth with internet unavailable by default.
2. Measure at least 100 distinct rows across later All songs and playlist pages and a second ordering. Count missing, wrong, ambiguous and correct images separately before repair, after repair and after restarting offline. Compare against unobstructed source rows. Determine whether fractional scrolling is available. Check the small per-search limits and eviction behavior before designing a larger preparation pass. Do not guess covers from duplicated titles.
3. Reproduce the real missing-lyrics case on both sources. Separate no matching source file, ambiguous match, wrong version, stale track and missing phone copy. Test an exact saved or shared document from beginning to end with the player asleep, pause, seek, resume and switch songs. Keep lookup on the phone opt-in. Consider explicit preparation before travel with a review of version matches. Never wake the player automatically to read Apple lyrics or extract private downloads.
4. On a Mac, use [personal iPhone installation](../iphone-without-app-store.md) and [Watch instructions](../apple-watch.md). Test the same song on a signed iPhone and Watch, direct Watch Music reading, immediate phone transfer, dim, disconnection and wrong-song rejection. Verify a changed state on wake with the existing [handoff runbook](../controller-handoff-runbook.md). Keep Apple controls and lyric evidence separate.
5. Retain the original Bluetooth accessory, unplugged 30-minute continuous sleep, walking/range/bag/battery/calls and strict cellular-off T01 gates. Earlier desk results, powered holds and interrupted trials keep their original scope.
