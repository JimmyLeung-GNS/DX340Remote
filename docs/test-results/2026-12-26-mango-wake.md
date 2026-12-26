# Mango wake timing and lyrics after leaving the phone app

26 December 2026 · Windows and Android · [Redacted measurements](2026-12-26-mango-wake.json) · [Earlier Bluetooth recovery tests](2026-12-26-reader-recovery.md)

**A different failure remained on Pixel build 9.** The approved Bluetooth link stayed up and the app process survived Home, but returning from Home cleared the reader and required **Open lyrics again**. Build 10 recovered both a local file and a saved copy without a tap. It also showed the correct next recording after a natural song change on Home. Apple users reported the issue too. **The new iPhone and Watch builds have not been installed on physical devices here.**

## Physical Android checks

* iBasso DX340 on Android 13, Companion 0.1.0 (1), Mango 4.1.37 (240), Apple Music 7.1.0 (1635). Original Companion signer verified before replacement. Installed APK SHA-256 `69510f37e005aae2c31c9e4436411995470e4b91d3b5487e766e6ba17afab634`. The phone was ready at the first successful check 2.859 seconds after the update. USB power had lit the lock screen. This installation check does not prove continuous sleep.
* Pixel 9a on Android 17. The clock comparison used Remote 0.2.0 (9) on both Companion versions. The reader retest used the installed Remote Release 0.2.0 (10), SHA-256 `474fe9d5cd8bd954582dea8ea2312976e53e047c25b7deb92e73e8a07b87df6d`. Verified the matching signer, updated in place and checked the installed bytes and saved settings. First successful ready check at 1.891 seconds, player asleep. Both apps are already updated.
* USB provided observation and test input. Phone commands and file reads went over Bluetooth. Both devices had Wi-Fi available and Pixel cellular was enabled. No online lyrics, Apple Music panel read, store upload, volume test or download change. Do not count this as strict radio isolation or an unplugged run. The headset route and playback were observed. Hearing and sound quality were not tested.

### Where the time went on wake

Opening Mango’s screen caused several full state notifications. Android had advanced only the timestamp and position of the same 1× playback callback. The updated Companion compares an exact projection with that callback for duplicate detection only. A different raw sample, even a one-millisecond discrepancy, a different item, pending metadata or an unsupported player cannot use this shortcut. Direct state replies still carry the current position. No seek or playback action is issued for timing.

With Lyrics open on the Pixel, an already approved Windows client also observed encrypted, authenticated Bluetooth traffic using the Watch protocol. Each run covered four DX340 screen-off and wake cycles on item 7. This was a Windows observer, not Apple hardware. Each pair below is in seconds, Mango first and Pixel second. Sampling was independent, with a maximum midpoint difference of 195 ms between the two screen captures in the repeats.

| Observation | Earlier Companion `7da85827` | Updated Companion `69510f37` |
| --- | --- | --- |
| First pairs after waking | 33/30, 61/59, 90/88, 121/121 | 53/52, 82/81, 113/113, 143/142 |
| After wake, within one second | 31/35, three longer and one unreadable | 36/36 |
| Including initial playback | 40/44 | 44/45, one 24/22 pair |
| Position-only messages over the whole run | 17, including three per wake | 0 |
| Extra fragments and payload bytes | 51 and 17,479 | 0 and 0 |
| Real playback changes received | 2 | 2 |

**Interrupted attempts retained separately.** The first updated attempt stopped before playback when the Windows observer disconnected. Cause unknown. Another stopped when USB power woke the display during the first sleep. Mango paused at 21,072 ms. The completed repeat began there. The change reduced measured delays in this setup. It does not guarantee a one-second bound.

### Direct clock and two natural changes

On the same new Companion and Pixel build 9, Mango advanced through 7 → 8 → 9. **At 06:50 on the 09:54 track, the Pixel showed 6:50.** All ten captures around that time and all ten in the wake burst agreed to within one second. Of 72 pairs overall, 42 were equal, 26 differed by one second, three trailed by two seconds (4:32/4:30, 5:02/5:00 and 8:10/8:08), and one was incomplete at the song boundary.

The visible direct time held at **Last 6:53** across three sleep checks while timed highlighting moved. The next change happened with the display off. With no direct time for the new recording, the Pixel showed a dash. The raw MediaSession positions at the two boundaries were 263,229 and 593,299 ms. Neither became the new song’s elapsed label.

Of 33 reader snapshots, 31 showed matching words. The other two showed **Reading** with no words from another tested file. The first matching snapshots for 8 and 9 were 11.41 and 13.18 seconds after the observed changes. These are sample times, not precise load latencies. One long transfer on the Windows observer took 23.594 seconds end to end. The Windows client obtained three byte-identical local files. Portable Swift replay of that stream accepted 538 timer messages, cleared both previous recordings, and read 49, 188 and 42 timed rows. Its sample at the physical 06:50 comparison was 06:49. This tests parsing and timing, not the Watch display.

### Leaving and returning to Lyrics

