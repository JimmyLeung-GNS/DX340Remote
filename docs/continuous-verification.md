# Development verification on GitHub

## 16 December 2026 · Phone and native evidence

At `1be2731` the [shared iOS check](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723055996) passed analysis and 150 Flutter tests. The hosted Mac recorded 26 simulator images including the ordinary app, sample states, report share sheet and restored app. [Native verification](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723055983) passed 32 Swift tests and recorded six images. [The device build](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49723060066) produced the separate encrypted archive for personal installation. The local unsigned IPA matched the recorded digest. These builds include the longer wait for a saved player. Physical iPhone Bluetooth and signing remain open.

See [builds, failures and hardware limits](test-results/2026-12-16-connection-recovery.md) and [run records](test-results/2026-12-16-connection-recovery.json). Windows can launch and check these hosted jobs. No physical iPhone connection, signing or installation has been verified. The public build archive expires. Follow the [local transfer and signing workflow](iphone-without-app-store.md) for another receiving computer.

## Shared iPhone builds from Windows

### Simulator fixture isolation

[Run 49644399793](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/49644399793) hit the 45-minute limit after the 124 Flutter tests and 24 screenshots, during the native export probe build. The partial captures do not prove export or restoration. To remove three repeated simulator builds, `scripts/build-phone-ios.sh` now launches one Debug presentation binary in a new process for each allowlisted mode. Volume, browsing, handoff and setup still use separate read-only bridges and the same readiness checks. An unknown mode fails closed. The native report export remains a separate binary. The EXIT handler rebuilds and relaunches ordinary `lib/main.dart`. Test targets never enter the device package.

The [shared verification workflow](../.github/workflows/phone-verification.yml) runs the simulator checks for relevant pushes. Its manual **recipient** input optionally selects a separate device Release build. See [the transfer instructions](iphone-without-app-store.md#build-a-new-copy). The public certificate never provides signing access. The local private key and decrypted IPA must remain outside Git.

The device job verifies the ordinary Flutter target, iPhoneOS metadata, arm64 binaries and Bluetooth declarations before returning only an encrypted IPA and receipt. The simulator job runs separate Debug presentation fixtures and restores the ordinary app. Device and simulator jobs have separate concurrency groups. The full capture pass at `1d9547d` took 29 minutes 44 seconds, close to the former 30-minute limit. The shared simulator budget is now 45 minutes, and the staged Mac job combining both suites has 60 minutes. Device signing, installation and physical Bluetooth still require their own evidence.

## Earlier verification

Latest30 October: [Mac preparation run41026103457](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/41026103457) passes on source a89043ce.... Its separate apple-preparation.yml workflow executes all18 provenance/checkpoint guards without skips, inventories the hosted Mac and runs native/shared simulator builds through mac-iphone-tests.py in a detached source worktree. Native Swift5 tests, shared Flutter analysis46 tests, ordinary builds/launches, explicit synthetic captures and ordinary restoration pass on iPhone Air/iOS26.5. The first run41025491643 failed cold-SDK preflight; the corrected bootstrap and retained failed result are documented in [resumed evidence](test-results/2026-10-30-resumed-mac-provenance.md). Artifact12964776709 expires6 November; the tracked report retains its source/version/hash/scope. No signing, physical phone, BLE/audio or stability acceptance follows from these CI results. Older workflow counts/results below describe their historical checkpoints.

The user authorized public publication at https://github.com/JimmyLeung-GNS/DX340Remote. This enables a development-only Apple build path without access to the user's Mac. Everyday music control remains direct BLE; no CI service participates in it.

.github/workflows/apple-verification.yml uses GitHub's standard macos-latest runner only when the repository is public. GitHub documents standard hosted runners as free for public repositories. [Runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). No larger/paid runner, subscription, signing account, provisioning profile or secret is configured.

The workflow pins official checkout/upload actions to resolved release commit hashes, grants read-only repository permissions and disables persisted checkout credentials. It selects an available iPhone simulator, records Xcode/macOS/runtime inventory, runs shared Swift tests, builds the native app unsigned, installs/launches it, captures processes and a screenshot, and saves small evidence artifacts for3 days. No app-store upload or signed iPhone package is produced.

The Debug build defines DEBUG explicitly so launch arguments select the actual native screen for capture. The script captures all4 disconnected screens, Player dark and largest-text dark after fresh launch. Native Vision recognition waits for the expected heading and4 tab labels before accepting each image; it does not test taps or a Bluetooth connection. Inspect actual run conclusion, logs and pixels before claiming a pass.

Final source412b87a run40699505189 passed Swift3 tests/build/launch/captures. The independent reviewer scored3 listed rendering fixes resolved, without whole-product acceptance. See test-results/2026-10-28-ios-simulator.md. A queued run, generated project, simulator success or BLE API availability does not verify physical iPhone/DX340 Bluetooth, authorization, background operation or audio. Exact iPhone OS/build compatibility and signing still require the real device/Mac.

The workflow runs on relevant source pushes/PRs and can be manually dispatched once present on the default branch. If Actions is unavailable/disabled, retain scripts/build-apple.sh as the user-run Mac path; do not change account/billing settings automatically. Actual run results belong in docs/status.md and test-results/.

## Shared Flutter phone verification

.github/workflows/phone-verification.yml builds the canonical shared phone UI separately from the SwiftUI reference workflow. It clones official Flutter3.41.4 and checks full revision ff37bef603469fb030f2b72995ab929ccfc227f0; dependencies are lockfile-enforced. No third-party BLE plugin, signing credentials or paid runner is used. The Kotlin host/native BLE and Swift CoreBluetooth code remain local to the apps; GitHub is absent from everyday control.

scripts/build-phone-ios.sh bootstraps the SDK before parsing machine-version JSON, runs Dart analysis/9 tests, builds the actual unsigned Flutter Runner.app and installs/launches it. It captures four disconnected destinations and Player dark/largest-text. After OCR readiness it waits1second for a second ready frame to avoid startup fades. Debug captureTab selects an actual screen; it introduces no fake source/connection.

First run40709897412 failed before compilation because first SDK bootstrap output polluted version JSON; fixed. Run40710376259 built/launched at b1fdf4c but was cancelled during capture when superseded. Run40711487461 built/launched all screens at24d0484 but failed the final largest-text gate: Cupertino tab labels actually collided. Fixed-height native tab sizing now matches CupertinoTabScaffold while body content still scales. Final corrected run40713390473 SUCCEEDED at5f31f5d: analysis/9 tests/unsigned build/install/launch and6 two-ready-frame captures. Independent Android and iPhone reviewers returned ship for their supplied disconnected-state matrices only. Physical connected/interaction/stability acceptance remains open. Native reference run40710376253 also passed after native connection timeout/stale-callback safeguards.
