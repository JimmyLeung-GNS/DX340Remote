# DX340 Remote on Apple Watch

You can keep wearing the Watch. The Mac installs a development build wirelessly. Once the app is installed, it talks to the DX340 over Bluetooth. The Watch and iPhone are separate controllers, and music stays in the selected app on the player.

## If you already approved this Watch

Open **DX340 Remote** on your Watch. Leave Bluetooth and Companion running on the DX340. With the shared-control Companion, leave your approved phone connected. The Watch joins it directly. Companion shows the number of connected remotes. Use **Reconnect** on the Watch after a deliberate **Disconnect**.

For the Series 8 tested on 24 December, first approval is complete. A later **Connecting…** message means the app is opening a Bluetooth connection. You do not need **Set up a new phone** each time you raise your wrist.

## First connection

1. Open **DX340 Remote** on the Watch and allow Bluetooth if prompted. Leave the Watch on this screen.
2. For first approval only, disconnect all active remotes. On a phone use **Setup → Disconnect**. On a Watch use **Disconnect**. This keeps their approvals. Do not forget the device or revoke access.
3. In **Companion** on the DX340, choose **Set up a new phone**. Companion uses the same button for a Watch. The pairing window lasts 60 seconds. On a player with no previous approvals, use **Set up first phone**.
4. On the Watch, tap **Connect** and choose your DX340 if a list appears. Confirm only matching Bluetooth codes. If necessary, open the pairing notification on the player.
5. Check **Phone request** in Companion and tap **Approve** for the Watch. Wait for the current track, music app and level. If the window closes, reopen it and retry. A Bluetooth bond alone does not grant control.

If the Watch says **Approve on DX340** but there is no request, check the top of Companion.

| On the DX340 | Next step |
| --- | --- |
| **Remote connected**, a remote count, or **Phone connected** before first setup | Disconnect active remotes. Wait for **Ready to connect**. Skip this step for an approved Watch. |
| **Ready to connect** without a countdown | Cancel the old Watch attempt. With the Watch awake, start **Set up a new phone** on the DX340 and immediately tap **Connect** on the Watch. |
| **Ready to pair** with a countdown | Select the player on the Watch if a list appears. Check for a system Bluetooth prompt on both devices. An existing bond can skip the code prompt. |
| **Phone request** | Confirm it is your Watch and approve it on the player. The Watch checks for approval automatically. |

Keep existing pairings and approvals. The [physical trial](test-results/2026-12-24-watch-pairing.md) distinguishes first approval from waking an already paired Watch.

## Use the remote

* **First check** — Compare the song title and elapsed time with Mango. Leave the output level unchanged.
* **Volume** — Tap the level between **−** and **+**, choose a value on the slider, then tap **Set**. Large increases above five steps require confirmation. Closing the editor drops the proposal. A locally limited output allows only checked one-step adjustments. If the player reports a read-only level, check the output in Companion.
* **Playback** — Use the middle button to play or pause. Previous and next depend on the selected music app. A paused Mango neighbor can start playing. Mango may ask you to restart a stopped track. Use the phone to change music apps and browse the library. Build 4 also needs the phone to read lyrics.
* **Return to the app** — Starting with build 3, the Watch asks watchOS to keep the approved Bluetooth link while the screen sleeps. Build 4 also asks the updated Companion to pause Watch updates until you return. The Watch then checks the current track and level. When only progress has advanced, a short reply is enough. The controls stay dimmed until the player replies. If necessary, tap **Refresh**. If the link dropped or the app was closed, reconnecting can still take a few seconds. Build 2 released its link every time it entered the background.
* **Share control** — Connect your approved phone and Watch in either order. They share one track, output and level. Wait for a change to appear before sending the next one. If you see **Use This Watch**, the older Companion requires a handoff. You can keep both saved approvals.
* **Watch face** — Edit a compatible Watch face, choose a circular, rectangular or inline complication slot and select **DX340 Remote**. It opens the app. It does not show a cached track or issue a command.