The established reader clears its words, actions and previous file request on leaving. Build 10 retains only enough context to check the same saved player, uninterrupted grant, source session, permissions and tab. After return it needs a fresh native sample distinct from the last visible and hidden samples, then a stable recording. Give that check up to 30 seconds. It performs no background lyric search. It cannot resume a panel read, import, translation, save, Watch transfer or playback command.

| Physical test with DX340 asleep | Observation |
| --- | --- |
| Build 9, paused item 9 | Ten matching lines before Home. One state refresh, zero lyric reads on return. Four empty checks from 5.58 through 26.11 seconds asked to reopen. |
| Build 10, paused item 21 | Same Home procedure, different item. No background lyric request. One state refresh and one new file read. **Reading** at 5.38 seconds, four matching lines at 12.17 and 18.88 seconds. |
| Build 10, previously saved item 22 | No background or return lyric requests. Five matching lines at 5.47 and 12.25 seconds. |
| 21 → 22 while reading | Previous words cleared, correct saved version shown automatically with no extra lyric request. |
| 21 → 22 while on Home | The phone was on Home for about 24 seconds across the change. One return state check and no new lyric requests. Five saved lines at both 4.86 and 10.58 seconds with no distinct lines from 21. No reopen tap. |
| Cold restart on 22 | New process automatically reconnected. First ready check at 4.7 seconds. Opening Lyrics once in the new process restored the five matching lines, saved badge and paused 0:06 position with zero Bluetooth lyric requests. |

Checks compare title, artist, recording metadata and distinct matching visible lines with the actual local files in memory. They do not establish every line on every recording. An earlier Apple Music song still had artwork and no matching local lyrics. Automatic return cannot create a missing file.

**Restoration verified.** The final checked inventory matched the pre-test inventory on build 10. Mango paused on item 21 at exactly 47,325 ms. Apple Music stayed paused at 33,185 ms and was selected again on Pixel. The Windows observer disconnected. One phone subscription remained. Rechecked approvals, permissions, pairings, package identities, preferences, storage mounts, route and radios. The DX340 display was off. SD Card remains the earlier verified download destination. This run did not reopen Apple Music or inspect private downloads.

## Windows software checks

* Flutter 3.41.4 with locked dependencies. Ten return tests and two missing-file cases first failed. After changes, 47 focused and 306 reader tests passed. The wider run passed 1,857 tests twice. Analysis, Android Release assembly and lint passed with zero errors and five lint warnings.
* Kotlin passed 22 focused tests after three initial failures. The wider source and host suites passed 361 and 240 tests, excluding the volume and wheel classes. Companion debug assembly and host and source lint passed.
* Windows Swift 6.4.4 parsed 28 files. All 40 portable protocol and lyric tests passed, as did 25 Watch screen matcher cases. Python passed 48 Mac preparation, four checkpoint and eight transfer checks.
* The [prior checkpoint](https://github.com/JimmyLeung-GNS/DX340Remote/commit/0e9c305182a9250ecc726367095eb6e7083109e3) passed [native Apple](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51937460163), [Apple preparation](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51937460140) and [shared phone](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/51937460257). Check this new SHA separately. The new simulator fixtures exercise the phone Home path and Watch wake verification with synthetic state. They do not exercise a real wrist gesture, signing, Bluetooth or WatchConnectivity.

## Physical Apple checks

**Pending on an authorized Mac.** Last confirmed installations were Recover.Me (iPhone 15 Pro, iOS 27.4, build 2) and Series 8 (watchOS 26.6.1, build 6). A Windows or simulator test cannot replace either device check.

1. [Read installed versions](../mac-iphone-quickstart.md#check-the-installed-builds-first). Confirm the branch SHA, existing bundle IDs, signing team and paired devices. Use the ordinary Flutter Release from `lib/main.dart`, LyricsLive, [Watch and launcher](../apple-watch.md), all **0.2.0 (10)**. Update in place, verify read-back, check in-app labels and keep signed receipts private. No store upload.
2. Compare both real remotes with Mango on the long song before, at and after 06:50. Record the first readings after waking. After three seconds without a direct reading expect **Last** or a dash. Check that timed highlights can move without turning an estimate into a direct reading.
3. Leave both readers open across a natural change. Include a miss followed by a local match. Verify no previous words or extra tap. Repeat with iPhone on Home for the change and with Watch briefly inactive. The [watchOS display lifecycle](https://developer.apple.com/documentation/watchos-apps/designing-your-app-for-the-always-on-state) distinguishes a lowered wrist from a true background transition. This update hides words while inactive and requires a matched wake state from the same saved connection. Full background, new approval, link loss while dimmed or a changed source closes the reader.
4. Check the separate short foreground Bluetooth interruption path. Then select a local version in **Find in Music** on iPhone, verify the saved copy offline after a full restart, and explicitly **Send to Apple Watch** with both readers awake on that song. Confirm the acknowledgement, the Watch **iPhone** heading, words and timing. Reject stale offers at a change, interruption or dim. Require a new explicit send for a phone-only version.

Retain the original street accessory, walking, range, bag, battery, call, strict cellular-off and unplugged continuous-sleep gates separately.
