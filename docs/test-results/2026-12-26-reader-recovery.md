# When Bluetooth returns but Lyrics stays empty

26 December 2026 · Windows, Hong Kong time · [Redacted measurements](2026-12-26-reader-recovery.json) · [Previous empty-list and filename checks](2026-12-26-music-results.md)

**Reproduced on Pixel build 8.** The saved Bluetooth link recovered but the open reader lost its clock and words and still required **Open lyrics again**. **Passed on Pixel build 9 for the tested short interruptions.** The same foreground reader recovered the current recording automatically. Changes for iPhone and Apple Watch still require personal installation and physical verification. The owner reported the problem on both platforms.

## Hardware and method

* iBasso DX340, Android 13, Mango 4.1.37 (240), Companion 0.1.0 (1). The tested APK changed from `08a3483a…` to `7da85827…`. Pixel 9a, Android 17, shared Flutter Remote Release changed from 0.2.0 (8) `94fe67a8…` to 0.2.0 (9) `95009bc7…`. Use the full SHA-256 values in the measurements. The Companion version number alone does not identify the build.
* The new reader and the host timer changes required separate updates. Matched original signers before in-place installation, verified installed bytes and checked the retained inventory. The Pixel reconnected by the first ready check at 1.953 s after its update and 2.859 s after the Companion update. Both checks were with the DX340 asleep.
* Remote sent commands over Bluetooth. USB supplied power and ADB observation. Wi-Fi was available on both devices and cellular was enabled on the Pixel. The tested path used local copies and the shared Music folder. Network isolation, headphone audibility, audio quality, physical Apple clients and the street accessory were outside this test.
* In the long runs, an existing approved Windows controller also read state, time and local lyrics over authenticated, encrypted BLE at MTU 517. The clock comparisons below are between the physical Mango and Pixel displays. The Swift replay uses Windows observations. It cannot confirm anything displayed on the owner's Watch.

## Link failure and recovery

1. **Unplanned failure on build 8.** During playback after the first natural change, a Mango sample at 04:50 paired with Pixel 04:48. A stale label followed. The host logged a reply timeout at 17:03:30.503 and a controller connection 942 ms later. The foreground reader continued to ask for a tap at roughly 05:06, 05:36 and 06:06 and after pause. The phone's clock area was empty at 06:50. The Windows reader also encountered an I/O error after 513 timer observations. Mango was paused at 421,770 ms. The underlying cause of the loss and the peer that triggered it are uncertain. This test did not reproduce a visible 09:54 at 06:50.
2. **Controlled reproduction.** With only the Pixel subscribed, the existing debug diagnostic deliberately omitted one indication acknowledgement callback on a real link. Both sources stayed paused, the DX340 stayed asleep and the app remained in the reader. Recovery time in the table is from host timeout to reconnection. It excludes the wait for timeout and the time to load words.

| Remote | Companion | Timeout | Recovery | Three Pixel observations after reconnection |
| --- | --- | ---: | ---: | --- |
| 8 | Earlier | 10,026 ms | 950 ms | Three reopen prompts, no time or words |
| 9 | Earlier | 10,006 ms | 962 ms | Reading, then four matching lines twice at 0:35 / 0:59 |
| 9 | Updated | 10,011 ms | 892 ms | Reading, then five matching lines twice at 0:34 / 0:59 |

The old command sequence was `GET_LYRICS → HELLO → AUTHORIZE`. Both successful runs added one fresh `GET_LYRICS` after authorization. No playback command or manual reopen. For the old run, log rotation invalidated a prefix assertion. Bounded timestamped logs established the sequence separately. A dropped diagnostic read on an earlier build 9 attempt produced incomplete JSON and has no recovery verdict. A separate guard stopped a long run before playback. The diagnostic declined a fault while playing. Those attempts are excluded from the passes.

