# Windows build workflow and device-switch checkpoint

**25 December 2026 · 22:56 HKT.** Start with [the Windows PC continuation](test-results/2026-12-25-windows-resume.md) for actual devices, outstanding Apple work and scoped Flutter commands. No volume tests. Preserve the current signed Companion and existing approvals.

## Keep using this PC during tests

Run the project commands in the background. Use ADB to operate the test devices and the GitHub API to inspect checks. Leave the Windows pointer, active tabs, focus and clipboard alone. A second browser window still shares the same Windows desktop.

[OpenAI’s Windows Computer Use guidance](https://learn.chatgpt.com/docs/computer-use) explains that foreground control shares input. If the cursor moves unexpectedly, stop the task currently using Computer Use. To turn off desktop control, switch off **Settings → Computer Use → Control → Any App** if available. To reset a saved browser permission, remove it from **Always allow** if listed. An empty list doesn’t end a task that already has access. A task that really needs its own foreground desktop can run in a separate Windows virtual machine or on another device. These project tests need neither.

## Check Android build outputs

Both `./scripts/build-android.ps1` and `./scripts/build-phone.ps1` refresh `artifacts/SHA256SUMS.txt` after copying their APKs. Compare the exact Companion and phone digests with the installed packages and the latest [device report](test-results/2026-12-21-output-recovery.md). The list includes existing reference and probe APKs. A digest in this list establishes which file is on disk. Check the signer separately before any upgrade.

Run `./scripts/test-apk-checksums.ps1` to check the inventory logic with isolated fixtures. After restoring an existing set of verified build outputs, `./scripts/update-apk-checksums.ps1` regenerates the local inventory without installing anything.

## Run the Swift protocol checks on Windows

26 December 2026. From the repository root in a PowerShell 7 x64 Visual Studio developer shell, use the installed MSVC and Windows SDK with the local Swift 6.4.4 tools. The focused run skips the Watch control suite and selects the framing cases for lyric and timer work.

```powershell
./scripts/test-swift-protocol.ps1 -LyricsOnly -SwiftCompiler ./work/swift-local/Developer/Toolchains/6.4.4+NoAsserts/usr/bin/swiftc.exe -Runtime ./work/swift-local/Runtime
```

The local files are ignored. They came from the [official Swift Windows release](https://www.swift.org/install/windows/) after verifying its Apple Inc. Authenticode signature. This PC already had Visual Studio 2022 Build Tools and the Windows SDK. Only the files under `work/swift-local` are used for Swift. The system PATH and editor configuration are unchanged. A different PC with an installed matching Windows compiler, SDK, runtime and XCTest on PATH can instead run `./scripts/test-swift-protocol.ps1`. Pass `-PlatformDeveloper` with the matching `Windows.platform/Developer` directory if the SDK is elsewhere. Do not transfer cached executables with a source handoff.

To include the compressed lyric fixture, add `-ZlibRoot <directory>` to the command above. Choose a trusted local x64 development installation with `include/zlib.h`, `lib/zlib.lib`, `bin/zlib.dll` and `uncompress2`. The script creates a temporary module for the compiler and restores the process environment afterward. With no root, the Windows runner explicitly skips that fixture. Apple builds use the SDK module.

The script parses the native app and bridge sources for syntax, compiles the portable models into a testable module and runs XCTest against repository fixtures. The [focused run](test-results/2026-12-26-lyrics-followup.md) covers framing, the lyric timeline and Watch lyric logic. It omits the Apple CryptoKit artwork and timing preference code. Output goes in a fresh directory under `artifacts/swift-windows`. Apple SDKs, UI, signing, installation and Bluetooth require separate [Mac checks](../scripts/build-apple.sh) and the [physical iPhone runbook](iphone-without-app-store.md).

## VS Code says “Missing toolchain” on Windows

The Swift extension can activate when this repository opens because it contains an Apple package. On 19 December 2026 the Windows extension log reported `Failed to find binary "swift" in PATH`. That warning concerns the local Swift compiler. **Keep the Android debug keystore and any Apple signing credentials unchanged.**

For Flutter and Android work, dismiss the notice. To keep it from recurring in just this checkout, open Extensions in VS Code, find Swift, choose the gear and select **Disable (Workspace)**. This [workspace setting](https://code.visualstudio.com/docs/configure/extensions/extension-marketplace#_disable-an-extension) only affects local editor features. It has no effect on GitHub Actions.

If you want local Swift completion or Swift package tests, first run `Get-Command swift` and `swift --version` in the editor terminal. If a compiler is installed, use [Swift: Select Toolchain](https://www.swift.org/documentation/articles/getting-started-with-vscode-swift.html#advanced-toolchain-selection) to choose it. If it is missing, follow [Swift’s Windows setup](https://www.swift.org/install/windows/) including the Visual Studio prerequisites, then restart VS Code and repeat the checks. The [iOS app build and simulator](https://docs.flutter.dev/platform-integration/ios/setup) still use Xcode on a Mac or a macOS runner. See [personal iPhone installation](iphone-without-app-store.md) for the separate signing step.

Current1 November2026,01:56 HKT: full goal ACTIVE/incomplete. Read docs/test-results/2026-11-01-write-ack-timing.md/.json. Original-signer Pixel4eea5c15/sourcea5b3fc0 installed/pulled exact; Companiondde825a9/sourcef3abc26 stays installed/PID31888. Kotlin/Swift native journals now separately record nullable last-frame ATT write acknowledgement from native send registration, including encoding/queue/callback delay; no playback/authorization/retry/UI refresh on callback, no wire/permission change. Bounded FIFO preserves framing/order/clears correlations on loss; late ATT after protocol terminal can fill only that field, abandoned/evicted requests stay retired. Updated analyser accepts old/new format1 rows, merges without double counts, rejects conflicts/late-after-loss, never infers old ACKs.226 JVM/native builds/lint,80 Flutter/analyze/shared Android release/lint,13 analyser checks pass;12 journal/4 queue shared fixtures plus queue/journal integration cover order, limits, loss, clocks and no playback inference. Actual Pixel26→29 applied results/allwrite receipts/no errors/evictions:21 GET_STATE,2 each HELLO/AUTH/BROWSE/SELECT_SOURCE; initial10 reads/source, fresh roots both, normal saved reconnect/read. All26 prior rows unchanged in same new69f72db0 model; legacy159 ce47 report retains unknown ACKs. Initial Mango ACK/reply p95160/469ms, Apple168/494ms; Apple root116write/118accepted/1439terminal. Read-only cohort is NOT T04/local-playback/acoustic/full control acceptance. Both exacta5 Apple jobs terminalSUCCESS/archivesverified/closed: native41224745105 artifact13051532808 SHA73887fe1…/21Swift/12guards/one native build; shared41224745016 artifact13050949158 SHAbef789fc…/80Flutter/12guards/seven builds/UIKit export+ordinary restoration inspected. macOS26.6.2/Xcode26.6/iPhoneAir iOS26.5 simulators only, no physical iPhone ACK. No CI/build/observer live. Final four original prefs/fifth enabled XML/settings/grant flags/exposed bonds/approvals/modesON/bindings/source metadata+positions preserved, both paused2/37/headset(4)/prooffalse, phone PID17394 intentionally new on update/normalDisconnect/help collapsed/targetMango/both USB/card mounted. No radio/network/power/storage/mount/source-data/volume action. Pixel cellular flag1 keeps strict T01 open. Original SDK-pin refusal/launcher-component/CLI-argument driver issues retained separately, corrected without global SDK changes/reinstall/data reset. Prior heard audio/root/recovery keeps exact earlier binary scopes; no current4ee audio/full237GB proof. Two earlier USB-power-wake holds remain failed; fresh unplugged31min readiness unanswered/no hold. Full T01–T18/two-phone/source/20selections/formats/output/100controls/offline/latency/background/range/calls/battery/walking/security/owner-iPhone/Mac signing/Watch unfinished. NEXT: owner-ready unplugged sleep and current-build listening/source matrix; keep original no-card Internal timeout/Apple MEDIA_MOUNTED crash open. No user pause/device switch; docs/status.md authoritative.

Current31 October2026,16:49 HKT: full goal ACTIVE/incomplete. Read docs/test-results/2026-10-31-dispatched-status.md/.json and docs/test-results/2026-10-31-4318-permission-recovery.md/.json. App5f2de32 now distinguishes Playback request sent from Player state refreshed after a matched GET_STATE RESULT/state payload; error/library notices and observed outcomes stay distinct, no new sends/retries. Original-signer Pixel4318e6ad… installed/re-pulled exact; host00e5e50b unchanged. Actual one envision selection yields dispatched3311ms/followup state353ms, new message visible/four row bounds unchanged, observed pause485ms; owner audio confirmation still pending, not inferred.178 JVM/native/shared Android build/lint pass. Both5f Apple jobs terminalSUCCESS/archive verified: native41184412035 artifact13035817739 SHA3f256433f0b015d946255be3284b62f87977177a030a1efc2f62ef4476462436 (19Swift/12guards); shared41184412049 artifact13036224709 SHA152e319cbdc459464d75ce508a24a9977772092b5e6a66decfab63a995b49b2e (72Flutter/12guards/native sheet/ordinary restoration). No job needs polling. Current4318 required SCAN loss shows permission guidance/clears foreground; original3 grants+flag sets restored; new-model saved approval HELLO187/Auth502/GET_STATE267ms and normal Disconnect pass. No playback/volume in permission case. Final both paused37/headset(4)/prooffalse, four prefs unchanged/grants/browsingON, phone disconnected/help collapsed, both USB available. Observerb356f5f optionally requires Asleep/Dozing; live Awake-negative guard rejects in2.578s, not a30-minute test. Fresh30-minute readiness and retrospective envision hearing replies pending; no observer/long hold/emulator/build/CI running. Full T01–T18/owner-iPhone/Mac signing/source/formats/SD/output/sleep/range/calls/battery/walk/handoff/Watch remain open. Preserve older b805 audible cases separately; do not promote them to4318. Earlier states below historical.

Current31 October2026,16:18 HKT: full goal ACTIVE/incomplete. Read docs/test-results/2026-10-31-current-phone-source-audio.md/.json. Current installed original-signer b805e4ce phone/00e5e50b host now have THREE new actual Pixel/BLE owner-audible selections: Apple Downloaded→Songs A・RA・SHI absent from the complete previous101-item queue; Mango03.風のたより.wav; then different-folder03.ゴースト.flac during WAV playback. Both local headers identify stereo48kHz/24-bit, not bit-perfect/output-quality proof.28 new applied RESULT requests (14 browse/3 play/2 pause); dispatched play135/149/159ms ACCEPTED and229/3521/3529ms terminal, not GATT/acoustic/T04 proof. Small current Android T07=1/20/T08=2/20; earlier66f and source-local results remain separate. Final both paused2/volume37/headset(4)/prooffalse, all4 prefs byte-hash unchanged/grants/browsingON retained, host foreground/both bindings, phone normal Disconnect/foreground cleared/help collapsed, both USB present. No code/package/settings changed; both3f4e862 Apple CI jobs already terminal/archive verified, no polling. Lingering dispatched status despite new metadata remains the next UI issue; do not invent observed command completion/replay. Full T01–T18/iPhone/Mac signing/source/albums/playlists/SD/output/sleep/range/battery/walking/handoff/Watch remain open. Earlier states below historical.

Current31 October2026,16:02 HKT: full goal **ACTIVE/incomplete**, superseding the11:16 resource block after the owner resumed with real hardware. Read docs/test-results/2026-10-31-mango-navigation-and-phone-recovery.md/.json. Host source7fbdec8/original-signer installed00e5e50b fixes a real Home→Mango All Music→storage timeout (8211ms failure→4918ms/9 SD folders; still above3s target); Intro source-local owner-audible remains separate. Pixel66f was physically installed and produced22 decoded requests,12 successful browses and exactly two selected Mango tracks (CALL, then first-row OPENING VTR in a different album during playback), both explicitly owner-audible, sampled row bounds unchanged. Mango deliberately paused afterward. Preserve the old66f reports with source=other; they are not retroactively recategorized. Source3f4e862 fixes diagnostic package-ID categories in Kotlin/Swift/seven shared fixtures;178 JVM/native build/lint/shared analyze-release-lint pass. New b805e4ce phone is now installed in place/re-pulled exact, original signer, saved approval reconnect and actual Mango report category verified, read-only/no new audio on b805. Pixel USB failed after unplug/replug; targeted leaf restart did not fix it, known-working DX cable/same PC port immediately recovered Pixel. This is an unresolved USB path/transient cause, not a proven phone/app defect. DX340 stayed powered and accepted BLE without USB; both devices now enumerate over USB again. All4 host prefs/grants/browsingON/bindings preserved through host upgrade; both devices are visible over USB again; final direct DX both sessions paused2/output37/headset(4)/prooffalse and all4 preferences still byte-hash unchanged. Both Apple jobs at3f4e862 are terminal SUCCESS/archive verified: native41181585937 (19Swift/12guards), shared41181585936 (72Flutter/12guards/real UIKit report sheet and ordinary restoration). Shared artifact13035801821/SHA256425122ad1cecf253316682fb9c59b67b5ddf9d43c31ecd400b7bd4ff0178e874. No Apple job needs polling. Currentb805 actual read-only Apple downloaded-root browse also correctly records apple; control restored to Mango, ordinary Disconnect clears foreground/started ownership, final phase idle. Prior956 Apple jobs stay closed. No observer or long-run trial active; full T01–T18/physical owner-iPhone/Mac signing/source/format/SD/output/reliability/battery/walking/handoff/Watch remain open. Watch gated on stable phones. No new device switch or user pause. Earlier availability/package/goal states below are historical.

Current31 October2026,11:16 HKT: full goal BLOCKED/incomplete after three consecutive turns with the same required physical-resource gate, despite completed independent report/battery tooling. Fresh ADB empty, PC radioON3s scan0 advertisements, actual XcodeBuildMCP list_sims fails spawn xcrun ENOENT; owner USB/listening replies unanswered. Gradle6952 is IDLE, no observer/emulator/build/Apple job is waiting; both Apple41159819250/41159819268 are closedSUCCESS/archive verified. App956e5bf/receiptb7a8f56/batterye35835e and174 JVM/72 Flutter/19 Swift/9 receipt/12 battery software checks keep scope. Phone66f emulator-only; last physical Pixel0cf/host491 unchanged, current device state unknown. Read docs/status.md and docs/test-results/2026-10-31-final-resource-gate.md/.json. Resume with actual connected/unlocked Pixel/DX340 inventory, original-signer phone66f in-place update while retaining host491, real receipts/source/audio with fresh listening availability; owner Mac/Xcode/signing/iPhone separately needed, Watch gated on stable phones. Preserve grants/bonds/engines/browsingON and full P0–P9/T01–T18 scope. No user pause, completion or new device-switch export. Earlier ACTIVE states below are historical.

Current execution host,30 October: **JIMMYAH**, Windows11 build26300/PowerShell7.6.5. Work in C:\GitHub\DX340Remote on codex/source-recovery-checkpoint. c4fb607 was cleanly fast-forwarded; native build/lint120, shared Flutter analysis46/release/lint and diagnostic23 tests pass. Owner approval and a fresh saved-grant BLE read reconnect pass on unchanged installed04846d60.../23c536e7.... Keep this PC approved and disconnected; do not run revocation tests. The two initial setup/INFO failures remain unresolved. Only DX340 d is attached. Older DESKTOP-T9ICUE4 paths/results below are historical, not this host's settings. See test-results/2026-10-30-resumed-mac-provenance.md.

Use these verified paths only on JIMMYAH; scope environment changes to the current build process and restore any prior values when finished:

```powershell
$env:JAVA_HOME = 'C:/Program Files/Microsoft/jdk-21.0.9.10-hotspot'
$env:ANDROID_HOME = 'C:/Users/JimmyLeung/AppData/Local/Android/Sdk'
$env:DX340_DEBUG_KEYSTORE = 'C:/Users/JimmyLeung/.android/debug.keystore'
$env:PATH = 'C:/Users/JimmyLeung/AppData/Local/Flutter/bin;' + $env:PATH
./scripts/build-android.ps1
./scripts/build-phone.ps1
```

Actual Python is C:/Python314/python.exe; the BLE diagnostic venv remains work/ble-diagnostic/Scripts/python.exe. The portable exporter accepts -Python C:/Python314/python.exe and no longer requires that venv. The original key's public SHA256 is24f48aa3566dcf7b65774ee12585191a8a0df9eeff9cc49e9e72c22bacca6e8d; keep the key outside Git. A different PC must inventory its own tools and enroll its own radio identity.

On30 October2026 the user explicitly chose **another Windows PC** and requested the latest checkpoint be pushed to GitHub. Read device-continuation.md first. The older paths/tools below describe the exporting DESKTOP-T9ICUE4 checkout at `C:\GitHub\DX340Remote`; inventory the new PC and substitute its actual paths. Branch: `codex/source-recovery-checkpoint`. Earlier29 October stay-on-this-PC wording is superseded.

For a new checkout, use the published handoff branch and compare HEAD with the outgoing prompt:

```powershell
git clone --branch codex/source-recovery-checkpoint https://github.com/JimmyLeung-GNS/DX340Remote.git DX340Remote
Set-Location DX340Remote
git rev-parse HEAD
git status --short
```

Preserve local changes before updating an existing checkout. General automatic handoff rules are in device-switch-handoff.md; this guide and device-continuation.md describe the current platform-specific workflow.

## Resume the existing checkout

Use PowerShell 7 (7.6.5 was verified here). Read AGENTS.md, development-handoff.md, implementation-plan.md and status.md. Check the local branch/checkpoint:

```powershell
Set-Location C:\GitHub\DX340Remote
git status --short
git branch --show-current
git log -1 --oneline
adb devices -l
```

Current GitHub resumption: source096601a on DESKTOP-T9ICUE4 builds with native120 JVM tests/lint, Flutter analysis46 tests/release/lint, and23 Windows protocol software tests. New local candidate APKs5e1d6e0c.../2d42728f... are not installed. DX340 retains companion04846d60... and ordinary phone23c536e7..., freshly pulled/hash-checked and saved separately. Only DX340 is available. This PC initially reported unpaired/protectionNONE. One protected unapproved-denial session passed on installed04846d60, but later INFO/CCCD failures and bond disappearance remain unresolved. Only this PC test pairing was removed; native re-pairing confirmation is pending. Keep JIMMYAH authenticated results and both hosted iOS04b04aa results at their recorded scope. See test-results/2026-10-29-github-checkpoint-resume.md for the final resumption result.

Earlier code c24be4c: Android build/lint103 JVM tests; Flutter analysis42 tests/release/lint and shared iOS CI40857287517 pass. Installed companion469ce971.../phoneb12f83e4.... Twenty Apple downloaded selections across five albums/two playlists reached matching source state and separate human audible confirmation;16 outside the full public queue. Twenty-four attempts preserve four rejections, and the run spans pre/post-fix builds, so clean final-build20 and both-phone T07 acceptance remain open. A collapsing Back-button fingerprint bug was corrected while preserving row/header/window/live-action validation. Four final pending-interruption/token/recovery cases pass. Persistent Library/Queue playback bar has scoped Android/iPhone rendering ship reviews; Android upper content under SystemUI tooltip excluded. Both sources paused37, volume grant cleared by earlier restart, both browsing services enabled/bound, HiBy stopped, PC approval absent/bond retained. Intermittent PC failures, full Mango20/format/SD, physical phones/background/latency/audio-quality/battery/walking/handoff and Watch remain incomplete. Read test-results/2026-10-29-apple-listening-matrix.md and current status before device work. Primary workspace C:\GitHub\DX340Remote, branch codex/source-recovery-checkpoint; local manifests/bundles can lag source.

Latest native-cache continuation: installed companion04846d60.../native108 tests, phone unchanged. Run scripts/verify-native-browse-cache.ps1 for read-only native cached/fresh/refresh/source-switch/expiry checks; both sources must be paused. PLAY_ITEM always revalidates fresh. Read test-results/2026-10-29-native-page-cache.md before device work. Earlier listening/UI evidence above retains its package scope.

Mango listening continuation:20 local WAV/FLAC samples are confirmed across five album folders on the same04846d60... host;21 attempts retain1 diagnostic title mismatch, and19/20 selected page3 rows. Both sources paused37. Read test-results/2026-10-29-mango-listening-matrix.md and its exact one-selection/recording commands before starting another listening test. No answer is pending.

## Existing toolchain and signing

Read-only Mango native coverage can be repeated with `scripts/verify-mango-native-inventory.ps1 -Serial d -Adb (Get-Command adb).Source` while both players are paused37/offline. Current22 Album rows expose635 entries; All Music exposes500, independently confirmed at Mango's public browser boundary. This is metadata coverage, not native Album playback or phone T08. See test-results/2026-10-29-mango-native-inventory.md. Its Android instrumentation probe restarts the host/bindings and is separate from the ordinary read-only script; use the documented backup/restoration sequence if rerunning it.

Historical resumption host was DESKTOP-T9ICUE4. GitHub checkpoint096601a was fetched and fast-forwarded here; its preceding build/audio/handoff reports include work on JIMMYAH. Those results retain their original host/package scope. The paths below were verified for this session:

| Purpose | Local path/version |
|---|---|
| Java | `C:\Program Files\Android\Android Studio\jbr`, JBR21.0.7 |
| Android SDK | `C:\Users\user\AppData\Local\Android\Sdk` |
| Pinned Flutter | `C:\GitHub\DX340Remote\work\flutter`, 3.41.4/revision `ff37bef603469fb030f2b72995ab929ccfc227f0` |
| Original development key | `C:\Users\user\.android\dx340-original-debug.keystore`, outside Git; both candidate signing preflights match the installed certificate |
| Windows BLE diagnostic Python | `C:\GitHub\DX340Remote\work\ble-diagnostic\Scripts\python.exe` |

JIMMYAH's recorded checkpoint used Microsoft JDK21.0.9, SDK under `C:\Users\JimmyLeung\AppData\Local\Android\Sdk`, pinned Flutter under `C:\Users\JimmyLeung\AppData\Local\Flutter` and its external `.android\debug.keystore`. Keep that inventory with its reports; it is not this PC's toolchain. Global Java/Flutter/key settings are unchanged by the process-local commands below.

Select the pinned tools and original key in this PowerShell process. The scripts below build/test locally; they do not install onto a device. Keep the existing ignored work/artifacts/local.properties files.

```powershell
Set-Location C:\GitHub\DX340Remote
$savedJavaForDx340 = $env:JAVA_HOME
$savedSdkForDx340 = $env:ANDROID_HOME
$savedPathForDx340 = $env:PATH
$savedKeyForDx340 = $env:DX340_DEBUG_KEYSTORE
$savedJavaOptionsForDx340 = $env:JAVA_TOOL_OPTIONS
$savedErrorActionForDx340 = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Stop'
    $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
    $env:ANDROID_HOME = 'C:\Users\user\AppData\Local\Android\Sdk'
    $env:PATH = "$PWD\work\flutter\bin;$env:PATH"
    $env:DX340_DEBUG_KEYSTORE = 'C:\Users\user\.android\dx340-original-debug.keystore'
    ./scripts/build-android.ps1
    ./scripts/build-phone.ps1
} finally {
    $env:JAVA_HOME = $savedJavaForDx340
    $env:ANDROID_HOME = $savedSdkForDx340
    $env:PATH = $savedPathForDx340
    $env:DX340_DEBUG_KEYSTORE = $savedKeyForDx340
    $env:JAVA_TOOL_OPTIONS = $savedJavaOptionsForDx340
    $ErrorActionPreference = $savedErrorActionForDx340
}
```

Use installation.md's matching-certificate preflight before any later install-r. Preserve app data and existing keys. The original key-transfer problem is resolved; use the path above for future updates.

## Local checkpoint and remaining physical steps

The branch contains the committed source/docs. Ignored artifacts/dx340-checkpoint.bundle and checkpoint-manifest.json are refreshed together and verified by a separate local clone. They are a recovery copy for this PC; no development relocation is required. APKs, logs, tools and the signing key are separate from the Git bundle. Rebuild and verify the manifest after code/package changes rather than treating an old package as current source.

Only DX340 d is currently available over USB. Earlier JIMMYAH native pairing/approved sessions/fresh revoked denial retain their recorded scope; intermittent failures/live-revocation timing remain open. DESKTOP-T9ICUE4 started this resumption unpaired, so its own native consent/protocol results must be recorded separately. Current native re-pairing confirmation is pending in this chat; direct routine desktop/DX340 testing is authorized. The computer-use helper cannot target the ShellExperienceHost picker; matching-code/security confirmation remains manual. Last Android dump lists JIMMYAH only, and targeted WinRT cleanup verified this PC pairedAfter=false. Separate Android/iPhone, two-controller handoff and full source/latency/reliability acceptance remain pending. See test-results/2026-10-29-authenticated-windows.md, test-results/2026-10-29-github-checkpoint-resume.md and windows-ble-diagnostics.md.

Mac/Xcode is required later to compile/sign/validate the iPhone code. mac-continuation.md documents that platform-specific work while this Windows checkout remains the main development workspace. Full project scope/remaining evidence is in completion-audit.md and phone-reliability-runbook.md.
