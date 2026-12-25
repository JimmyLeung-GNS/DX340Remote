# Watch build 5 on the Series 8

25 December 2026, Hong Kong time. The owner requested a direct Watch update, a repeat of the [build 4 volume test](2026-12-25-watch-wake-volume.md) and both lyric paths. The owner also approved updates to Companion and Recover.Me for this test. Source [4bd117e](https://github.com/JimmyLeung-GNS/DX340Remote/commit/4bd117eb5de9826d76936b6e91067009b9eab65c) adds the reader and the iPhone sender.

## Installation and initial conditions

* **Verified on Apple Watch Series 8, watchOS 26.6.1.** Built the Release app and launcher for the physical Watch with Xcode. Verified the existing team, certificates, identifiers, device coverage, entitlements and Watch-to-iPhone bundle relationship. A direct wireless install replaced 0.2.0 (4) with 0.2.0 (5). The device reported build 5, launched the new process and retained the same saved player and automatic reconnect preference. The signed main executable has SHA-256 `a49b7fba35664f7fc1b7b5f4752ab7df2f68cd072539ecf3414a5a1e80ffa705`.
* **Verified on DX340, Android 13.** The prior Companion 0.1.0 (1) APK matched `866ffd2d…` and the original signing certificate. The transferred signing kit matched the installed certificate. Apple Music 7.1.0 (1635) was paused at 30,737 ms and Mango Player 4.1.37 (240) at 118,287 ms. The wired output was 35. The Apple Music Downloads picker showed SD Card selected and Device Storage unselected. Returned to the same Library playlist. This check does not establish the integrity of each download.
* **Verified on Recover.Me, iPhone 15 Pro, iOS 27.4.** Before updating, matched the installed app location to the earlier 0.2.0 (2) installation receipt, checked the saved approval and verified both existing profiles. The app's local lyric document directory was empty.

## What the two lyric paths test

Direct reading requires a matching complete LRC in shared Music on the DX340. The Watch asks Companion for it over Bluetooth, using the identifier for the current recording. The second path uses the iPhone's **Send to Apple Watch** action while the same recording is active on both remotes. The phone waits for a Watch acknowledgment. The Watch does not queue a transfer or retain a document for later viewing. Temporary Apple Music panel excerpts on the phone are ineligible. See [Watch controls and lyrics](../apple-watch.md#read-lyrics-on-watch-build-5).

## Checkpoint Companion

**Installed and verified.** The Mac build used the Gradle 8.14 wrapper distribution with `:core-protocol:test :host-app:testDebugUnitTest :source-adapters:testDebugUnitTest :host-app:assembleDebug :source-adapters:lintDebug :host-app:lintDebug :core-ble:lintDebug`. All 731 tests in these three suites passed, with 45 lint warnings and no errors. The output contained the new Watch lyric negotiation and had no internet permission. Compared the signed payload to the tested APK, installed the update with `adb install -r` and pulled the installed package back for signature and byte checks. SHA-256 was `b0c518cec75a6edb474e98526fa6e17bfdc859ebcfc69066e1930e2e404b936d`.

Companion resumed advertising and the iPhone reconnected using its existing approval. All five controller approvals, eight Bluetooth bonds, observed preferences, listener, two accessibility services and three checked Android grants matched the pre-install state. Neither music session moved during the installation.

**Watch return.** On build 5 and this Companion, the owner confirmed an automatic update from 35 to 34. At 18:59:19 the iPhone and player recorded 34. The dimmed Watch still held 35. Companion logged a full read at 18:59:40 and the Watch recorded 34 at 18:59:44. The owner also reported seeing 35 automatically on the next wake and asked to stop volume testing. The return is owner-reported only. Do not resume volume testing without a new request.

## Lyrics on the original checkpoint

* **Apple Music.** The Watch, iPhone and DX340 agreed on the paused recording, position, output and both lyric identifiers. The owner saw **No matching LRC in Music**. This reports a miss for the shared file. It says nothing about availability in the Apple Music panel.
* **Mango Player.** On the first source switch the sleeping Watch still held Apple Music. The DX340 recorded a full Watch read at 18:51:40. The Watch then matched Mango, paused at 129,419 ms, with both lyric identifiers equal to the player's. The owner reopened Lyrics for that recording and still saw **No matching LRC in Music**. This second miss was reproduced on the correct song.
* **Cause.** One exact artist folder, zero exact or dated album folders. The earlier [successful Mango read](2026-12-25-offline-fix.md#physical-lyrics-checks) used a previously saved phone copy. The fresh iPhone had no such copy. An inventory of this artist in shared Music found 23 subdirectories, 558 listed audio and directory entries, and 15 same-title recordings with their own LRCs. Read-only comparisons of the public file headers found just one matching FLAC with all three exact tags and a duration within one millisecond. The next closest file differed by 4,372 ms. The matching LRC was 3,733 bytes with 75 distinct timed cues, 61 containing text. No media file was added or edited.

## iPhone sender

**Installed and verified.** A clean isolated checkout of the same revision used Flutter 3.41.4 with the locked dependencies, the normal `lib/main.dart` entry point and a signed Xcode Release build for iPhone. Verified the Runner and LyricsLive signatures, matching original certificates, device profiles, team, app IDs and extension. The new app retained the 0.2.0 (2) version label. The signed Runner contains WatchLyricSender and WatchConnectivity. The compiled Flutter application contains the transfer action and its success message. Runner SHA-256 was `e429675a96747804208a100e36e05536972b2fc5f022b66bb6528859d3667420` and the Flutter app executable SHA-256 was `8183304a4cec375fb4b94f56e067cce6b4974ac0ba0fa22958a2519686e9cef4`.

The direct installation on Recover.Me changed the app location and the new process launched from there. The saved player, automatic reconnect setting and initial lyric directory inventory matched. Rechecked Watch build 5 and its approval after the iPhone update. No App Store upload or new team registration was needed.

**Manual recording choice passed.** On the new iPhone build, the owner opened **Find in Music**, selected the first matching FLAC version and saw timed lyrics. During the requested transfer the player recorded two distinct approved links. The Watch and phone each matched the player's recording identifiers and reported advancing playback. This test used the checkpoint Companion, before automatic tag matching.

**Initial iPhone transfer failed in use.** The owner saw no change on either screen after tapping **Send to Apple Watch**. No result was visible beside the action. Build 5 did not expose which part of the exchange failed. The original phone put feedback after all the other options, and a manually chosen file was still temporary without a second Save tap. A later directory check confirmed zero saved documents.

## Companion update for Mango

**Passed on the player and the Series 8.** Rebuilt with the new Mango tag check. The focused Gradle run used `:source-adapters:testDebugUnitTest` with `MusicLyricsTest`, `MusicLyricVersionsTest`, `MusicCatalogTest` and `MangoLyricMatchTest`, followed by the same APK and three lint tasks. All 44 tests passed. Lint reported the same 45 warnings, none on changed lines. The code uses a read-only descriptor from the existing Music folder grant and [Android's metadata reader](https://developer.android.com/reference/android/media/MediaMetadataRetriever). A partial scan, a missing required tag on a possible match, or two possible recordings ends the lookup without guessing.

Checked the signing certificate against the installed APK and project identity again. At 19:48 the signed update replaced Companion in place. The APK retrieved from the device matched SHA-256 `69f58f367c4baed20d237f6a0ba34f3cf9464d31466f44f86049d7032719cdfa`. Both sessions stayed paused at the same positions. All watched preferences, permissions, controller approvals and bonds matched the immediate pre-update snapshot. The update did not write to the shared music library.

The Watch and DX340 reported Mango at 317,860 ms on the same recording. Opening **Lyrics** directly on Watch build 5 now showed **Following** and the lyrics without an iPhone selection. The owner heard the words change late. Build 5 checked every 500 ms. This establishes one source of display delay but does not measure the vocal timing in the file or headphone output.

**Next recording.** Across a natural song change the Mango MediaSession still reported the earlier position of 381,008 ms while the new recording had a duration of 326,000 ms. The player estimate was pinned at the end. After pausing, both clients and Companion agreed on the new identity and 69,554 ms. A read-only check found one fully matching FLAC among four candidates. Its LRC had 52 timestamps and 44 non-empty lines, with seven in the next 30 seconds. This observation alone does not establish the duration of any clock error during playback.

## Build 6 on the same Watch

The owner approved a follow-up build for timing. The reader now schedules each change from the latest playback sample and the next line or rest. A fresh sample, another document or a timing change recalculates the schedule. It never estimates a line at or beyond the reported end. The implementation uses a [view-bound SwiftUI task](https://developer.apple.com/documentation/swiftui/view/task(id:name:priority:file:line:_:)) and [cancellable sleep](https://developer.apple.com/documentation/swift/task/sleep(for:tolerance:clock:)). The active line changes independently of scroll animation. Reduce Motion disables the animated scroll.

**Local tests passed.** `swift test --package-path apple --filter WatchLyricsTests -j 2` with a separate scratch directory ran seven cases. These cover timing at short intervals, late wakeups, fractional speed, pauses, seeking, rests, transfer validation and the scope and reset of a saved adjustment. The adjustment is a number in 250 ms steps. The app stores up to 64 choices by fingerprint of player, recording and timestamps. It stores no lyric text on the Watch.

**Verified on the Series 8.** Xcode built the Release app and launcher for arm64_32 using the existing profiles. The app executable SHA-256 is `e13d2d8191f1a95a6df20d748489d23c70224cf8da1c911be82be130530fc3bd`. Verified both signatures, device coverage, original certificates and entitlements. Early wireless connections timed out before any install. Xcode regained the connection and installed 0.2.0 (6) over (5) at 21:37 HKT. A fresh inventory, process launch and preferences check confirmed build 6, the same approved player and automatic reconnection. No new registration or pairing was required.
