# Mac build and iPhone validation

**27 December 2026.** [Start with the phone 13 and Watch 11 checks](test-results/2026-12-27-slow-lyrics.md#physical-apple-checks). Verify installed versions first. The current shared iPhone app and LyricsLive target 0.2.0 (13). Watch and launcher target 0.2.0 (11). Repeat the physical timer, dialog, sleep, restart and Watch delivery checks with the existing personal signing setup. Keep the owner’s approvals and data.

**26 December 2026 · 21:54 HKT.** [Use the current physical checklist](test-results/2026-12-26-interrupted-reader.md#physical-apple-checks). Check installed versions first. Target **0.2.0 (11)** for the shared iPhone app and LyricsLive, **0.2.0 (10)** for Watch and launcher. Test leaving the app just after opening Lyrics and compare timers on long files. Keep simulator results separate.

**26 December 2026 · 20:34 HKT.** [Start with the latest physical Apple checklist](test-results/2026-12-26-mango-wake.md#physical-apple-checks). Use **0.2.0 (10)** for the normal `lib/main.dart` iPhone Release, LyricsLive, Watch and launcher. [Inspect installed builds](mac-iphone-quickstart.md#check-the-installed-builds-first) before and after an in-place update using the existing app identifiers and team. Last verified phone and Watch builds were 2 and 6. Earlier numbers below are historical.

**26 December 2026 · 18:52 HKT.** Follow [the current build 9 physical checklist](test-results/2026-12-26-reader-recovery.md#physical-apple-checks) first. [Read back the installed versions](mac-iphone-quickstart.md#check-the-installed-builds-first). Last confirmed iPhone build 2 and Watch build 6 predate the fixes. Personal build 9 targets are the normal Flutter Release, LyricsLive, Watch and launcher. Keep existing identities, teams, app data and approvals. The installation numbers below describe older checkpoints.

**26 December 2026 · 12:24 HKT.** Start with [the current clock and saved lyric checks](test-results/2026-12-26-clock-refresh.md#apple-devices). Use the normal iPhone Release from `lib/main.dart` and LyricsLive **0.2.0 (6)** plus Watch **build 7** and launcher. The last confirmed Apple devices run 2 and 6. Preserve the signing team, bundle IDs, data, approvals, permissions and music. No volume tests, online searches, automatic Apple Music screen reads or store uploads. Older versions below are historical.

**26 December 2026 · 11:09 HKT.** Start with the [long lyric transfer and Apple device checks](test-results/2026-12-26-long-lyrics.md#apple-devices). The DX340 now has Companion `b391220a…`. The last confirmed iPhone and Watch were builds 2 and 6. Use normal iPhone Release and LyricsLive **0.2.0 (5)** and Watch **build 7** with its launcher. Preserve team, bundle IDs, data, approvals, permissions and downloads. No volume tests, online searches, automatic Apple Music screen reads or store uploads. The earlier versions below are historical.

**26 December 2026 · 09:54 HKT.** Use [the current Apple device checks](test-results/2026-12-26-concurrent-lyrics.md#apple-devices) before the older instructions below. Keep the existing approvals, signing team, bundle IDs, app data and downloads. Verify the installed versions. The last confirmed iPhone and Watch are builds 2 and 6. Prepare a direct update to the normal iPhone Release with LyricsLive **0.2.0 (4)** and Watch **build 7** with its launcher. The DX340 already has Companion `4b238f85…`. No volume tests, online searches, automatic Apple Music screen reads or store uploads.

**24 December 2026, 20:30 HKT.** [Watch build 4](test-results/2026-12-24-watch-pairing.md#watch-build-4) installed and launched wirelessly with its previous approval. The DX340 now runs [Companion `bba400f2…`](test-results/2026-12-24-watch-pairing.md#third-shared-companion-installation). Live volume changes worked with both remotes connected. Leave the existing iPhone connected when opening the Watch. A real link loss can still require a short reconnect.

**24 December 2026, 16:48 HKT.** [Watch approval and control passed](test-results/2026-12-24-watch-pairing.md) on the Series 8. Preserve the saved controller. Use the [Watch guide](apple-watch.md#if-you-already-approved-this-watch) and the latest physical record for the wrist-down update. The request to repeat first approval below is historical.

**23 December 2026, 19:45 HKT.** The [iPhone update and both Apple Music lyrics checks](test-results/2026-12-23-iphone-volume-apple-lyrics.md) succeeded. The [Series 8 app](test-results/2026-12-23-apple-watch.md) installed and launched directly. Resume with [first Watch approval](apple-watch.md#first-connection) after the iPhone releases control. Keep all apps installed. The Swift tests and an iOS build covering the newer shared Watch changes remain open. Check the [current handoff](development-handoff.md) before using any older instructions below.

## Earlier Mac setup

**22 December 2026, 19:44 HKT.** Resume from [the device switch](test-results/2026-12-22-player-volume.md). Companion already serves the full player scale. The pending install is the shared Flutter phone app. Check the pushed phone verification result, local build inputs, paired device and existing team profiles before a direct update.

30 October2026: the primary development checkout is moving to another Windows PC. Read device-continuation.md for the GitHub/portable source checkpoint, signing-key boundary and exact new-session prompt. The Mac remains the Xcode/signing/physical-iPhone execution host.

For a new checkout, use the published handoff branch and compare HEAD with the outgoing prompt:

```sh
git clone --branch codex/source-recovery-checkpoint https://github.com/JimmyLeung-GNS/DX340Remote.git DX340Remote
cd DX340Remote
git rev-parse HEAD
git status --short
```

Preserve local changes before updating an existing checkout. General automatic handoff rules are in device-switch-handoff.md; this guide and device-continuation.md describe the current platform-specific workflow.

The complete staged commands are in mac-iphone-quickstart.md. Start with:

```sh
python3 scripts/mac-iphone-tests.py preflight
```

The runner inventories actual Mac/Xcode/SDK/Flutter versions and device identifiers, then supports an explicitly selected simulator, signed ordinary shared-device build, and explicit install/launch. It creates committed-source worktrees and separate evidence folders, preserves previous output, checks simulator/fixture/identity/signature boundaries and uses bounded command lifetimes. It does not sign in, change global tooling, automatically provision accounts or pretend a simulator is a physical phone.

Current preparation verification is Windows software scope: five runner guards and four checkpoint-integrity checks pass; running preflight on Windows refuses Apple execution with NEEDS_MACOS_XCODE. No current Mac build, signed iPhone installation or phone BLE acceptance is claimed. Historical hosted Apple workflows at04b04aa retain their unsigned simulator scope. The reported iPhone OS27.2 still needs exact model/build inventory and actual Xcode compatibility validation.

Use the ordinary shared Flutter app for physical tests; the native reference remains in apple/. Both use the same bundle ID, so the simulator runner tests the reference first and shared ordinary app last. Native screenshot fixtures must not be installed as the physical remote. Complete phone-reliability-runbook.md/controller-handoff-runbook.md and record source observations separately from human audio confirmation.

Installed DX340 baseline is04846d60.../ordinary phone23c536e7...; current Windows candidates5e1d6e0c.../2d42728f... remain uninstalled. Earlier twenty Mango folder confirmations, mixed-build Apple confirmations and native Album635/All Music500 metadata remain separately scoped. Current full-native build evidence is120 tests, Flutter46 and diagnostic23, not the older86/32/19 records. Native metadata caching is now wired into SourceRegistry; earlier standalone-index wording describes a preceding implementation.

Latest user preference is to keep PC controller access. Last verified state was an authenticated retained OS bond with companion approval revoked; restoration has not been verified after that preference changed. Keep any restored grant, disconnect its live transport during first iPhone enrollment on the installed single-controller host, and preserve each controller's separate identity. Do not make another PC or key-transfer request an unnecessary dependency for Mac/iPhone preparation. Android private keys remain outside Git/archive; Apple signing uses the selected Mac team separately.

Full P0-P9/T01-T18 acceptance, native Album/playlist/SD/rescan/volume/audio-quality/background/range/battery/walking/two-controller and later Watch remain open. The same checkpoint contains the Windows source/debug tools and runbooks; synthetic/build success cannot fill those physical rows.
