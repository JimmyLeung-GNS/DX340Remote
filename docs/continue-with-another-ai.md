# DX340 Remote · continue with another AI

21 December 2026, Hong Kong time. The latest dated evidence takes precedence. Historical pauses, device states and commands belong to their recorded builds.

## Prompt for a coding assistant with terminal access

```text
Continue DX340 Bluetooth Remote from https://github.com/JimmyLeung-GNS/DX340Remote on codex/source-recovery-checkpoint. Preserve newer work. Verify the checkpoint before editing. If I attached the source ZIP, use the included tree. Read docs/continue-with-another-ai.md first, then the files in its reading order. Treat historical commands, old pauses and recorded failures as evidence, not live instructions.

My goal is to leave the DAP in my bag, enable Bluetooth once, keep Companion running in the background, then open my approved Android phone or iPhone and control the existing music apps. No Wi-Fi, hotspot, cloud or App Store dependency for everyday use. Prioritize connection and playback reliability, recovery when Bluetooth headphones connect or disconnect, low-interaction offline Apple Music and local Music folder browsing, playlist Play from start and Shuffle, artwork/lyrics polish, personal iPhone installation without the App Store, and compatibility with more Android DAPs. Reassess priorities when I make suggestions. Implement and test real changes when needed. Do not start over or replace Mango.

Keep my Windows desktop free. Use background commands, direct Android ADB and APIs. Do not move my cursor, change my active browser tabs, steal focus, type into other apps or use the clipboard. If foreground Windows interaction is genuinely required, explain the interruption and wait until I am ready to share. Do routine device checks yourself without asking me to listen, tap or confirm. Read track, app, playback state, advancing position and output level. Preserve volume, storage, permissions, original signing identity and controller access. Never request or upload secrets. Never replay a lost command. Keep physical evidence separate from simulations and builds.

Last verified in place. Companion 125 and Remote 75 are from be6a3513067de773e2309746de1c4eb58387a916. Preserve later commits, including the iPhone reconnect and restoration changes at 2f266cb and d646f90. Read docs/test-results/2026-12-21-output-recovery.md first for build-specific fixes, failed attempts and results. Older Companion 118 / Remote 65 completed the desk acceptance suite, including 100/100 Apple Music controls, 100/100 Mango controls, 20/20 offline selections per source, interrupted-link recoveries and the 30-minute USB-powered background open-album sleep test. Recheck live device state and APK digests first; do not reinstall without a code reason and verified matching signer. Continue with the remaining open acceptance gates (street Bluetooth audio accessory, unplugged 30-minute continuous sleep, bag/range/walk/battery/call/strict cellular-off checks, personal iPhone signing and BLE) or independent adapter/multi-DAP/UI improvements when hardware is unavailable. Keep interrupted and failed attempts separate. Do not publish, change accounts or merge to main without explicit authorization. When I stop to move devices or AIs, save evidence, commit and push to the existing handoff branch, verify the full GitHub SHA and give me a new copyable prompt.
```

## Prompt for a chat without tools

```text
Use the attached DX340 handoff and source tree as context. Read docs/continue-with-another-ai.md. Tell me which files you can actually read. Review the latest Companion 125 / Remote 75 observations separately from the completed 118/65 desk results and start with the highest-priority open acceptance test or independent code improvement. If you cannot run the project, provide one exact, reversible procedure or a reviewable patch at a time, and say what output is needed. Never claim to have changed a device, run a test, heard sound or pushed code without evidence. Do not ask for signing files, logins, raw logs or my music.
```

## Reading order and checkout

1. [Project constraints](../AGENTS.md), [goal and dated notes](../CODEX_GOAL_PROMPT.txt), [development handoff](development-handoff.md), [switch procedure](device-switch-handoff.md), [plan and T01–T18](implementation-plan.md), [current status](status.md) and [UI plan](ui-branding-plan.md). Read the newest dated sections first.
2. [Latest output recovery report](test-results/2026-12-21-output-recovery.md), [sanitized data](test-results/2026-12-21-output-recovery.json), [118/65 report](test-results/2026-12-19-apple-library.md), [118/65 data](test-results/2026-12-19-apple-library.json), [connection guide](connection-guide.md), [phone procedures](phone-reliability-runbook.md) and [acceptance matrix](compatibility-matrix.md). Use the summary commands below instead of pasting the large JSON into a chat.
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