## Read lyrics on Watch build 5 and later

Use the updated Companion and keep the Watch connected to the DX340. The [Series 8 test](test-results/2026-12-25-watch-build-5.md) uses the signed build 5. Older Companion versions can show the track without providing a Lyrics button.

1. With a song playing or paused, open **Lyrics** on the Watch. If the player offers a matching file in shared Music, the Watch requests it directly over Bluetooth. **Try Music again** repeats this read on demand.
2. To send a version from your iPhone, open **Player → Lyrics** for the same song. If there are several performances, use **Find in Music** to pick the right one. Keep Lyrics open on the Watch and tap **Lyrics options → Send to Apple Watch** on the iPhone. Both remotes must be approved, awake and connected to the same player. The updated iPhone shows the reply under the action. **Lyrics opened on your Watch** means the Watch accepted the version. See [how the iPhone remembers a local choice](connection-guide.md).
3. Timed lines follow playback. Tap **Following** to pause automatic scrolling, scroll to read ahead and tap **Follow** to return. Plain text scrolls manually. The Watch does not keep a copy for later. On builds 5 and 6, reopen Lyrics after a track change. On builds 5 through 9, reopen it after the Watch dims. On all builds, reopen it after **Disconnect**. A failed transfer is never queued.

**No matching LRC in Music** means the Watch could not open a complete matching file. A track can have lyrics inside Apple Music without a separate LRC in shared Music. Temporary Apple Music screen excerpts cannot be sent to the Watch. For Mango, keep the matching `.lrc` beside the FLAC or WAV with the same base name. The updated Companion can check the recording's tags when a concert folder and album name differ. If the match remains ambiguous, choose a version on the iPhone.

**Music check timed out** means the search ran out of time. Tap **Try Music again**. The player can stay asleep. If both remotes ask for the same song together, the updated Companion checks Music once and replies to each remote. Each phone's saved choice remains private until you send it.

### Follow the next song and return after a wrist dim

