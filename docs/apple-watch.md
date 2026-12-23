# DX340 Remote on Apple Watch

You can keep wearing the Watch. The Mac installs a development build wirelessly. Once the app is installed, it talks to the DX340 over Bluetooth. The Watch and iPhone are separate controllers, and music stays in the selected app on the player.

## First connection

1. Open **DX340 Remote** on the Watch and allow Bluetooth if prompted. Leave the Watch on this screen.
2. If the iPhone or another phone controls the player, choose **Setup → Disconnect** on that phone. This keeps its existing approval. Do not forget the device or revoke access.
3. In **Companion** on the DX340, choose **Set up a new phone**. Companion uses the same button for a Watch. The pairing window lasts 60 seconds. On a player with no previous approvals, use **Set up first phone**.
4. On the Watch, tap **Connect** and choose your DX340 if a list appears. Confirm only matching Bluetooth codes. If necessary, open the pairing notification on the player.
5. Check **Phone request** in Companion and tap **Approve** for the Watch. Wait for the current track, music app and level. If the window closes, reopen it and retry. A Bluetooth bond alone does not grant control.

## Use the remote

* **First test** — With playback paused and a level above the minimum, tap **−** once. Wait for the DX340 and Watch to show one step lower. Tap **+** once to return to the original number. A button press alone is insufficient evidence. Check the actual player level.
* **Volume** — Tap the level between **−** and **+**, choose a value on the slider, then tap **Set**. Large increases above five steps require confirmation. Closing the editor drops the proposal. A locally limited output allows only checked one-step adjustments. If the player reports a read-only level, check the output in Companion.
* **Playback** — Use the middle button to play or pause. Previous and next depend on the selected music app. A paused Mango neighbor can start playing. Mango may ask you to restart a stopped track. Select a different music app, browse a library or open lyrics on the phone.
* **Return to the app** — A last known track is a cached label. The Watch asks for current state before enabling controls. Choose **Refresh** if the player changed. The app releases the connection when it enters the background and attempts to return to the approved player on reopen. **Disconnect** or **Cancel** stops automatic reconnection until you reconnect.
* **Switch controllers** — If another approved device has control, choose **Use This Watch** to request a handoff. If the second connection cannot open, disconnect the current controller first. Use **Setup** on the phone to switch back. There is no need to repeat pairing for a saved, approved controller.
* **Watch face** — Edit a compatible Watch face, choose a circular, rectangular or inline complication slot and select **DX340 Remote**. It opens the app. It does not show a cached track or issue a command.

## Developer setup on Mac

Keep Bluetooth on and the unlocked Watch near the Mac. For wireless deployment, use a network on which Xcode can reach the Watch, and check the Watch in [Xcode Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub/). Enable Developer Mode and accept trust prompts only for the intended development Mac. If Xcode temporarily loses the Watch, raise your wrist, unlock it and recheck Device Hub. Do not unpair the Watch.

Open [DXRemoteWatch.xcodeproj](../apple/DXRemoteWatch.xcodeproj) and choose the **DXRemoteWatch** scheme and your physical Watch. Minimum watchOS is 10. The project uses SwiftUI, Core Bluetooth, the shared v1 protocol and a WidgetKit launcher. It builds separately from Flutter. The Watch target has [independent operation](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps) enabled.

Both targets use automatic signing. Set the same approved team for the app and launcher. `DX340_APP_ID` is the iPhone bundle identifier. Its default is `org.dx340.remote.ios`. The Watch app adds `.watchkitapp`, and the extension adds `.launcher` to the Watch identifier. Use a development build for the intended device. Registration with an Apple team requires the owner's authorization. Direct testing needs no App Store upload.

For local checks from the repository root on this Mac, run each step separately.

```sh
heavy="${CODEX_HOME:-$HOME/.codex}/tools/heavy-job/run"
"$heavy" swift test --package-path apple --scratch-path work/watch-tests -j 2
"$heavy" xcodebuild -project apple/DXRemoteWatch.xcodeproj -scheme DXRemoteWatch \
  -configuration Release -destination 'generic/platform=watchOS' \
  -derivedDataPath work/watch-unsigned -jobs 2 CODE_SIGNING_ALLOWED=NO build
```

These checks exercise the Swift models and build the Watch package. Physical testing still needs signed binaries and an approved DX340. Keep device IDs, signing profiles and logs outside Git. See [implementation status](status.md) for the latest evidence.
