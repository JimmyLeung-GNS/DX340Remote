# DX340 Bluetooth Remote

## Connect from your phone

* **Once per phone** — Turn on Bluetooth and open Companion on your player. Tap **Set up first phone** or **Set up a new phone**, then **Connect** on Remote’s Player screen. Check the system pairing prompts and approve the identified phone on the player. The phone finishes setup automatically.
* **Everyday use** — When Companion is ready, press **Home** or **Back**, or choose **Keep running in background**. You can turn off the display. Open Remote to reconnect to your approved player. No Wi-Fi, hotspot, PC or cloud service is required for playback control. The connected-device notification shows the Bluetooth state.
* **If Android stopped Companion** — Reopen it once. A DX340 Recents swipe can forcibly stop the app and remove optional accessibility access. Use Home, Back or the background button. If just the Mango folders remain unavailable, see [browsing access](docs/connection-guide.md#browsing-and-playback). Leave Remote open while the player starts. It can wait up to three extra minutes. If it has stopped waiting, reopen Remote or tap the saved player. **Disconnect** and **Cancel connection** pause automatic reconnection. **Stop phone control** on the player stays off until you enable it again.
* **When changing phones** — An already approved phone can explicitly take control. Disconnect the current controller first to enroll a new phone. Music stays in the existing player app.
* **Browse from the phone** — Choose Internal storage → Music once in Companion. Remote can list that folder with the player asleep. In Library, choose Music or Apple Music and scroll. Downloaded Apple Music starts with Playlists. Optional covers are saved on the phone as you browse. Lyrics depend on the current song.
* **What needs the screen** — Playing a Music file through Mango or browsing Apple Music uses the installed source app. You can let an approved phone wake a swipe-only player for those requests. A secure lock or music-app prompt may need you. See [setup and cover storage](docs/connection-guide.md#browsing-and-playback) and [the DX340 trials](docs/test-results/2026-12-17-street-library.md).

[Everyday connection guide](docs/connection-guide.md) · [Physical test results](docs/test-results/2026-12-16-connection-recovery.md) · [Use an iPhone without the App Store](docs/iphone-without-app-store.md) · [Development status](docs/status.md) · [Resume development](docs/development-handoff.md)

On the DX340 and Pixel 9a, all 20 nearby cold launches with the stronger Bluetooth advertisement connected on the first attempt in 1.016–2.062 seconds. [The comparison](docs/test-results/2026-12-16-connection-recovery.md#finding-the-player-with-companion-closed) covers those builds and the earlier delays. Battery cost, actual bag distance and iPhone Bluetooth still need physical tests.

## Earlier checkpoints

Current31 October checkpoint: read [status](docs/status.md) for authoritative installed packages, evidence and live jobs; older dated summaries below retain their original scope. Shared Setup uses one Connect with remembered approved players and automatic local-approval observation. [Connection guide](docs/connection-guide.md), [installation](docs/installation.md) and [phone acceptance](docs/phone-reliability-runbook.md) distinguish new enrollment from saved-grant reconnect. Original icons are implemented; physical iPhone, full source/audio/reliability and Watch acceptance remain open.

Latest30 October: current native iOS and shared Flutter iOS simulator workflows both pass at source587ea78 (Swift9/Flutter46/builds/captures/restoration). Physical PC framing tests now reject four malformed/partial groups and recover without losing authorization; Windows45 software tests pass. App bytes remain6c... companion/111... phone, sources paused37. [Evidence and remaining scope](docs/test-results/2026-10-30-pc-framing-faults.md). Both real phone Bluetooth paths and full acceptance remain open.

Latest30 October: one refreshed-folder selection (page3 虹 / AAA) is owner-confirmed audible on companion6c390636..., then paused. Shared phone111a29f8.../source587ea78 now keeps assisted Mango selection pending for30s; native selections/ordinary controls retain12s. Controller build/lint151 aggregate JVM tests and Flutter46/release/lint pass. Prior shared iOS artwork sourcead44610 now passes build/launch/captures; new587 native Mac passes Swift9/build/launch/captures, and shared Mac41061727005 passes Flutter46/builds/captures/ordinary restoration. [Evidence and limits](docs/test-results/2026-10-30-assisted-reply-budget.md). Full phone Bluetooth and response/reliability/signing/SD/Watch acceptance remain open.

Latest30 October artwork fix: a real PC transfer exposed the10-second total reassembly limit. Kotlin/Swift/Python now permit bounded progress (10s idle/60s total), with a separate artwork reply budget. Two retained failures are followed by verified Mango/Apple public-artwork checksum/duplicate/expiry/recovery reads. Current companion6c390636... and shared phone14d08e14... build/lint with native150/Flutter46; Windows41 and native hosted Swift8 checks pass. Physical phone BLE, artwork scheduling latency and full acceptance remain open. [Current evidence](docs/test-results/2026-10-30-artwork-progress.md).

Latest30 October checkpoint: physical paused checks on96... now reject renamed/removed fixture files and stop on Home/source change; two saved-approval Windows BLE sessions pass. Current original-key debug companion7aee0f7e.../source7b50383 fixes bounded asynchronous listening receipts; build/lint147, five receipt software checks and page3 preparation12.709s pass. Both players remain paused37; no new audio or phone pass, response targets remain unmet. [Current evidence and next checks](docs/test-results/2026-10-30-mango-refresh-final-paused.md).

30 October file-change fix: Mango can keep an old visible filename after a USB rename. Assisted folder playback now reopens and revalidates the source folder before dispatch. Staged probes reject renamed/removed generated files; final companion96a669eb.../source7e95900 passes later-page preparation in12.551s without playback. This misses responsiveness acceptance; new-path audio, rescans/SD and both phones remain pending. Generated fixtures are removed and PC approval preserved. [Evidence and limits](docs/test-results/2026-10-30-mango-folder-file-changes.md).

30 October pagination fix: actual Mango browsing reaches all30 fixture positions across six pages, including a separately owner-confirmed audible last-page selection after a retained metadata delay. The fixture is removed; original files remain. Companion068c39ec.../source5491be7 builds/lints with147 JVM tests. [Failures, correction and scoped evidence](docs/test-results/2026-10-30-mango-playlist-pagination.md). Physical phones, responsiveness, wider playlist/SD/rescan/reliability/signing/Watch acceptance remain open.

30 October playlist update: optional assisted existing-playlist browsing passes local navigation/stale-token checks and two separate offline Mango/AMP15 audible selections on d2c24a52.... The authorized test playlist was removed and original files retained. Final46c49572... adds physical popup rejection/recovery and builds/lints with143 JVM tests; audio remains scoped to the preceding build. Native proofs now include album descriptions. [Evidence and remaining tests](docs/test-results/2026-10-30-mango-playlists.md). Physical phone BLE, longer playlists, SD/rescan, signing/reliability and Watch acceptance remain open.

30 October native boundary run: all20 selected native locations have source-state and owner audio confirmations on companion7129c307..., including All Music first/last and later-page Album rows. Intro/ending clips, two delayed snapshots and helper revisions limit this result; full file/format/playlist/phone acceptance remains open. [Complete native matrix evidence](docs/test-results/2026-10-30-native-mango-matrix.md).

Latest Mango fix: native Album selection exposed an item-index mismatch. The pinned dispatch correction builds/lints with126 JVM tests; the new companion7129c307... has separate user-confirmed experimental and production native-album playback of 白日夢. Existing20-folder evidence remains on the earlier companion. [Correction and verification](docs/test-results/2026-10-30-mango-native-id-correction.md); full phone/native matrix remains incomplete.

30 October resumed checkpoint: local Android build/lint120 JVM tests and shared Flutter analysis46 tests/release/lint pass. [hosted Mac run41026103457](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/41026103457) **PASSES** at source a89043ceb7dea7941cbb064e109a2744e766a197: all18 preparation/checkpoint guards execute without skips; actual Mac preflight and isolated native/shared simulator builds, launches and capture matchers pass. Hosted macOS26.6.2/build25G83, Xcode26.6/build17F113, Swift6.3.3; selected iPhone Air/iOS26.5 simulator. Native Swift5 tests and shared Flutter46 tests pass. Ordinary shared app is restored after the explicitly synthetic captures; inspected restored/native screenshots show the expected Bluetooth-unavailable state. No physical iPhone is attached and no signed-device build/install, phone BLE or audio acceptance is inferred. JIMMYAH is owner-approved for development; a fresh saved-grant read reconnect passes and the PC is disconnected without revocation. Read the [resumed report](docs/test-results/2026-10-30-resumed-mac-provenance.md).

Development beta: Kotlin DX340 companion and a shared Flutter Android/iPhone interface over native Kotlin/Swift Bluetooth components, sharing BLE protocol v1. Native reference clients are retained during physical parity verification. Music continues through the installed Mango Player or Apple Music on DX340. Everyday control has no Wi-Fi/cloud path.

Current controller checkpoint04b04aa adds explicit handoff between already approved controllers. Native build/lint120 tests, Flutter analysis46 tests/release/lint and hosted native/shared iOS builds/launches pass (Swift5/shared46). One Windows approval-denial smoke test passes on the candidate, then the earlier listening companion is restored; physical two-phone handoff remains **NOT TESTED**. Installed companion04846d60... and shared phone23c536e7... have separate evidence scopes. Read the [handoff test report](docs/test-results/2026-10-29-controller-handoff.md) and [physical runbook](docs/controller-handoff-runbook.md). Full system/phone reliability/Watch acceptance remains incomplete.

The earlier Mango listening baseline passes108 native tests/build/lint and adds bounded native Mango page caching, verified with read-only DX340 probes. Its recorded package pair was companion04846d60.../phoneb12f83e4.... Shared phone source c24be4c retains42 Flutter tests/release/lint and [iPhone simulator CI40857287517](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/40857287517). Earlier20 offline Apple audio confirmations span mixed builds/four rejected attempts; they are source-local evidence. Twenty Mango file selections across five album folders (11 WAV/9 FLAC) are also user-confirmed audible, including two later-page files;21 attempts retain one diagnostic title mismatch. These are local adapter results. Physical phone BLE, native playlists/SD/wider formats/reliability and Watch remain incomplete. See [current status](docs/status.md), [cache report](docs/test-results/2026-10-29-native-page-cache.md) and [Apple listening matrix](docs/test-results/2026-10-29-apple-listening-matrix.md) and [Mango listening matrix](docs/test-results/2026-10-29-mango-listening-matrix.md).

The last verified Windows workspace is `C:\GitHub\DX340Remote`, branch `codex/source-recovery-checkpoint`. Start with [development handoff](docs/development-handoff.md), then the [Windows](docs/windows-continuation.md) or [Mac](docs/mac-continuation.md) guide as applicable. Adapt paths and toolchain to the destination. The local Git bundle/manifest are separate recovery files and are not included in a GitHub clone.

**Device-switch workflow:** development has resumed on JIMMYAH; the earlier move checkpoint remains recorded. Every future stop to switch Windows/Mac/iPhone/Android devices automatically includes updated evidence/handoff notes, a verified commit/push and a continuation prompt. Read [automatic device handoff](docs/device-switch-handoff.md); the prior Windows path is historical context, not a required destination.

## Build and launch checks

Shared phone UI (Flutter 3.41.4): `./scripts/build-phone.ps1` on Windows, or `sh scripts/build-phone-ios.sh <iPhone-simulator-UDID>` on Mac. Migration and physical acceptance steps: [shared phone migration](docs/shared-phone-migration.md). The commands below build the companion and native reference clients.

```powershell
./scripts/build-android.ps1
./scripts/verify-android-launch.ps1 -Serial <adb-device-serial>
```

Packages and evidence are generated in ignored `artifacts/`. Launching the remote on DX340 checks Android installation/UI only; a separate phone is required for controller Bluetooth testing.

For the shared iPhone app, follow [Mac/iPhone validation](docs/mac-continuation.md) and use `phone/ios/Runner.xcworkspace` for physical signing. The commands below exercise the retained native Apple reference client on a Mac with Xcode:

```sh
sh scripts/build-apple.sh
xcrun simctl list devices available
sh scripts/build-apple.sh <iPhone-simulator-UDID>
```

The second build command installs/launches the native reference app in the selected simulator and captures evidence. The [Apple CI workflow](docs/continuous-verification.md) documents its unsigned verification. `apple/DXRemote.xcodeproj` remains the native reference project; the shared phone app is the canonical interface. Simulator launch cannot establish BLE compatibility.

## Source support so far

- Mango exposes a native library with a user-confirmed selected-track test. Its separately accepted optional screen-on/unlocked folder service has now selected a WAV and a FLAC file, each user-confirmed audible through Mango on AMP15 phone out. Native albums/songs remain available. Full20-track/SD/rescan/playlist/phone and reliability acceptance remain open; [folder test evidence](docs/test-results/2026-10-29-mango-folders.md) separates actual service, simulated component and phone results.
- Apple Music denied the tested direct browse interfaces. The user accepted optional screen-on/unlocked UI-assisted browsing. The actual companion service has returned downloaded albums/songs and selected a song with matching observed playing state. This does not pass phone/BLE or the full offline selection matrix. The mode is pinned to tested Apple Music 6.5.3/code1599.
- Output volume stays disabled until verified against the actual amplifier output.

Use [installation instructions](docs/installation.md), [capability findings](docs/capability-report.md), [acceptance matrix](docs/compatibility-matrix.md) and [protocol specification](protocol/specification.md). Physical, simulated and source-only results are recorded separately. Project constraints are in AGENTS.md and docs/implementation-plan.md.
