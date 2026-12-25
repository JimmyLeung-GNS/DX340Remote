# Windows PC handoff · 25 December 2026, 22:56 HKT

Development paused at the owner's request. The destination is a **Windows PC**. The branch is `codex/source-recovery-checkpoint` in [JimmyLeung-GNS/DX340Remote](https://github.com/JimmyLeung-GNS/DX340Remote). Parent of this checkpoint is `4bd117eb5de9826d76936b6e91067009b9eab65c`. Use the verified checkpoint from the handoff message. Preserve newer local and remote work.

The priority is to show Mango's actual timer and automatically follow each new song while Lyrics stays open on both Apple controllers. On the older iPhone the owner still saw the wrong time and had to tap **Open current lyrics**. These reports predate the new Companion install and both revised Apple clients. The owner explicitly ended volume testing.

## Last verified installation state

| Device | Result at the switch |
| --- | --- |
| DX340, Android 13 | **Installed and verified.** Companion 0.1.0 (1), APK SHA-256 `12f78fc3c5b3d60972f25e3d2eba2d0b155681f17a393cf234bc14cafddbe190`. Original signer matched, updated in place, pulled APK identical. No repeat install needed for this checkpoint. |
| Recover.Me, iPhone 15 Pro, iOS 27.4 | **Earlier release installed.** 0.2.0 (2) from `4bd117e`, Runner SHA-256 `e429675a96747804208a100e36e05536972b2fc5f022b66bb6528859d3667420`. Flutter App executable SHA-256 `8183304a4cec375fb4b94f56e067cce6b4974ac0ba0fa22958a2519686e9cef4`. The version label is reused. Verify the build receipt and app identity. |
| Series 8, watchOS 26.6.1 | **Watch build 6 installed.** 0.2.0 (6), app executable SHA-256 `e13d2d8191f1a95a6df20d748489d23c70224cf8da1c911be82be130530fc3bd`. Approval retained. Build 7 is in source only. |
| Music sources | Last checked Mango Player 4.1.37 (240) paused at 48,089 of 59,999 ms, item 21. Apple Music 7.1.0 (1635) paused at 30,737 ms. SD Card destination verified in Apple Music earlier. No download integrity or listening-quality claim. |

The DX340 showed **00:48 / 00:59**. The visible title, artist and album matched. The current LRC had 19 timed cues. A neighboring recording had 20, but actual queue order and the next automatic load remain unverified. Both source sessions, all eight bonds, five approvals, six preference files, runtime grants, accessibility and notification access, mount inventory and radio settings matched across the update. The iPhone reconnected. The owner was unplugging devices. Treat all identity, connection and timing observations as historical until rechecked.

## What passed and what remains open

* [Direct timer and track changes](2026-12-25-song-changes.md) records the previous-track position error, six transitions, one correct zero, ambiguous files, the 06:50 versus 09:54 example and the Companion update. **Passed** 61 source tests and nine host tests, debug APK assembly, lint with only 45 previous warnings, original signing identity and physical replacement. Legacy iPhone had no timer subscription. The new client path still requires end-to-end proof.
* [Watch builds 5 and 6](2026-12-25-watch-build-5.md) covers the directly loaded timed Mango lyrics, initial unsuccessful iPhone transfer, manual file selection, Watch timing adjustment, seven build 6 Swift tests and earlier wireless timeouts. The owner heard varying delay after adjustment. [Wrist-down evidence](2026-12-25-watch-wake-volume.md) is complete. **Do not repeat volume tests.**
* **Intermediate iPhone candidate only.** 132 focused Flutter tests and a signed Release build passed for the earlier local-choice and transfer-feedback changes. Runner SHA-256 `dbf7a66fbfc3ae3fa2c38a9d1ef9a266f42a964e46e72c4545e79f58c0ec01a3`. Never installed. Superseded by the timer and track-change code. Do not install this candidate.
* **Latest Apple changes unverified.** Swift syntax parsing passed for the ten relevant files. Eight Dart files passed formatting against the isolated, dependency-resolved phone tree. The final Flutter test command was stopped in the shared build queue before it started. No final analyzer, Swift test, signed phone build, signed Watch 7 build, Apple installation or physical acceptance of those changes. The private ADB server was closed and its listener verified gone. No App Store upload.
* **Historical open items.** Preserve the earlier [offline Apple artwork and Pixel checks](2026-12-25-device-switch.md) separately. A working local lyric file does not prove the Apple Music panel, private downloads or all concert takes work.

