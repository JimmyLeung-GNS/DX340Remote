# DX340 player volume on iPhone

The owner tried a two-endpoint range and chose a regular volume slider with one-step − and + buttons. The default control uses the DX340's media volume. Connecting reads the current value. Optional limits remain available separately on the player.

## Starting point and first installation

- **Verified** on the DX340 running Android 13, API 33, with Mango Player 4.1.37 (240) and Apple Music 7.1.0 (1635). The existing Companion 128 APK matched the recorded SHA-256 digest `77e08be402a4619955d0b7f0fff5a40b6b07e63085095c501716d3ce4472eb98`. Its signer matched the supplied offline Android signing identity. The local Mac debug signer differed.
- **Verified** on the shared Flutter app from `20e57be` installed directly on an iPhone 15 Pro. The original release and its Live Lyrics extension were signed for the phone. The app retained its saved DX340. No App Store Connect upload was made.
- **Verified for the intermediate build only**. All 505 Android unit tests passed. An in-place update at 10:05 UTC matched the signed APK on readback (`7fe92813a96d5749dce31a1a084a8856a16cf6128dd5e0ffe20e330abb01010b`). The two paused media sessions, wired level 36, controller and source preference digests, grants and storage mount snapshot were unchanged.
- **Superseded**. At 10:09 UTC, the phone reported Mango playback at 36, followed by a wheel-selected range of 30–36 and a current level of 30. The iPhone screen showed those endpoints. This established the range display only. The owner requested the normal player scale before testing a remote change in that range.

## Checkpoint for the device switch at 19:44 HKT

Development paused at the owner's request. The checkpoint on `codex/source-recovery-checkpoint` is based on `20e57be672f43c900c3547639eb4c567ca7e0a59`. All times below are UTC.

| Component | Observed result |
| --- | --- |
| DX340 Companion | **Verified installed** at 11:40. Android 13, `org.dx340.remote.host`, version 0.1.0 (1). In-place update. The installed APK was pulled back and compared byte for byte by SHA-256. |
| iPhone 15 Pro, iOS 27.4 | **Verified previous build**. DX340 Remote 0.2.0 (2), `org.dx340.remote.ios`, from the parent commit. The release and Live Lyrics extension used the existing development team. The Mac recorded an installation and launch and the same saved player. Earlier play/pause observations showed 13,025 ms of position advance on the phone. |
| Shared phone slider | **Source only at the switch**. The pinned Flutter 3.41.4 checkout contained the new widget, adapter and tests. The Mac's `flutter test --no-pub --reporter expanded --concurrency=2` was stopped while queued at the owner's request. No test started in that run. The slider build was neither signed nor installed on either phone platform. |
| Bluetooth connection | **Verified**. The new service restored advertising, encrypted subscription and an approved controller connection. The phone received fresh metadata while paused at 11:40:57. It showed the same saved DX340, Mango at 79,253 ms, level 30, limits 0 and 100, adjustment capability, a level token and an output revision, with no temporary range. |
| Remote volume changes | **Not tested physically**. No phone volume command was issued. Android audio history showed no Companion writes during installation, reconnection or opening the new volume screen. Headphone loudness, audio quality and changes on Apple Music remain unverified. |

### Reproducible build and preservation checks

On the Mac, Gradle 8.14 with JDK 21 ran `:host-app:assembleDebug :host-app:testDebugUnitTest :source-adapters:testDebugUnitTest :host-app:lintDebug` in `android/`. All 223 host and 289 source tests passed, including seven new level tests. None were skipped. Lint reported zero errors and the same 42 warnings as the intermediate build, with none in the changed files. The APK contained no test fixture or Internet permission.

