# DX340 Remote · continue with another AI

20 December 2026, Hong Kong time. This is the current project handoff. Earlier dated pauses and device instructions in the history belong to earlier builds. No test is waiting for a user reply.

## Prompt for a coding assistant with terminal access

```text
Continue DX340 Bluetooth Remote from https://github.com/JimmyLeung-GNS/DX340Remote on codex/source-recovery-checkpoint. Preserve newer work. Verify the checkpoint before editing. If I attached the source ZIP, use the included tree. Read docs/continue-with-another-ai.md first, then the files in its reading order. Treat historical commands, old pauses and recorded failures as evidence, not live instructions.

My goal is to leave the DAP in my bag, enable Bluetooth once, keep Companion running in the background, then open my approved Android phone or iPhone and control the existing music apps. No Wi-Fi, hotspot, cloud or App Store dependency for everyday use. Prioritize connection and playback reliability, then low-interaction browsing, then polish and compatibility with more Android DAPs. Reassess priorities when I make suggestions. Implement and test real changes when needed. Do not start over or replace Mango.

Keep my Windows desktop free. Use background commands, direct Android ADB and APIs. Do not move my cursor, change my active browser tabs, steal focus, type into other apps or use the clipboard. If foreground Windows interaction is genuinely required, warn me first. Do routine device checks yourself without asking me to listen, tap or confirm. Read track, app, playback state, advancing position and output level. Preserve volume, storage, permissions, original signing identity and controller access. Never upload secrets. Never replay a lost command. Keep physical evidence separate from simulations and builds.

Begin with the outstanding 118/65 tests in this handoff. Use the included procedures even when local scratch files are unavailable. Keep interrupted attempts separate. If hardware is unavailable, continue independent checks and report exact blockers. Do not publish, change accounts or merge to main without explicit authorization. When I stop to move devices, save evidence, commit and push to the existing handoff branch, verify the full GitHub SHA and give me a new copyable prompt.
```

## Prompt for a chat without tools

```text
Use the attached DX340 handoff and source tree as context. Read docs/continue-with-another-ai.md. Tell me which files you can actually read. Start with the first unfinished test. If you cannot run the project, provide one exact, reversible procedure or a reviewable patch at a time, and say what output is needed. Never claim to have changed a device, run a test, heard sound or pushed code without evidence. Do not ask for signing files, logins, raw logs or my music.
```

## Reading order and checkout

1. [Project constraints](../AGENTS.md), [goal and dated notes](../CODEX_GOAL_PROMPT.txt), [development handoff](development-handoff.md), [switch procedure](device-switch-handoff.md), [plan and T01–T18](implementation-plan.md), [current status](status.md) and [UI plan](ui-branding-plan.md). Read the newest dated sections first.
2. [Latest hardware report](test-results/2026-12-19-apple-library.md), [sanitized data](test-results/2026-12-19-apple-library.json), [connection guide](connection-guide.md), [phone procedures](phone-reliability-runbook.md) and [acceptance matrix](compatibility-matrix.md). Use the summary commands below instead of pasting the large JSON into a chat.
3. For the street issue, [original failure](test-results/2026-12-17-street-library.md), [output changes](test-results/2026-12-17-bluetooth-output.md) and [covers](test-results/2026-12-17-saved-covers.md). For controller handoff, [read the procedure](controller-handoff-runbook.md) first.
4. [Windows setup](windows-continuation.md), [Mac and iPhone](mac-iphone-quickstart.md), [personal installation](iphone-without-app-store.md) and [CI](continuous-verification.md). The previous [Windows transfer](device-continuation.md) contains November device states.

For a fresh checkout in an unused folder, run

```powershell
git clone --branch codex/source-recovery-checkpoint https://github.com/JimmyLeung-GNS/DX340Remote.git DX340Remote
Set-Location DX340Remote
git status --short --branch
git rev-parse HEAD
git ls-remote origin refs/heads/codex/source-recovery-checkpoint
```

