# 26 December 2026 · Long offline lyrics and the 09:54 recording

**Verified on the DX340 and Pixel 9a.** The second Bluetooth reader timed out on the long file before this change. Both readers received the correct file on the repeat. With Lyrics open, the Pixel followed items 7 → 8 → 9 without reopening the reader. Its elapsed time was within one second of Mango in all 88 readable comparisons. Five incomplete pairs are excluded. **The physical iPhone and Watch still need an update and testing on the Mac.**

[Redacted measurements](2026-12-26-long-lyrics.json) · [Earlier simultaneous reads, stale time and missing file](2026-12-26-concurrent-lyrics.md) · [Next Apple checks](#apple-devices)

## Installed Android apps

| Device | Previous APK | Installed APK SHA-256 |
| --- | --- | --- |
| DX340, Android 13, Companion 0.1.0 (1) | `4b238f85…` | `b391220a5d7d81c7dd81bcb5bfdae3e6308d3e90051ff65772283632c9878c65` |
| Pixel 9a, Android 17, Flutter Remote 0.2.0 (5) | 0.2.0 (4), `7a85e969…` | `54ddc04418530405903f6422a0b813945218d00b43ae641b0ad9b87fd68a8a2e` |

Both updates required new BLE code. Before each `adb install -r`, the installed and candidate APKs passed `scripts/verify-android-signing.ps1` and matched the previous original signer receipts. The installed APKs matched the new digests. Existing approvals worked. Compare the Companion by digest because its version label is unchanged. Do not reinstall these builds to repeat the test.

Both devices had USB power. Wi-Fi was enabled and the Pixel had mobile data enabled. The remotes used Bluetooth and local files without online lyric searches. Strict radio isolation was not tested. ADB was used for UI actions, inspection and comparisons with the public Music files. No volume tests, Apple Music screen reads or changes to pairing, approvals, permissions or storage. No listening or audio quality claim.

## Why long lyrics could fail

The previous fix shared concurrent scans. Delivering the result could still take too long. The nine-minute recording at item 8 has an 18,066-byte local file with 188 timestamps, including 29 blank rests. The first attempt stopped when Mango's Android view hierarchy could not settle. During the next 7 → 8 change the Pixel loaded the right words, but the approved Windows reader timed out at 30 seconds. The player was paused at 38,108 ms. A separate diagnostic with a longer limit could receive the uncompressed file with no competing Pixel request.

| Windows BLE read of item 8 | Request to response | First to last fragment | Fragments | Verified output |
| --- | ---: | ---: | ---: | ---: |
| Earlier build, paused | 28.422 s | 22.250 s | 38 | 18,066 bytes |
| Updated build, paused | 9.750 s | 3.968 s | 21 | 18,066 bytes |
| Updated build, natural change with Pixel reading | 8.781 s | 4.812 s | 21 | 18,066 bytes |

These are individual observations, including setup and scheduling differences. The paused repeats used the same item and position with the DX340 display off. On the updated Pixel the reader at 0:38 / 9:54 showed six matching lines and selected the 37,010 ms cue. The separate Swift replay also selected that cue. The size fell to 7,388 bytes before Base64 and 9,852 bytes after encoding. No text was cut. Keep the normal request timeout.

* Each authorized connection now negotiates `musicLyricsZlib` independently. The Companion compresses a complete public Music lyric file only when the result saves space. Older clients still receive text. The shared lookup remains independent of the negotiated format. Version choices stay bound to their request. The Apple Music screen and version lists are outside this path.
* Both Kotlin and Swift reject incomplete streams, extra bytes, damaged checksums, invalid UTF-8, mixed payloads and output above 40,960 bytes. The phone distinguishes an unreadable transfer from a missing file and offers a local retry.
* This does not supply missing words. The [earlier Apple Music example](2026-12-26-concurrent-lyrics.md) had no matching local copy. For a song with no available copy, choose a matching version in **Find in Music** or use **Lyrics → Add lyrics → Open LRC or TXT file → Save offline** with a file you have. A timed LRC is needed for moving lines. Private downloads were left alone.

## Two natural changes with the reader open

**Physical.** The Pixel and DX340 showed the open reader and Mango during the playback run. Android's media session briefly reported **263,311 ms** on item 8 and **593,380 ms** on item 9, consistent with the outgoing tracks. On each change the first settled Pixel observation at 0:02 showed the new recording and a local read with the previous words cleared. No tap was made to get the next file.

| Queue item | Reader checks | Observations with matching text | Loading without old words | First observed matching text after change |
| --- | ---: | ---: | ---: | --- |
| 7 | 10 | 10 | 0 | Starting song |
| 8 | 21 | 20 | 1 | 0:10, including the 10,500 ms cue |
| 9 | 6 | 5 | 1 | 0:12, eight matching lines |

All 37 observations showed the right title and artist. The selected timestamp advanced through 572,390 ms on item 8 and from 31,731 to 39,722 ms in the final two playing samples of item 9. These are sampled screen states. The checks do not rule out all transient frames between observations. No lyric text or song identifiers are in the measurements.

**Elapsed time.** Separate paired screen captures produced 67 identical second readings and 21 one second apart. Five of 93 attempts lacked two readable values. In the 18-pair series around the reported failure, 16 pairs agreed exactly. Mango 06:50 paired with Pixel 06:49, then 06:51 with 06:50, then both 06:51. The duration remained 09:54. The last paused reading was 00:45 on both devices. The slower UI hierarchy checks above were not used to calculate the clock difference.

**Windows Bluetooth and Swift replay.** The approved diagnostic used its own encrypted, authenticated connection, ATT MTU 517. It requested only handshake, authorization, state and local lyrics. It scheduled its own reads. It received the three files in 6.469, 8.781 and 4.578 seconds. All 1,745, 18,066 and 1,684 bytes respectively matched the public sidecars in memory. The portable Swift model replayed 953 actual frames, 913 messages and 898 accepted timer updates with zero invalid timers. It cleared the previous file twice, decoded 49, 188 and 42 timed rows, and displayed 06:50 for the 410,066 ms observation. Of 93 paired capture times, 87 had both a replay label and a readable Mango clock. 71 agreed exactly and 16 were one second apart. All 18 replay labels around 06:50 matched the Pixel. This exercised neither Apple hardware nor WatchConnectivity.

**Restored state.** Paused at 45,804 ms on item 9. The diagnostic disconnected and the player returned to one subscriber. The first restoration check stopped when scrolling hid the queue summary. After verifying the queue identity and ordering, the Pixel restored the original Mango item 21. Mango 4.1.37 (240) finished paused at 44,797 ms, 1,217 ms earlier than its starting position. Apple Music 7.1.0 (1635) was selected again and remained paused at 33,185 ms. The DX340 display was off. The final inventory agreed with the start except for the two app digests and Mango position. Checks included recorded preferences, bonds, access, permissions, UIDs, Music grant, mount state, radios and route. The SD Card destination, individual Apple downloads and backups were left untouched. We did not open Apple Music to recheck them.

## Local verification on Windows

* Flutter 3.41.4, Dart 3.11.1. Offline locked dependencies, format and analysis passed. 1,578 filtered tests passed with volume cases excluded. The 193 focused tests and 15 presentation tests overlap the suite. The initial long-file test left a three-second timer pending. It now verifies **Last 6:50** after expiry. The shared Android and iOS tests also check a 188-row file during playback and local-only retry for both sources.
* Android. 152 focused results with no failures or skips across core protocol (34), controller (8), source adapters (101) and host (9), including up-to-date tasks. Companion debug, reference Remote debug, Flutter release and Android lint completed. Existing lint warnings remain.
* Windows Swift 6.4.4. The [focused command with zlib](../windows-continuation.md#run-the-swift-protocol-checks-on-windows) passed 33 tests. Without that dependency it passed the 32 other cases. Four synthetic text checks for the new simulator screenshot matcher and 14 Python Mac preparation and transfer tests passed. The iOS build script passed shell syntax checking.
* Separate synthetic restart test. Two Flutter test processes used the real lyric store. An iPhone-sized view chose and saved a bilingual 188-row version for each source. After a fresh process and new handles it reopened the chosen files locally, then used the explicit Watch send action. The portable Swift receiver accepted both, followed changing lines at 06:50 and rejected stale timing. The bridge was simulated. The [earlier real Pixel restart](2026-12-26-concurrent-lyrics.md) used build 4.
* The new debug-only iPhone simulator capture opens Lyrics once, switches recordings, sends a synthetic compressed file through the Swift decoder and checks the visible title and cues. The local widget version substitutes a test channel. The signed Release app contains no simulator probe. Record the new workflow runs separately after the push.

## Apple devices

The last confirmed iPhone 15 Pro (Recover.Me, iOS 27.4) and Series 8 (watchOS 26.6.1) were builds **2 and 6**. They cannot show these updates until installed. Do not infer their current state from a successful Windows run or simulator screenshot.

1. On the authorized Mac follow the [iPhone quick start](../mac-iphone-quickstart.md) and [Watch setup](../apple-watch.md#developer-setup-on-mac). Recheck versions, team, bundle IDs, profiles and device identities. Install the ordinary Flutter Release from `lib/main.dart` with both Runner and LyricsLive **0.2.0 (5)** and Watch **build 7** with its launcher. Keep all data and approvals. No store upload.
2. Open **Player → Mango Player → Lyrics** on both. Repeat the [two request orders and restart checks](2026-12-26-concurrent-lyrics.md#apple-devices) using the updated versions above. Include the original long recording and its neighbors when still available. Test natural changes, an unavailable file followed by a match, and a rapid skip. Compare the live clocks near 06:50, then hide Mango and verify a stale indicator or dash after three seconds. Keep the Watch awake for the first run.
3. Choose a known local version without overwriting an existing save. Restart the iPhone remote, confirm the right version returns offline and use **Send to Apple Watch** once. Verify actual lines and the iPhone source on the Watch. A late delivery must not replace the next recording. Keep strict cellular-off, unplugged continuous sleep, outdoor accessory and other field tests separate.