Use **build 11 on the Watch** with **build 13 on the iPhone**. The release label is at the bottom of the Watch main screen and in **Setup → Connection help** on the phone. [Check the installed releases on Mac](mac-iphone-quickstart.md#check-the-installed-builds-first) before diagnosing an older copy.

Leave **Lyrics** open with the Watch awake. When a new track starts in the same player session, the previous lines clear. Companion checks for a matching file in the shared Music folder. The Watch starts following that file automatically. If the new track has only an iPhone copy, use **Send to Apple Watch** again for that song. Changing music apps ends the open reader.

**When you lower your wrist on build 10 or later**, the Watch hides the words. Raise your wrist while the app is still open. **Checking player…** means the Watch is waiting for a fresh reply. If the same saved connection is still active, Lyrics checks shared Music for the current recording. Reopen Lyrics if the app went into the background or the link dropped while the display was dim. To use a phone-only version, send it again after verifying the song.

**If the signal drops while reading on build 9 or later**, keep the Watch awake. The words and clock disappear. **Reconnecting…** gives the saved connection up to 30 seconds to return. After the Watch verifies the same player and music app, it checks the current song in Music again. If you were using an iPhone choice, send it again after checking the title on both screens. Builds 8 and earlier require reopening Lyrics after any disconnect. See the [remaining physical checks](test-results/2026-12-27-slow-lyrics.md#physical-apple-checks).

While the new title and recording details arrive, **Checking player…** keeps the old words off screen. On build 8, the file can arrive before timing. When the first clock for that exact file arrives, the reader keeps the file and can accept the matching iPhone copy. If you already sent a version from iPhone for this song, a delayed Music file should leave that choice in place. The Watch only holds it for this open reader. These changes still need [physical verification](test-results/2026-12-26-file-before-clock.md#physical-apple-checks).

From Watch build 11 a slow local file can finish for up to 45 seconds if data keeps arriving for the same song. Refreshing the same playback sample keeps the lyric timing correction. A fresh reading is still required to remove **Last**.

Beside **Playing**, the Watch shows the second it last read from Mango. Keep the DX340 unlocked on Mango’s full player to see it update. **Last 06:50** means the Watch has gone three seconds without a fresh reading. A dash means it has no confirmed time for this track. The app leaves the player asleep if you turn off its display. **Paused** uses the position reported when playback stopped. An **≈** marks an estimate for another music app.

If Mango repeatedly reports the end of the track while the display sleeps, the reader keeps the timing correction it already received for that recording. This helps the lyrics keep moving. The **Last** reading stays frozen until Mango's visible timer is available again.

The words can move between readings. A large disagreement with Mango resets their timing automatically. **Earlier** and **Later** adjust only the words.

### Timing on Watch build 6

The title shows **Lyrics** for a direct copy and **iPhone** after a phone transfer. On a timed song, tap the **timer** beside **Following**. Tap **Earlier** if you hear the words first, or **Later** if you see them first. Each tap moves the words by a quarter second. Tap the time to reset it or the checkmark to return. Adjusting the words never seeks or changes playback.

The Watch remembers up to 64 adjustments for identified recordings. A different player, source, album, track length or set of timestamps starts with its own timing. If the player does not identify the recording completely, an adjustment lasts for this view only. The Watch stores a number and a fingerprint, without the words or file path.

## Developer setup on Mac

Keep Bluetooth on and the unlocked Watch near the Mac. For wireless deployment, use a network on which Xcode can reach the Watch, and check the Watch in [Xcode Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub/). Enable Developer Mode and accept trust prompts only for the intended development Mac. If Xcode temporarily loses the Watch, raise your wrist, unlock it and recheck Device Hub. Do not unpair the Watch.

Open [DXRemoteWatch.xcodeproj](../apple/DXRemoteWatch.xcodeproj) and choose the **DXRemoteWatch** scheme and your physical Watch. Minimum watchOS is 10. The project uses SwiftUI, Core Bluetooth, the shared v1 protocol and a WidgetKit launcher. It builds separately from Flutter. The Watch target has [independent operation](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps) enabled.

Both targets use automatic signing. Set the same approved team for the app and launcher. `DX340_APP_ID` is the iPhone bundle identifier. Its default is `org.dx340.remote.ios`. The Watch app adds `.watchkitapp`, and the extension adds `.launcher` to the Watch identifier. Use a development build for the intended device. Registration with an Apple team requires the owner's authorization. Direct testing needs no App Store upload.

The Watch app's Info.plist includes `bluetooth-central` in `UIBackgroundModes`. The launcher has no background mode. [Apple's background Bluetooth guidance](https://developer.apple.com/documentation/watchkit/using-background-tasks) describes suspension and system limits. Keep discovery and new pairing in the foreground. Do not add a keepalive timer or a playback-position subscription. Check the DX340 for a continuous approved connection across a wrist raise and verify a new state read before testing controls. A new authorization after a disconnect measures recovery separately.

For local checks from the repository root on this Mac, run each step separately.

```sh
heavy="${CODEX_HOME:-$HOME/.codex}/tools/heavy-job/run"
"$heavy" swift test --package-path apple --scratch-path work/watch-tests -j 2
"$heavy" xcodebuild -project apple/DXRemoteWatch.xcodeproj -scheme DXRemoteWatch \
  -configuration Release -destination 'generic/platform=watchOS' \
  -derivedDataPath work/watch-unsigned -jobs 2 CODE_SIGNING_ALLOWED=NO build
python3 scripts/mac-iphone-tests.py watch-package \
  --app work/watch-unsigned/Build/Products/Release-watchos/DXRemoteWatch.app
```

These checks exercise the Swift models and build the Watch package. Physical testing still needs signed binaries and an approved DX340. Keep device IDs, signing profiles and logs outside Git. See [implementation status](status.md) for the latest evidence.