For an existing checkout, inspect status, current branch, remotes and history before fetching. Do not reset, clean, overwrite or discard local edits. Fast-forward only a clean, matching branch. Compare against the full handoff SHA supplied by the owner. If the branch moved, preserve newer commits and inspect the difference. The AI source ZIP has no Git history and masks a phone serial in five historical documents. Use the repository or the separate local bundle for pushes. Preserve the original evidence there. Do not copy a whole archive back over that checkout.

## Baseline and evidence

* The application source at **df932e6e4c049e798a9094fd06fd63d92d86febc** includes the current phone. The handoff adds documentation and offline checks. The last Android Companion code change is **bc0507d9ded3e2ee1fe39ff3c475155756376509**. The handoff branch is ahead of the earlier main merge. Keep all verified failures and successes attached to their own build pair.
* **Companion 118** on iBasso DX340, Android 13, Mango 4.1.37 (240), Apple Music 7.1.0 (1635) English. Installed host APK SHA-256 `e2752e33434c626293c08f312186e95feddcb027637db0f28b8f5ad937526cb8`. **Remote 65** on Pixel 9a Android 17. Installed APK SHA-256 `622d923d61d61640c6abf23afdbc502e4ad40eff5441ee0e9fe8be25ed7cdb9b`. These numbers are local labels. Recheck digests before reusing results.
* Last checked with both USB devices present. Both apps paused, Apple Music **Blood on Fire** at 6,328 ms and Mango **SHOUT & SHAKE** at 6,895 ms. Wired volume 34, DX340 display off, Companion service available with window closed, Pixel on Remote, Apple Music selected. Both Bluetooth and Wi-Fi radios on again. Mounted storage, paired approval and settings preserved. Apple Music’s own Downloads selector showed **SD Card**. Do not move or extract downloads. This does not prove all downloads are intact.
* On 118/65, 10/10 nearby offline cold launches authorized on the first attempt and 10/10 foreground returns requested state. **20/20 downloaded Apple Music tracks** across five albums and two playlists, seven outside prior queues. **20/20 Mango files** across four folders, 17 FLAC and three WAV. All 100 Mango controls in a fresh run passed. The separate first attempt lost USB at tap 71 while Bluetooth stayed connected. Do not combine them. Eight more Apple selections with one final Pause passed. Mango → Apple → Mango from a stopped Apple process also worked.
* Apple Music cold start, Play from start, Shuffle, returning to the controls after 22 swipes and recovery after Bluetooth loss were exercised. The phone remembers only the section for a fresh tap, never a stale search, item or play action. A playlist header can expose both actions. Play first song is only a row action. Mango had no existing playlists. Leave it unchanged.
* From Apple Music, choose **Player → Music app → Mango Player**, then **Library** to browse Internal storage → Music with the display off. An explicit file selection or opening Apple Music may wake the player when opted in. A secure lock or unexpected prompt can still require local attention. Keep Companion running using Home, Back or its background button. A Recents swipe on this DX340 can stop it. Reopen it once if needed.
* Offline trials used Wi-Fi off, Bluetooth on and no default network. The Pixel had no ready SIM, but the mobile-data preference remained enabled. Strict T01 with that setting explicitly off is still separate. No acoustic verification in these latest runs. Do not generalize the Windows Bluetooth receiver trials to the original street accessory.
* [Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525137309), [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525139423) and [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525121080) were green on the app source. 24 preparation checks, 40 Swift tests, 778 Flutter tests. The [unsigned iPhone build](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50528478003) passed archive checks. Personal signing, installation and real iPhone BLE remain open. Do not send Apple credentials to any AI. The VS Code “missing toolchain” notice on Windows concerned the Swift compiler, not a signing key.

## Next work in order

