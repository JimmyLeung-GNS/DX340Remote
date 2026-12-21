# Automatic handoff when switching devices or AI assistants

The owner’s standing request applies when they stop development to move to another device or AI assistant. It covers Windows, Mac, iPhone and Android. Finish the handoff automatically on `codex/source-recovery-checkpoint` in `JimmyLeung-GNS/DX340Remote`. An explicit pause stays in effect until the owner resumes. Keep active development and handoff separate.

## Before ending the session

1. Stop feature development. Safely finish or stop running commands/agents and record their real outcomes. Do not start extra feature work or tests merely to delay the stop.
2. Update status.md, development-handoff.md and affected evidence/runbooks: completed work, current branch and source revisions, built versus installed packages/hashes, commands/results/failures, actual device state, unknowns, remaining requirements and exact next steps. Preserve user decisions, including shared Flutter UI/native Bluetooth, Mango playback and accepted optional UI modes. Never promote simulated or source-local results to physical phone/audio acceptance.
3. Review intentional changes and exclude signing keys, credentials, private data and unrelated edits. Commit and push the checkpoint branch to the authorized repository. Compare the full 40-character SHA from `git rev-parse HEAD` with the advertised branch from `git ls-remote --exit-code origin refs/heads/codex/source-recovery-checkpoint`. Verify the remote even when the tree is clean. Preserve any newer work. Never force-push. On failure, state the last verified remote commit and keep a local recovery copy.
4. Refresh the existing local bundle/manifest when available. Clearly distinguish tracked GitHub documentation/source from ignored artifacts, packages, raw logs and signing material. List anything needed separately. Never request or upload signing material, accounts or credentials. A new development host can work on source without a private key. An in-place update requires a verified matching signer.
5. Return the repository link, branch, verified commit, separate transfer requirements and the prompt below, inserting the actual checkpoint. Mark the goal paused only for an explicit user pause/stop request where the environment supports it. Do not call the unfinished system complete.

## Destination preparation

| Destination | Resume checks |
|---|---|
| Windows | Reuse or clone the latest handoff branch; inspect local changes, JDK/Android SDK/pinned Flutter, private signing material and connected devices. Read device-continuation.md for this Windows transfer and windows-continuation.md for the previous build recipe, adapting its paths. |
| Mac | Inspect the checkout, pinned Flutter, actual macOS/Xcode, signing/team and simulator/physical iPhone availability. Use mac-continuation.md and mac-iphone-quickstart.md. Do not treat hosted CI as a physical iPhone pass. |
| iPhone or Android | Inspect which repository/execution environment is actually available. A controller phone or chat device is not proof of a desktop build environment. Use an available Windows/Mac build host or existing CI where authorized, and perform only supported device tests. Keep unavailable builds/signing/hardware checks explicitly unverified. |

Do not assume `main` is current. On an existing checkout, inspect uncommitted changes before fetching/switching/updating; preserve newer work. No absolute Windows path is required on other devices. Re-inventory device/OS/app versions and authorization state when testing resumes; saved listening reports are historical evidence, not fresh confirmations.

## Continuation prompt

Replace the checkpoint placeholder with the verified pushed commit in the outgoing reply:

```text
Continue development of DX340 Bluetooth Remote from repository
https://github.com/JimmyLeung-GNS/DX340Remote
Branch: codex/source-recovery-checkpoint
Checkpoint: <verified pushed commit>

Read docs/continue-with-another-ai.md first, then AGENTS.md, CODEX_GOAL_PROMPT.txt,
docs/development-handoff.md, docs/device-switch-handoff.md,
docs/implementation-plan.md, docs/status.md and docs/ui-branding-plan.md
in the current checkout. Follow the latest dated evidence and preserve the
older verified trials and failed or interrupted runs separately.
Inspect the branch, local changes, remote checkpoint, host OS/toolchain,
signing access and connected hardware. Preserve any newer work and adapt
the platform continuation guide to this environment; do not assume the old
Windows paths or that a phone can perform desktop/Xcode builds.
Use background commands, APIs and direct ADB. Leave Windows tabs, focus,
cursor and clipboard alone. Check the devices without routine listening
questions. Preserve approval, volume and Apple Music’s SD Card destination.
Only install for a specific change with a matching signer.

Resume the unfinished implementation and appropriate testing. Preserve the
shared Flutter phone UI with native Kotlin/Swift Bluetooth, Bluetooth-only
control, existing Mango playback, Apple Music-managed downloads and the
accepted optional screen-on/unlocked browsing modes. Keep source-local audio,
simulations, builds and physical phone Bluetooth evidence separate. Do not
claim unverified hardware features work. Read the current handoff test report
and physical runbook before installing or testing controller handoff.

Complete independent work when hardware or signing is unavailable and record
precise next steps. Never request or upload keys or credentials. Whenever I
stop to switch devices or AI assistants, update the evidence, commit and push the
intended changes, verify the remote checkpoint, and give me a fresh continuation
prompt plus any separate transfer requirements.
```