3. **What changed.** The open reader can wait up to 30 seconds during an automatic retry of its saved connection. It clears words, clock, results and request ownership immediately. It checks the same foreground page, player, source, session and grant, requires a new state sample, then waits for stable recording metadata. Only the current offline lookup can start. Leaving the page or app, deliberately disconnecting or needing approval ends automatic recovery. Pending playback, screen reads, version choices, saves and Watch offers are never automatically repeated. The Watch uses a separate connection identity for each retry and retires the previous inbox.
4. **Earlier wake test.** With only the Pixel subscribed and the prior Companion, 16 of 23 visible pairs were identical and seven differed by one second. While sleeping, two checks showed **Last 0:41** and **Timed**. The active cue kept advancing. The reader returned to **Synced** on wake.

## Two complete runs with a second controller

Both runs used Pixel build 9, the same queue items 7 → 8 → 9 and two natural changes. The reader stayed open. Item 8 is 09:54 long. Mango was visible at 06:50. We hid the display, checked the stale reading, woke it for comparison and turned it off again before item 9. The second change and its subsequent lyric checks took place with the player display off.

| Companion | Paired samples | Equal | One second apart | Over one second | No complete number | Words matched / total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier | 86 | 44 | 35 | 4 | 3 | 37 / 39 |
| Updated | 84 | 58 | 22 | 2 | 2 | 38 / 40 |

* **06:50.** Both runs showed 06:49 on the Pixel at Mango 06:50. The latest run showed 06:51 on both at the next sample. All ten pairs around 06:50 in each run were within one second. Capture midpoints in the two rapid comparison windows on the latest run differed by at most 164 ms. Ambiguous OCR was reviewed against the crops. Incomplete crops remain in the table.
* **Remaining wake delay.** With the latest Companion the first pairs after waking were 07:40 / 07:38, 07:41 / 07:38, 07:42 / a partial **Last** label, 07:43 / 07:42 and 07:44 / 07:44. The earlier run had a four-second difference. These are individual observations. They do not establish a reduction in radio delay. The host now discards unstarted clock messages after one second or screen-off, finishes started messages and schedules a new guarded check on display-on or unlock.
* **Sleep.** In the updated run, three observations marked **Last 6:54** while the estimated cue changed. There was no active cue at the middle check. The old direct time disappeared at the next track. Item 9 had no direct timer in all six samples. A dash is intentional when the current song has no confirmed visible clock. **Timed** lyrics can keep moving from playback timing while the player sleeps.
* **Natural changes.** In each run, every sampled title and artist matched the current recording. The two observations without matching words showed **Reading** with no prior words. No sampled screen contained another item's lines or required reopening. With the latest host the first matches were seen 14.01 and 12.28 s after detecting the changes. These are upper observation bounds from spaced UI checks. The Android media session reported 263,342 ms at the first change. The Pixel showed **0:02 / 9:54** at the first reader sample.
* **Separate Windows observation and Swift replay.** All three local documents matched the original files byte for byte in both runs. The longest was 18,066 bytes. Its 21 fragments spanned 13.438 s on the updated run. Matching Mango readings at seconds 12, 15 and 21 arrived between fragments. The portable Swift code parsed 49, 188 and 42 timed rows, cleared twice and checked 689 then 748 direct readings without invalid timers. It reported 06:50 for the latest 06:50 sample. This was a replay of messages from the second link.

## Saved lyrics, Apple Music and restoration

**Pixel restart passed.** A separate single-reader run started on item 21 with the display off. The phone used one local request. Playback rolled into item 22 with the previously saved manual choice. Five visible lines matched, **Saved offline** appeared and no new lyric request or tap occurred. Mango paused at 6,423 ms. After a full Remote process stop and launch without clearing data, the saved connection was ready by the first check at 4.59 s. Opening Lyrics for this new app session returned the same five matching lines and 0:06 / 1:58 with zero lyric requests.