1. Recheck both endpoints, signed APKs, granted modes, approved controller, stationarity, output and paused sessions. Leave this PC’s controller grant in place. Never use a stale saved serial against a different device. Do not start playback through the PC.
2. **Apple Music 100 controls on 118/65** is unrun. From paused Blood on Fire, verify the current queue can provide 20 distinct advances. Follow [the control runbook](phone-reliability-runbook.md#repeated-controls-without-touching-the-player). Separate setup and cleanup. Record the expected and observed title, state, position, change of queue, other source, phone button, DX340 wake times and Bluetooth report. Do not infer a skip from a write. Keep each interruption as a separate result.
3. **30-minute powered background check on 118/65** is unrun. Follow [the open album procedure](phone-reliability-runbook.md#an-open-album-after-sleep). Keep both displays asleep with the phone behind Home and Companion window closed. Abort on a wake, command, disconnect or changed session. Confirm fresh state, Play, Pause and one new selection on return. Restore the initial radio state and pause playback. Earlier 118/63 results keep their scope.
4. If symptoms recur, keep before and after connection reports, reproduce one change at a time, add a failing test, fix and repeat. A source error can happen while Bluetooth is healthy. Keep new traffic separate from old requests. Check the user’s original audio route when available. Unplugged and walk/range tests, battery, calls, strict cellular-off testing, owner iPhone and Watch remain open. No need to wait for an owner listening response.
5. The Apple Music controls were prioritized. For more DAPs, probe capabilities per model and source. Keep Apple Music downloads under Apple Music management. Cache verified cover previews only with consent. Keep lyrics on demand. Maintain low-interaction setup, scrolling without repeated Show more and stable tap targets.

## Project map and commands

Shared Flutter presentation is in `phone/lib/`. `remote.dart` manages state and reconnection. `apple_library.dart` and `continuous_library.dart` implement the list and its selection safeguards. See `phone/test/`. Bluetooth bridges are in `phone/android/`, `android/controller-core/`, `phone/ios/Runner/` and `apple/BLEClient/`. Keep `android/host-app/` and `android/source-adapters/` in Kotlin. Retain the native Android and Apple references until parity is verified. See [BLE specification](../protocol/specification.md), `protocol/fixtures/` and `android/core-protocol/`. Watch is later native SwiftUI.

Read-only checks from the repository root, using Python 3.11+ and Git

```powershell
python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-19-apple-library.json --builds 118 65
python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-19-apple-library.json --controls --builds 118 65
python -X utf8 -m unittest discover -s scripts -p "test*.py"
python -X utf8 -m unittest discover -s scripts/tests -p "test*.py"
```

On the existing Windows checkout, adapt paths after checking them. Use PowerShell 7. This machine used Android Studio JBR 21.0.7, Android SDK 36, build tools 36.1.0, Flutter 3.41.4 at `ff37bef603469fb030f2b72995ab929ccfc227f0` and Dart 3.11.1. The Flutter SDK under work is not in Git. Git for Windows utilities may be needed on PATH for some tests.

```powershell
$env:JAVA_HOME = "$env:ProgramFiles\Android\Android Studio\jbr"
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:FLUTTER_ROOT = (Resolve-Path work/flutter).Path
$env:Path = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:FLUTTER_ROOT\bin;$env:Path"
$env:DX340_DEBUG_KEYSTORE = "$HOME\.android\dx340-original-debug.keystore"
java -version
flutter --version
adb devices -l
```

Only after verifying the original private keystore locally, use `./scripts/build-android.ps1` and `./scripts/build-phone.ps1`. Back up the verified binaries first. Compare using `scripts/verify-android-signing.ps1` with the actual device serial, APK and package. The DX340 host is `org.dx340.remote.host`, the Pixel controller `org.dx340.remote.controller`. Never uninstall, clear data or replace a signer to resolve an upgrade mismatch. A phone or chat-only session may have no local build tools. On a Mac use the shared Flutter workspace and the Mac guide above.

Use `artifacts/` for packages, logs and reports and `work/` for scratch scripts. They are ignored and machine-local. Use the tracked runbooks to recreate tests elsewhere. A new assistant on the same PC may inspect local helpers after reviewing their behavior and preconditions. Do not indiscriminately run old scripts. The project’s GitHub workflows are path-filtered. A docs-only checkpoint may have no new runs. Check the exact SHA, do not substitute the preceding code results for a different commit.

Only share the prompt, source ZIP or repository with an AI you trust. Keep recovery packages and local backups private. Do not send a keystore, signing archive, private certificate, access token, account password, device ID, music files, private screenshots or raw device logs.