## Resume on Windows

1. Read [the continuation guide](../continue-with-another-ai.md), [Windows setup](../device-continuation.md), [Windows build notes](../windows-continuation.md), [status](../status.md) and the reports above. Check `git status -sb`, `git remote -v` and `git rev-parse HEAD` before fetching. Confirm the advertised branch and full handoff SHA. Protect uncommitted files and any newer commits. Discover the actual path and toolchain.
2. Check Flutter 3.41.4, JDK, Android SDK, Gradle wrapper and available ADB devices. In PowerShell from the checkout use the following scoped checks. Resolve the pinned dependencies from the lockfile first. Keep desktop focus and input free. These are next steps, not completed results for the new phone code.

```powershell
Push-Location phone
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded --name '^(?!.*[Vv]olume).*' test/lyric_reader_test.dart test/lyrics_test.dart test/playback_progress_test.dart
Pop-Location
```

3. Fix any actual failures. Verify the Flutter reader with synthetic metadata and local documents. The iPhone-specific bridge sends compact `mangoTime` events after opt-in. The legacy Android controller does not exercise that path. When a matching DX340 is available, use read-only ADB checks first. Do not send the diagnostic operation to an unknown or old build. On the verified debug Companion, `adb -s <serial> shell am broadcast -a org.dx340.remote.host.DEBUG_UI_PROBE -n org.dx340.remote.host/.DebugUiProbeReceiver --es operation MANGO_TIMER_STATUS` reports the subscription count and last read without waking Mango. Zero subscribers is expected until an updated Apple app is active.
4. If Android changes become necessary, run the focused suites listed in the [timer report](2026-12-25-song-changes.md). Verify an APK with `scripts/verify-android-signing.ps1` using `-Package org.dx340.remote.host`, the actual serial and candidate. Only use a verified matching signer for in-place installation. Never uninstall, clear data, reset permissions or pairings, replace Mango, change the Apple Music SD Card destination or touch concert FLAC backups. No credentials or signing files in Git or chat.
5. Review the Apple source and any GitHub check results for the exact SHA. Windows cannot verify Apple SDK compilation or install on the physical Apple devices. Reserve Apple signing and direct installs for an authorized Xcode host. The original approval is for Gamenoodlesoup Ltd on Recover.Me and the Series 8, direct testing only. No registration or App Store submission is requested.

## Finish on the Apple build host

Start from the same reviewed source, verify installed identities and profiles, and use [Mac continuation](../mac-continuation.md), [iPhone setup](../mac-iphone-quickstart.md) and [Watch setup](../apple-watch.md). Use the host's required build launcher. Focus Swift tests with `swift test --package-path apple --filter 'WatchLyricsTests|FramingTests.test(MangoTime|PlaybackAge|ExpiredFragments|LargeReply|PageAndControl|OtherMessages|TotalLifetime|FullLimit|SharedFixtures)' -j 2`. Rebuild the ordinary Flutter iOS Release from `lib/main.dart` and the native Watch build 7 and launcher. Verify all signatures and update in place. Retain both controllers' approvals.

1. Confirm the same paused track on all three devices. With Mango's full player visible and the Watch awake, leave both readers open across a natural change. If the last track is still selected, it has about 12 seconds left. Verify automatic old-line removal, matching new words and highlights without tapping **Open current lyrics**, including a following song after a miss. Check rapid skips and late replies. Never display a competing recording automatically.
2. Compare the live Mango number with the iPhone Player, its lyrics progress and the Watch player while playing, including after a transition and without pausing to correct it. Hide Mango. Verify the last confirmed second freezes and is labelled after three seconds, or a dash appears without a confirmed sample. Check recovery when visible. Lyrics alone may interpolate. Do not count cached metadata, a build or a sent packet as proof of an actual display.
3. Verify that a manual **Find in Music** choice is reused offline after restarting for that exact recording without overwriting existing saved lyrics. Open Lyrics for the same recording on the awake Watch, then use **Send to Apple Watch**. Verify the response beside Send and the Watch's **iPhone** title. Keep online lookup, Apple Music screen extraction and sending to the Watch explicit. Do not publish, change playback settings or test volume.