**One Apple Music cover present, lyrics missing.** On the same paused Apple Music track, the 270 × 270 interior of the Pixel cover was identical before and after the two local requests. **No offline lyrics yet** and **No exact match in Music** were followed by **No matching .lrc** in **Find in Music**. No public LRC filename contained the title after case, punctuation and Unicode normalization. The single FLAC filename containing the title had different title, artist, album and length and no same-name sidecar. This is evidence for one track. It cannot establish library-wide availability. The [earlier public file inventory](2026-12-26-music-results.md#what-the-local-library-can-provide) is separate from Apple Music downloads.

**Restored.** Both players paused. Mango returned to original item 21 at 47,325 ms, 129 ms earlier than the original pause. Apple Music remained paused at 33,185 ms and selected on the Pixel. The Windows reader disconnected. One Pixel subscription remained. A later USB-power wake at 18:48:09 occurred after the reader checks. The idle lock screen was returned to sleep. Rechecked installed APKs, UIDs, permissions, approvals, bonds, preferences, radio state, storage mounts, source sessions and headset route. No volume test, online search, Apple Music screen read, change to music or downloads, pairing change or store upload.

## Software checks on Windows

* Flutter 3.41.4 with the locked dependencies. The recovery tests reproduced the failure before the fix. The focused run passed 323 tests. The wider run passed 1,811 with the existing Windows volume-name exclusion. Analysis, Android Release assembly and lint passed. The iPhone presentation test exercised a simulated dropped link, stale and mismatched state, a missing file, a late clock and the 06:50 cue.
* Kotlin. The queue and timer suites passed 26 and 8 checks. The wider protocol and host suites passed 155 and 240, excluding the volume and wheel suites. Companion debug assembly and host and BLE lint passed.
* Portable Swift passed 38 tests. The Watch capture matcher passed 19 checks. Python passed 48 Mac preparation, four checkpoint and eight transfer tests. These are local checks only.
* The previous [checkpoint](https://github.com/JimmyLeung-GNS/DX340Remote/commit/4f6c866db19b36078952536280fd43c7728a7393) passed [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51923932357) and [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51923932420). [Apple preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51923932362) failed deleting a temporary cover cache while an asynchronous write finished. The test fixture now waits for outstanding writes after disposal. Four repetitions of 61 cover tests passed locally. Check all three runs for this new commit independently.

## Physical Apple checks

**Blocked on Windows.** Last confirmed devices were Recover.Me, iPhone 15 Pro build 2, and Series 8 build 6. No build 9 personal installation, hardware Watch delivery or physical iPhone elapsed-time result is claimed here.

1. On the authorized Mac [query the installed builds](../mac-iphone-quickstart.md#check-the-installed-builds-first) first. Verify the exact checkout, existing bundle IDs, teams and profiles. Build the normal shared Release from `lib/main.dart`, LyricsLive, [Watch and launcher](../apple-watch.md) at **0.2.0 (9)**. Update in place and check the read-back and in-app labels. Preserve data, approvals and the Apple Music SD Card destination.
2. Keep iPhone and Watch awake with Lyrics open. Compare actual visible times with Mango before and after 06:50. Hide Mango for over three seconds. Verify the label **Last** or a dash and an advancing timed cue when available. Record the first complete live pair on wake and any delay.
3. With the readers open, let Mango advance to a missing song and then one with a matching LRC. Check that the prior words and any open local results disappear. No manual reopen and no screen or internet search. Test a short saved-link interruption with both apps still in the foreground. Check that a fresh song confirmation is required before words return. A changed recording must never receive an old response.
4. On iPhone manually choose a recording under **Find in Music**. Restart the app, reopen Lyrics offline and verify the same copy, with any existing copy protected. With the awake approved Watch on the same song, explicitly use **Send to Apple Watch**. Check the phone acknowledgement, Watch **iPhone** heading, text and timing. Confirm an old offer cannot survive a track change or link loss. A simulator pass cannot confirm this handoff.
