# Product
<!-- impeccable:product-schema 1 -->

## Platform
adaptive

## Stack
User selected a shared phone interface: Flutter/Dart screens for Android and iPhone, Kotlin Android Bluetooth/foreground service and Swift CoreBluetooth/restoration bridges. DX340 host/source adapters stay Kotlin. Watch stays native SwiftUI. Native phone apps remain parity references.

## Users
The owner controls a DX340 kept in a bag from an iPhone or Android phone.

## Product Purpose
Bluetooth-only control and full browsing while installed Apple Music and Mango remain the playback engines on DX340. Watch controls follow stable phone operation.

## Operating Context
On 16 December 2026 the Windows checkout has a DX340 on Android 13 and a Pixel 9a on Android 17. The Mac build and simulator checks run on hosted macOS. Physical iPhone, local Xcode and Watch are unavailable here. Recheck devices at each handoff.

After setup the owner wants to leave the player in a bag. The primary path is to open Remote on an approved phone and use Player. Companion’s window can close while its Bluetooth service remains enabled. An intentional Stop or Disconnect stays in effect. If firmware ends the service, reopening Companion should restore enabled phone control without another approval. Keep one deliberate choice for transferring control between phones.

## Capabilities and Constraints
Follow AGENTS.md and docs/implementation-plan.md. No everyday network dependency, root, firmware changes or private Apple downloads. Preserve Mango. Real source capabilities must be measured. User confirmed native system appearance and simpler connection/setup. One Connect guides permission, discovery and local approval. Optional Mango and Apple screen browsing depends on each version, service grant and awake/unlocked source context. A saved preference alone cannot prove availability.

Wider DAP support is a future direction, not a universal compatibility claim. Current Android minimum is API31; the measured DAP is DX340 and current source adapters target Mango/Apple Music. Personal Google Play distribution is a feasibility direction; account creation, payment and uploads are separate owner actions. Keep the original development signing identity for current device upgrades.

## Evidence on Hand
docs/device-inventory.md, docs/capability-report.md and dated docs/test-results reports track measured evidence. Actual Pixel-to-DX340 protected connection, saved-grant reads/Disconnect cleanup and separately scoped owner-audible source selections are recorded with their exact package hashes. Do not transfer older audio proof to a later package. Full radio interoperability, physical iPhone, uninterrupted display-off operation, range, battery, audio quality and whole-product acceptance remain incomplete. docs/status.md is the current checkpoint; builds and simulator/export previews prove only their declared scopes.

## Accessibility & Inclusion
Large native playback targets, scalable text, screen-reader labels and explicit disabled/error states.
