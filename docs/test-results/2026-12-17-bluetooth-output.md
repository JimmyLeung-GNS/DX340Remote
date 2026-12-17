# Bluetooth audio and sleeping DX340 · 17 December 2026

[Apple Music and the later sleep check](2026-12-17-saved-covers.md) · [Measured steps and installed APK hashes](2026-12-17-bluetooth-output.json) · [Original street failure and library trials](2026-12-17-street-library.md) · [Everyday controls](../connection-guide.md)

## Physical route changes

**Verified on this combination.** An iBasso DX340 running Android 13, Companion 0.1.0 (host 54) and Mango 4.1.37 (240) streamed audio to a Windows 11 PC using Intel Wireless Bluetooth. A Pixel 9a running Android 17 and Remote 0.2.0 (phone 23) controlled Mango over BLE at the same time. The PC was an independently paired [Windows Bluetooth audio receiver](https://learn.microsoft.com/en-us/windows/apps/develop/media-playback/enable-remote-audio-playback). Its controller access was left alone. No new pairings were made.

The first three trials used **OPENING VTR** by AAA in WAY OF GLORY. The fourth used **MAGIC**, the next track in the same queue. On disconnect, Mango went to Stopped and reset its position to zero. On each attempt the Pixel showed **Restart** and explained that playback would begin again. A single tap started the right track. We confirmed the phone’s Playing state and Pause control, the Mango session and a subsequent nonzero paused position. No local player interaction, unlocking, Refresh, volume command or second attempt was needed.

| Trial | When the PC connected | When the PC disconnected | Restart to confirmed reply | Position after phone Pause |
| --- | --- | --- | --- | --- |
| 1 | Paused, then Play and Pause from Pixel | Paused at 14,269 ms | 2,986 ms | 3,431 ms |
| 2 | Paused, then Play from Pixel | Playing | 2,936 ms | 5,993 ms |
| 3 | During playback from Pixel | Playing | 2,900 ms | 5,833 ms |
| 4 | During playback after the background test | Playing | 2,951 ms | 5,993 ms |

* Over trials 1–3 the same phone report grew from 33 to 43 entries. All ten new commands were successful Mango `SET_PLAYING` requests with observed results. No eviction, further connection event, `GET_STATE` or volume request in this interval. Restart times include a deliberate check for a stable session. They describe delivery of the confirmed reply to Remote. They do not measure audible latency.
* The DX340 changed its output reading from **36** on headset (4) to **50** on Bluetooth A2DP (80) and back to **36**. The Pixel reflected each route’s number. The player remained off-screen, with the same Android wake and sleep timestamps. Each recorded checkpoint had the same app processes and a single GATT server connection. Apple Music 7.1.0 (1635) stayed paused at 11,743 ms.
* The first disconnect stopped at a test assertion expecting Paused. That guard sent no command. We checked the actual Stopped state before tapping Restart. A separate read-only Mango check after recovery matched ordinal 1, queue ID 1 and target index 0 in a queue of 28.
* A single Windows meter read during trial 2 was zero and inconclusive. During trial 3 Android reported A2DP connected and playing with 416,640 frames written. The Windows multimedia endpoint peaked at 0.5641, with 47 of 47 samples above 0.001 in 2.2 seconds. Trial 4 peaked at 0.6497, also with 47 of 47 samples above 0.001 in 2.2 seconds. Separate idle checks were silent. Endpoint measurements can include other PC audio. No microphone recording, listening confirmation or audio-quality measurement.
* The two exact Android APKs were checked using `aapt dump permissions`. Neither requested `android.permission.INTERNET`. The installed Apple Music app can still go online itself.

**Still unverified.** The [27 errors on the street](2026-12-17-street-library.md#failed-on-the-street--preserved-before-updating-the-phone) remain recorded. This bench test used a different receiver. It establishes recovery for four real output changes, without establishing the street accessory’s behavior, the original session state, walking, range, uninterrupted packet delivery or headphone audibility. The phone cannot restore a Mango position after this player resets it.

## Thirty minutes in the background and return

**Verified with USB power between trials 3 and 4.** We left the Pixel awake on its home screen, with Remote in the background, and the DX340 screen off. The observer collected 57 samples over 1,812.478 seconds from 04:38:13 to 05:08:26 local time. The largest sampling gap was 33.46 seconds. Android reported the DX340 Dozing with the panel off. Its last wake and sleep times held throughout. Both app processes and foreground services persisted in the samples. Both music sessions stayed paused on the wired output at 36.

```powershell
./scripts/observe-android-background.ps1 -PhoneSerial <phone-serial> -DurationSeconds 1810 -SampleSeconds 30 -ExpectedDxDisplayState OFF
```

The observer ends before anyone opens Remote. We checked the return separately. The same report grew from 43 to 46 entries with an automatic state read (275 ms), Play (445 ms) and Pause (384 ms). Mango advanced from 5,833 to 9,703 ms. No new connection event, eviction, volume command or DX340 display wake appeared. This is a powered test with the phone display awake. Unplugged battery use and a sleeping phone remain separate. The earlier [interrupted runs](2026-12-16-connection-recovery.md) retain their original results.

## Next while paused, then trial 4

**Observed limitation.** A tap on Next while paused advanced to MAGIC but Mango stayed at Buffering, position zero, with Restart on the phone. Next reported only dispatch (142 ms). A state read followed (305 ms). The trial guard stopped before opening the receiver and a read-only diagnostic refused because the source was buffering. Remote sent no automatic Play. One tap on Restart produced the observed Playing state in 2,779 ms. Pause (326 ms) left MAGIC at 5,993 ms. A read-only check now matched the second entry of 28, queue ID 2 and target index 1.

We then played MAGIC from the phone (469 ms), connected the PC during playback and closed the receiver while music was active. The first Restart after the disconnect recovered that second entry as shown in the table. Pause took 305 ms. Those seven requests, including the earlier Next and its state read, grew the report from 46 to 53 without a new connection event or eviction. The two restarts are separate observations.

## Repeat with a Windows audio receiver

Use an already paired PC that can receive Bluetooth audio. Check that its current output and both player route levels are suitable for a playback test. A PC speaker may become audible. Start with the approved phone, its Player screen, a paused local track and the DX340 display off. Use Windows PowerShell 5.1 at the project root. The first command checks identity. Choose a different exact `-PlayerName` if needed.

```powershell
powershell.exe -NoProfile -File scripts/test-windows-audio-route.ps1
powershell.exe -NoProfile -File scripts/test-windows-audio-route.ps1 -Open -Seconds 45
```

Only the second command opens the receiver for a limited time. The helper checks the existing Bluetooth pairing against the audio interface. It sends no playback or volume commands. It can release early when an initially absent file named by `-StopFile` appears. The first three runs used a local prototype of this helper. Trial 4 used the checked-in script with early release.

1. Wait for Windows to report Opened and for the new output to appear on the DX340. Compare volume numbers on the player and the phone without changing either.
2. Try Play on the phone once. Check the Mango session and the Windows signal. Pause and let the receiver close. Repeat while joining or leaving during playback.
3. Record the stopped or paused position and the action actually offered. Tap once, verify the same song and pause from the phone. Include a non-first queue entry. Save a connection report before further recovery attempts.
4. Keep local logs, device identifiers and raw screenshots out of Git. A change in sleep markers, a missing song, an unexpected track or any app restart invalidates that part of the trial.
