# Watch volume after an iPhone change during sleep

**Passed on physical devices, 25 December 2026.** The Watch displayed **34** and then **35** automatically on two separate wakes. Each volume change occurred after the Watch reported idle and before it requested a fresh state. Neither wake required a manual refresh or reconnect. This closes the missing hardware check from the [24 December trial](2026-12-24-watch-pairing.md#watch-return-with-the-phone-still-connected).

## Tested versions

| Device | Installed app |
| --- | --- |
| DX340, Android 13 | Companion 0.1.0 (1), APK SHA-256 `866ffd2dabcac1a4fdc82dfcfa69a7ef01dc288fd8d115c1152d11c5b3aec8b4` |
| Recover.Me, iPhone 15 Pro, iOS 27.4 | DX340 Remote 0.2.0 (2) |
| Apple Watch Series 8, watchOS 26.6.1 | DX340 Remote 0.2.0 (4) |

The Mac checkout advanced to [4bd117e](https://github.com/JimmyLeung-GNS/DX340Remote/commit/4bd117eb5de9826d76936b6e91067009b9eab65c) before testing. The installed builds were retained. Watch build 5 and the newer Companion candidate in the [Windows handoff](2026-12-25-device-switch.md) did not participate. GitHub's [Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51765154851), [phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51765154852) and [Mac preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51765154863) checks passed for that source revision.

## Evidence

The iPhone was already connected at wired volume 35. The stored Watch value was also 35, but initially referred to a different track and output. After opening Remote on the approved Watch, the player recorded its authorization and both clients matched the current track, source session, position, volume and output. An early reported tap had no matching volume write and was excluded. The iPhone was subsequently observed locked. After unlocking it and reopening Player, its reading refreshed at 35.

The owner used the iPhone app's on-screen buttons with the Watch wrist down and reported the numbers visible on wake. The DX340 supplied the following event times in Hong Kong time. Each `WATCH_READ_FULL` means Companion returned a full player state. The gap between the write and that event includes time spent asleep.

| iPhone action | `WATCH_IDLE` | DX340 audio write | `WATCH_READ_FULL` | Watch display and new saved reading |
| --- | --- | --- | --- | --- |
| − from 35 | 18:29:02.038 | 18:29:12.021 → 34 | 18:29:33.297 | 34 automatically |
| + from 34 | 18:29:37.978 | 18:30:09.656 → 35 | 18:30:14.593 | 35 automatically |

* **Downward change.** Before raising the wrist, the iPhone and DX340 read 34 while the Watch still held its 18:28:59 reading of 35. The Watch saved 34 at 18:29:35.
* **Return to the original level.** The iPhone recorded 35 at 18:30:09. A Watch file read spanning the wake returned the earlier 34. The following read confirmed a new 35 saved at 18:30:16. File timestamps come from the client devices and do not measure screen latency.
* **Connection and playback.** Both approved remotes stayed connected during the measured changes. No new authorization, disconnect, missed reply or service restart appeared between either idle signal and its full reply. Apple Music 7.1.0 (1635) stayed paused at 30,737 ms and Mango Player 4.1.37 (240) at 118,287 ms. Wired volume ended at 35.

## Method and limits

Used the [shared control procedure](../controller-handoff-runbook.md) with passive USB observation of the DX340. Compared Companion event labels and authorized peers against Android audio history, stream level, media sessions and records read from each app with `xcrun devicectl`. No UI Automator screen dumps, synthetic key events, device resets or new pairings. The owner identified the issuing phone and confirmed the screen state and visible result. The player independently supplied the write order and values.

All five approvals, eight Bluetooth bonds, six checked preference files, runtime grants, enabled services, radio settings and storage mounts matched the baseline. No media, output, download settings or backups were edited. Player Wi-Fi remained on. Strict offline use, a reconnect mid-change, other output routes and build 5 remain outside this test. The temporary observer and its private ADB server were stopped.
