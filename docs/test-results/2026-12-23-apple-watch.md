# Apple Watch direct development test

23 December 2026, Mac, Xcode 27.2 (27B52) with watchOS 27.2 SDK. The owner authorized a Gamenoodlesoup Ltd direct test on the identified Series 8. No archive, TestFlight upload or App Store submission.

## Build and signing

* **Verified device.** Xcode and CoreDevice identified one Apple Watch Series 8, Watch6,14, watchOS 26.6.1, arm64_32, with Developer Mode enabled. Xcode listed it as an eligible physical Watch destination over the local network. The Watch had no installed DX340 app in the pre-install inventory. The existing installed iPhone release did not have a bundled Watch app.
* **Verified compilation.** The shared native Bluetooth sources type-checked for arm64_32 and watchOS 10. The new [Watch project](../../apple/DXRemoteWatch.xcodeproj) builds the app and embeds a WidgetKit extension. The app uses the shared BLE protocol with foreground reconnection, independent approval and explicit handoff. No phone relay, internet service or artwork transfer is required.
* **First signing attempt failed.** A new Apple development profile included the Watch. The launcher resolved the current profile while Xcode's packaging step for the app referenced a missing profile file. No app installed on this attempt.
* **Verified Release build.** Rebuilt with the current local profile and no additional registration request. Xcode succeeded. The only logged warning was skipped App Intents metadata extraction because the target does not link that framework. The complication is a launcher.
* **Verified package.** Version 0.2.0 (2), arm64_32, minimum watchOS 10. Confirmed independent operation keys, iPhone companion identifier, Bluetooth purpose string, Watch app icon catalog and WidgetKit extension type. Both signatures passed strict verification, with matching team, application identifiers, development certificate and device coverage. The profile expires 23 December 2027. The signing certificate's earlier expiry is 28 July 2027. Recheck signing before that date.

| Executable | SHA-256 |
| --- | --- |
| DXRemoteWatch | `18708dd51ac9cc86a97d1725729351dd2f6cc5bdcd2f25059bd0eec5403ea24e` |
| DXWatchLauncher | `42862817fb94d509b0a352c992199278ff7c648ca1506fe4f86912baf948365c` |

## Hardware checks

The setup guide is [DX340 Remote on Apple Watch](../apple-watch.md). Initial Bluetooth baseline on the player included seven OS bonds, four approved Companion controllers and wired level 35. The Apple Music session was paused at 0 ms, Mango at 118,287 ms after the latest Companion update. The signed Companion and preservation results are [recorded separately](2026-12-23-iphone-volume-apple-lyrics.md#second-layout-after-a-song-change).

* **Verified wireless installation and launch, 19:20 HKT.** Initial connection checks intermittently timed out and the first transfer failed with a CoreDevice networking error (L2CAP). After the Watch became available again, a targeted application query confirmed no existing DX340 app and the direct install succeeded. Verified the expected Watch bundle identifier in the install receipt, then version 0.2.0 (2) in a fresh app listing. The launch receipt matched the selected Series 8 and the running executable matched the returned process ID. No cable to the Watch or re-pairing with the Mac was used.
* **Evidence limit.** A later attempt to acquire a screenshot lost the Mac’s wireless link before capture. Installing and launching establish neither Watch-to-player authorization nor playback control. No Watch simulator was used.

## First approval at the device switch

**Blocked, 19:43–19:45 HKT.** The owner reported being stuck at pairing or approval. A later process inventory still showed the launched app on the Series 8. Companion showed an approved iPhone as the active controller. The service history since the update showed no new pairing window or Watch request. The seven prior Bluetooth bonds remained and the OS listed one additional bond of unknown identity. Companion still had four approved controllers. There is no evidence that the extra bond was the Watch or that Companion granted it control.

**Next check.** Companion was brought to the foreground before the owner unplugged the devices. `HostService.openPairing()` will not open a window while an approved controller is active. Recheck which controller is connected. Use **Setup → Disconnect** on the iPhone, wait for the link to release, then follow [first connection](../apple-watch.md#first-connection). Keep existing approvals and OS bonds. If pairing stalls, distinguish the 60-second window, OS bond, pending request, local approval and current state readback. Do not assume the earlier iPhone connection is the only possible cause.

**Not tested.** No Watch-issued playback or volume command was verified. Check fresh song and volume readback before controls, then test deliberate adjustments, controller handoff, complication launch, always-on display, wrist-down recovery, sustained use, range and battery. The 20-command and 30-minute checks remain open.

## Command record

* **Passed.** The shared Watch sources passed `xcrun --sdk watchos swiftc` with the watchOS SDK, `-target arm64_32-apple-watchos10.0 -swift-version 5 -typecheck`. The signed build used `xcodebuild -project apple/DXRemoteWatch.xcodeproj -scheme DXRemoteWatch -configuration Release -sdk watchos` with the approved physical destination, automatic development signing and `ONLY_ACTIVE_ARCH=YES`. Checked signatures with `codesign`. Confirmed installation, app inventory, launch and running processes with `xcrun devicectl device`.
* **Cancelled before execution.** The local `swift test --package-path apple` job was waiting for the shared build slot when the owner stopped. The ten new Watch controls tests have no local run result. PowerShell syntax for `scripts/test-swift-protocol.ps1` passed. Its Windows execution and an iOS rebuild after the shared Bluetooth changes remain untested.
* **Stopped.** The temporary ADB bridge was closed and its listener was gone. No Watch or iPhone simulator was started for these checks. The owner requested a device-switch checkpoint. No further install or device test was attempted.