| SHA-256 record | Value |
| --- | --- |
| Public Android signing certificate, checked against the live APK before each install | `24f48aa3566dcf7b65774ee12585191a8a0df9eeff9cc49e9e72c22bacca6e8d` |
| Mac debug APK before re-signing, unsuitable for installation | `102c2a42d1aa9af8f4581f09214c3af5266e52b3b92be92bd3a3bed15b14b3d0` |
| Installed Companion, matching the tested payload after signing | `0487c979d79116f17a78843e9512cd9db08fdc86db42aabf33a028ef3abe58c9` |
| Pre-slider iPhone release contents, Mac build receipt | `efbe8ae187c596e22c13ae61eebf0be31f7412c7ae800dfb63845f8459afe493` |

**Verified before and after** the final `adb install -r`. The original signer, application identity, four approved controllers, seven Bluetooth bond records, six scoped preference hashes, notification listener, two accessibility services, permission records, storage mount digest and music app installation records were unchanged. Both sessions stayed paused at 79,253 ms in Mango and 15,601 ms in Apple Music. The wired media level stayed at 30. The new Companion screen showed **Ready for phone control** and optional limits.

**Verified through Apple Music**. Settings → Downloads still selected **SD Card** at 11:43. Returned to Downloaded and then Companion. Both session positions and the output were unchanged at the last check. No downloads, settings or concert FLAC backups were edited. Individual downloads and backups were not audited. No signing material, raw logs, private media or device identifiers are included in Git.

### GitHub handoff checks

**Passed on the final application source** `07e798a861691896ead6f5ea2e82cabc2ffee8a9`. [Run 51051514851](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51051514851) used Flutter 3.41.4 and Xcode 26.6. Analysis reported no issues. All 1,279 tests passed, including the 25 cases in `device_volume_test.dart`. The workflow built and launched the shared interface in the simulator and verified an unsigned arm64 iPhoneOS release from `lib/main.dart` with the Live Lyrics extension. Its report explicitly marks physical hardware untested. The subsequent documentation checkpoint leaves the tested source unchanged.

The [first push](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51049779420) stopped at Flutter analysis. It required braces on two early returns in `player_volume.dart`. The follow-up added those braces with no change to the checks or the installed Companion.

The [next run](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51050382184) passed analysis. Twelve widget checks failed across iOS and Android. Fast drags could move beyond the thumb before Flutter recognized the gesture. The slider now uses relative movement across its track and still ignores taps. The large-text checks now scroll to construct the offscreen row before inspecting it. Both fixes concern the phone checkout only.

## Next check on the phone

The DX340 reported a minimum of 0, maximum of 100 and wired level 30. Each slider release carries the expected current number and an identifier for the current output and session. A change of more than five steps upward needs separate confirmation. An unexpected result must never cause a second automatic write.

The request schema passed three allowed and nineteen rejected payloads, including mixed legacy and direct requests, invalid number types and missing output or session fields.

The physical check compares a fresh iPhone state with the DX340 media stream on the same output. Record the original value, first connection, a one-step decrease, a return to the initial value and a downward drag. A number on the display cannot establish headphone loudness or audio quality.

1. Check the checkout, working tree and current branch on the next host. Use the exact outgoing checkpoint or preserve any newer work. Compare application sources with the verified revision above.
2. Use Flutter 3.41.4 in `phone/`. Run `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub` and `flutter test --no-pub`, including `test/device_volume_test.dart`. Follow the host's build queue rules. Resolve any reported failures before a physical update.
3. On a Mac, use the ordinary shared Flutter Release target `lib/main.dart` with its Live Lyrics extension. Verify the existing team's local provisioning covers the owner's phone. Install in place on that phone only. No App Store Connect record, upload, new registration or pairing is needed for the recorded setup.
4. Confirm the current player APK and signer. Leave the already updated Companion in place when it still matches. While paused, compare the phone's starting number to the DX340. Tap − once, wait for readback, tap + once to restore the starting number, then drag slightly lower. Check actual stream levels and the Companion caller in system audio history. Check that a wheel change updates the phone and that reconnecting does not change the volume. Do not overwrite a changed output or automatically retry a failed command.