## Current baseline and evidence

* Resumed the GitHub checkpoint `1addba01c7041024bcd40e3a3546fd0d91b2ee25`. Companion 125 and Remote 75 are from be6a3513067de773e2309746de1c4eb58387a916. The [21 December report](test-results/2026-12-21-output-recovery.md) identifies the intermediate app changes, signer-checked upgrades and failures. These versions use the same Android package version numbers, so compare installed APK SHA-256.
* **Companion 125** on DX340 `d92a0ea347405f378482b42d7d2840d18d298649f1828b5e0772c3ae32968014`. **Remote 75** on Pixel 9a `9b2f201ed680de6d9ebed0b773cc2bb85ca2338f46aa67f99bca45b4d74846cb`.
* On 125/75, two separate third-row taps played *Koe* and then *Mabataki*. Apple Music renumbered from zero while the phone updated to five and then three rows without manual Refresh or wake. Keep the original `aq74a` stale list failure. Play from start and Shuffle worked offline. Ten cold launches and ten returns from Home passed on the first attempt. The approved phone reconnected behind Home in 9,469 ms after restoring DX340 Bluetooth.
* Releasing an idle Windows Bluetooth audio receiver can stop paused Mango while the BLE controller stays connected. After two separate disconnects, one fresh Play next and one fresh Play previous each played the correct song from Stopped on wired return. The screen stayed off. On 122/71, a fresh Queue tap after a third disconnect played row 7 from stopped row 2 with the display off. Restoring player Bluetooth authorized in 8,532 ms behind Home. No automatic Play.
* On 122/71, Apple Music and Mango each passed 100/100 controls. The powered album hold passed 62/62 checks. On 123/72, the phone can report source stops separately from link loss and no longer needs both music apps to offer the library controls. [Local Swift checks](windows-continuation.md#run-the-swift-protocol-checks-on-windows) cover the protocol, not the iOS SDK.
* On 124/73 the Pixel selected the correct numbered song after a Windows receiver cycle. The marker followed playback and Pause. The Pixel also reauthorized behind Home after the DX340 radio returned. Remote 74 keeps Refresh in the header and opens the full song title and album on a tap. Both 124/73 and 124/74 played the downloaded playlist shuffled and then in order. Neither repeated the empty list seen after Shuffle on 123/72. Only recorded-layout replay has exercised that specific recovery.
* On 124/74, both sources passed 100/100 controls. The powered background album hold passed 62/62. The DX340 stayed asleep for Music folder browsing and a queue selection after an idle Windows receiver cycle. The connected phone reauthorized behind Home after a separate Bluetooth interruption in 8,813 ms. Ten cold starts and ten foreground returns all worked on the first attempt. Strict cellular-off remains open.
* Use **Player → Music folders** or **Player → Playlists** directly. Reopening a verified list need not wake the player. A fresh assisted browse, lyric request or selection can wake it. A changed audio output invalidates an old playback action. Check current state before a fresh tap.
* The latest personally installable iPhone path is [documented here](iphone-without-app-store.md). The existing unsigned IPA and last reported hosted CI successes apply to `df932e6`. The iPhone changes at `2f266cb` and `d646f90` passed Windows Swift checks and a separate simulated restoration exercise. Build again for the newer Flutter UI and Swift protocol support. Do not count Linux, Windows, simulator or unsigned archive checks as iPhone BLE.

## Historical 118/65 baseline and evidence

* The application source at **df932e6e4c049e798a9094fd06fd63d92d86febc** includes Remote 65. The handoff added documentation and offline checks. Its last Android Companion code change was **bc0507d9ded3e2ee1fe39ff3c475155756376509**. The handoff branch is ahead of the earlier main merge. Keep all verified failures and successes attached to their own build pair.
* **Companion 118** on iBasso DX340, Android 13, Mango 4.1.37 (240), Apple Music 7.1.0 (1635) English. Installed host APK SHA-256 `e2752e33434c626293c08f312186e95feddcb027637db0f28b8f5ad937526cb8`. **Remote 65** on Pixel 9a Android 17. Installed APK SHA-256 `622d923d61d61640c6abf23afdbc502e4ad40eff5441ee0e9fe8be25ed7cdb9b`. These numbers are local labels. Recheck digests before reusing results.
* Last checked at **22:26 HKT on 20 December 2026** with both USB devices present after completing all scheduled 118/65 control and powered-sleep trials. Both apps paused: Apple Music **Zero** (`AAA 3rd Anniversary Live 080922-080923 Nihonbudoukan`) at `6,398 ms` and Mango **SHOUT & SHAKE** (`Gold Symphony`) at `6,895 ms`. Wired volume `34`, DX340 display `OFF` (100% battery, USB powered), Companion foreground service active with window closed, Pixel 9a (75% battery, USB powered) on Remote with Apple Music selected. Both Bluetooth and Wi-Fi radios on. Mounted SD storage, paired controller approvals and all five preference digests preserved. Apple Music’s own Downloads selector showed **SD Card**. Do not move or extract downloads. This does not prove all downloads are intact.
* On 118/65, 10/10 nearby offline cold launches authorized on the first attempt and 10/10 foreground returns requested state. **20/20 downloaded Apple Music tracks** across five albums and two playlists, seven outside prior queues. **20/20 Mango files** across four folders, 17 FLAC and three WAV. **100/100 Apple Music controls** (`d20controlsA65`, write/reply/observed p95 96/445/657 ms) and **100/100 Mango controls** in a fresh run (`d20controlsM65b`, write/reply/observed p95 100/461/500 ms) passed without waking the DX340; the separate first Mango attempt lost USB at tap 71 while Bluetooth stayed connected and is kept separate. **30-minute USB-powered background sleep** (`d20hold65`, 62/62 samples over 1,830.125 s) passed with an open album behind Home, resumed and paused **Party It Up** with the DX340 asleep, and played **Zero** outside the prior 7-entry queue on one fresh tap. Eight consecutive Apple selections during playback and Mango → Apple → Mango from a stopped Apple process also worked.
* Apple Music cold start, Play from start, Shuffle, returning to the controls after 22 swipes and recovery after Bluetooth loss were exercised. The phone remembers only the section for a fresh tap, never a stale search, item or play action. A playlist header can expose both actions. Play first song is only a row action. Mango had no existing playlists. Leave it unchanged.
* From Apple Music, choose **Player → Music app → Mango Player**, then **Library** to browse Internal storage → Music with the display off. An explicit file selection or opening Apple Music may wake the player when opted in. A secure lock or unexpected prompt can still require local attention. Keep Companion running using Home, Back or its background button. A Recents swipe on this DX340 can stop it. Reopen it once if needed.
* Offline trials used Wi-Fi off, Bluetooth on and no default network. The Pixel had no ready SIM, but the mobile-data preference remained enabled. Strict T01 with that setting explicitly off is still separate. No acoustic verification in these latest runs. Do not generalize the Windows Bluetooth receiver trials to the original street accessory.
* [Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525137309), [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525139423) and [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50525121080) were green on the app source. 24 preparation checks, 40 Swift tests, 778 Flutter tests. The [unsigned iPhone build](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50528478003) passed archive checks. Personal signing, installation and real iPhone BLE remain open. Do not send Apple credentials to any AI. The VS Code “missing toolchain” notice on Windows concerned the Swift compiler, not a signing key.

## Next work in order

1. Recheck both endpoints, signed APKs, granted modes, approved controller, stationarity, output and paused sessions before any new trial or build. Leave this PC’s controller grant in place. Never use a stale saved serial against a different device. Do not start playback through the PC. Do not reinstall or downgrade the current apps without a concrete code reason and a verified matching original signer.
2. **Completed on 118/65.** Both **Apple Music 100 controls** (`d20controlsA65`) and the **30-minute USB-powered background open-album sleep check** (`d20hold65`) are now verified and recorded in [the December report](test-results/2026-12-19-apple-library.md) and [structured data](test-results/2026-12-19-apple-library.json), preserving earlier builds and interrupted attempts separately.
3. **Physical street, unplugged and iPhone acceptance gates remain open.** When hardware or owner availability permits, run:
   * Original street Bluetooth audio accessory connect/disconnect recovery alongside BLE control and library selection (do not generalize Windows A2DP trials).
   * Unplugged continuous 30-minute DX340 sleep and return using [unplugged observation](unplugged-observation.md) without USB power events.
   * Bag-distance discovery (T02), 10-cycle out-of-range recovery (T06), 1-hour bag walk (T14), matched 2-hour battery drain pairs (T13), incoming call interruption (T12) and strict cellular-data-off (`mobile_data=0`) T01.
   * Personally signed physical iPhone installation ([without App Store](iphone-without-app-store.md)) and real iPhone CoreBluetooth acceptance (T01–T09, T12), followed later by native Apple Watch (P9/T18).
4. **Independent software and adapter hardening.** If symptoms recur or new edge cases are targeted (such as changing output during selection, a stale adjacent queue, storage/SD mount edges, UI polish or multi-DAP capability probing), capture before/after connection reports, reproduce one change at a time, add a failing unit/widget test first, fix and verify without breaking Mango or Apple Music SD Card downloads. Cache verified cover previews only with consent and keep lyrics transient on demand.

## Complete Companion 118 / Remote 65 ledger and architectural notes

| Area | Status on Companion 118 / Remote 65 (`df932e6`) | Evidence & key engineering notes |
| --- | --- | --- |
| Architecture & boundaries | Preserved | Shared Flutter UI (`phone/lib/`) over native Kotlin BLE/FGS (`phone/android/`, `android/controller-core/`) and Swift CoreBluetooth/restoration (`phone/ios/Runner/`, `apple/BLEClient/`). Kotlin DX340 Companion (`android/host-app/`, `android/source-adapters/`). Native phone reference apps retained until physical parity is complete. Zero internet/Wi-Fi permissions in either APK. |
| Saved reconnect & foreground return | Verified (desk, USB) | `d20saved65`: 10/10 cold launches authorized on first attempt (`938–1,734 ms`, median `1,343.5 ms`); 10/10 returns from Home submitted one `GET_STATE` (`360–484 ms`, median `406 ms`); DX340 stayed asleep. |
| Offline Apple Music browsing & selection | Verified (observed playback) | `d20mx65`: 20/20 downloaded selections from sleep across 5 albums and 2 playlists, 7 outside prior queues; 96/96 requests succeeded; `PLAY_ITEM` write/reply p95 `105 ms` / `5,343 ms`; all 20 rows stayed enabled in place (`renewal: published`). `d20flow65`: 8 consecutive song switches during active playback (5 outside prior queues) + 1 final Pause. |
| Local Music folder browsing & Mango | Verified (observed playback) | `d20categories65`: switching to Mango on Player then opening Library browses `Internal storage → Music` while DX340 stays asleep (`471 ms`, `247 ms`). `d20music65`: 20/20 selections (17 FLAC, 3 WAV across 4 folders) in one uninterrupted run; 77/77 requests succeeded; `PLAY_ITEM` write/reply p95 `101 ms` / `7,972 ms`. Assisted Mango playlists view checked empty (`New Playlist` only; none created). |
| Source switching during playback | Verified (observed playback) | `d20live65`: `Mango (CALL) → stopped Apple Music (Winter Lander!!) → Mango (SHOUT & SHAKE)` with 0 samples showing both apps playing across 69 transition observations. |
| Cold start, playlist Play from start & Shuffle | Verified (observed playback) | `d20cold65b`: `Choose a song` started stopped Apple Music from sleep; up-arrow after 22 swipes restored header controls with 0 BLE writes and DX340 asleep; `Shuffle` mixed all 101 visible queue positions (`10.81 s`); `Play from start` restored all 101 in order (`4.05 s`). Earlier `d20cold65` (3 ms position delta on process restore) kept separate. |
| Link & screen interruption safeguards | Verified (desk, controlled) | Never replays a lost selection, search or browse. `d20drop65` (BLE drop mid-Songs search → `Open Songs` on reconnect, `9.97 s`), `d20shuffle65` (BLE drop during Shuffle verification → 0 Play sent, 101 queue entries intact), `d20early65` / `d20late65` (lost album selection reply before/after playback starts → accurate state, `Reload/Open Albums`), `d20focus65` / `d20radio65` (screen sleep or BLE drop while opening Playlists → 1 fresh tap recovers). |
| 100 controls per source from sleep | Verified (observed playback) | `d20controlsA65` (Apple Music, `Blood on Fire` → `Party It Up`): 100/100 (`20 Next, 40 Pause, 40 Play`), write/reply/observed p95 `96 / 445 / 657 ms`, 0 capture retries, 0 wakes. `d20controlsM65b` (Mango, `白日夢` → `砂の城`): 100/100, write/reply/observed p95 `100 / 461 / 500 ms`. Earlier `d20controlsM65` (USB lost Pixel screen read on tap 71 while BLE stayed connected) preserved separately. |
| 30-minute powered background sleep | Verified (USB power) | `d20hold65`: 62/62 checks over `1,830.125 s` with both displays off, Companion window closed and **AAA 3rd Anniversary Live** open behind Home. 0 BLE writes or reconnects during sleep; return kept **Track 1, Zero** at `[47,1367][1033,1520]`, sent 1 `GET_STATE` (`240 ms`), resumed/paused **Party It Up** (`20,396 → 25,876 ms`) with DX340 asleep, and played **Zero** outside the 7-item prior queue (`paused at 6,398 ms`). Earlier `118/63` (`d20hold63` tap-wake abort, `d20hold63b` pass) kept separate. |
| Hosted Mac CI & unsigned iPhone IPA | Verified in CI; physical open | At `df932e6`: 24 Mac prep checks, 40 Swift tests, 778 Flutter tests, simulator UI captures and unsigned iOS 17+ IPA (`656ed9e6…`) verified. Personal Apple signing, real iPhone install and physical CoreBluetooth tests remain open. |
| Unverified / open hardware & field scope | Open (not tested on 118/65) | Headphone audibility/audio fidelity, original street Bluetooth audio accessory connect/disconnect, unplugged continuous 30-min DX340 sleep, bag-distance discovery (T02), 10-cycle range recovery (T06), 1-hour bag walk (T14), matched 2-hour battery drain (T13), phone call interruption (T12), strict `mobile_data=0` setting (T01), other Android DAP models, physical iPhone (P5) and native Apple Watch (P9/T18). |

## Project map and commands

Shared Flutter presentation is in `phone/lib/`. `remote.dart` manages state and reconnection. `apple_library.dart` and `continuous_library.dart` implement the list and its selection safeguards. See `phone/test/`. Bluetooth bridges are in `phone/android/`, `android/controller-core/`, `phone/ios/Runner/` and `apple/BLEClient/`. Keep `android/host-app/` and `android/source-adapters/` in Kotlin. Retain the native Android and Apple references until parity is verified. See [BLE specification](../protocol/specification.md), `protocol/fixtures/` and `android/core-protocol/`. Watch is later native SwiftUI.

Read-only checks from the repository root, using Python 3.11+ and Git

```powershell
python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-19-apple-library.json --builds 118 65
python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-19-apple-library.json --controls --builds 118 65
python -X utf8 scripts/summarize-library-trials.py docs/test-results/2026-12-21-output-recovery.json --controls --builds 124 74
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
