# iPhone volume and visible Apple Music lyrics

23 December 2026, physical devices on the Mac. Only DX340 Remote and its Companion are in scope. No playback, seeking or online lyrics lookup is part of this check.

## Starting point

* **Verified** on iPhone 15 Pro, iOS 27.4. The existing app matched the installation path from the previous pre-slider release. Its saved DX340 state carried an adjustable wired level of 34, minimum 0, maximum 100, an output revision and a level token. The old controls could still present it as read only.
* **Verified** on DX340, Android 13. Companion 0.1.0 (1) installed APK SHA-256 was `0487c979d79116f17a78843e9512cd9db08fdc86db42aabf33a028ef3abe58c9`. The certificate on the installed package matched the original signing identity and the local offline kit. Apple Music 7.1.0 (1635) was paused at 233,096 of 234,283 ms. Mango 4.1.37 (240) was paused at 118,287 ms.
* **Reproduced** on the earlier combination. A user tap on **Player → Lyrics** woke the DX340. The phone reported no lyrics. The visible Apple Music panel had one word-timed row with 15 word views, nested groups, pronunciation guides and one translation. It had no `song_lyrics_line` view. The previous adapter accepted only that whole-line form. Evidence here describes structure only.

## Direct iPhone upgrade

**Verified.** Built the normal Flutter entry point with Xcode Release, arm64, from clean `63c67bb5f7d4ae278186216d5442bede5edbbfff`. The app and Live Lyrics extension matched the existing team, bundle identifiers and device profiles. Signed package tree SHA-256 was `9ce42f2ec5024bc395b84587abf7661d83d4863cb1f14dfe6e6aa1c48c2c82de`. The version still reports 0.2.0 (2). Checked the new installation path, running executable, preserved player approval and fresh state after launch. Direct install only.

**Verified on the Player screen.** In portrait at 1179 × 2556, the enabled minus button, slider, plus button and wired output appeared together at 34. Reconnection issued no volume command. The owner confirmed both buttons and the slider. The system audio history independently showed a Companion change from 34 to 35 at 17:00:43 HKT and the phone refreshed at 17:00:44. Both sources remained paused at the same positions. This history alone cannot identify which control sent that change.

## Companion update

**Verified locally.** Ran Gradle 8.14 with `:host-app:assembleDebug`, `:host-app:testDebugUnitTest`, `:source-adapters:testDebugUnitTest`, `:host-app:lintDebug` and `:source-adapters:lintDebug`. All 224 host tests and 300 source tests passed, including eight lyric parser and seven reader tests. Lint reported 44 warnings and no errors. The two API warnings in the edited accessibility service matched the previous build on the same unchanged line.

**Verified on the DX340.** The signed APK retained the tested payload, the original certificate and the same package. After an in-place `adb install -r`, the installed APK matched SHA-256 `844aa561d186be7508044d163bfba0701e124976e07f54270568d081a65bfe5f`. The service restored saved phone control. Before and after comparisons matched for seven recorded Bluetooth bonds, controller and library preferences, notification and accessibility access, package permission records and storage mounts. Apple Music and Mango install records were unchanged. The volume remained 35 with no new audio command.

**Verified structurally.** With the paused Apple Music screen still open, the accessibility view had the expected title and artist, selected lyrics button and a single visible row with 15 word labels and a translation. The accessibility view flattened the layout groups. The normal diagnostic snapshot contained no text or descriptions for any child of the lyrics list. No lyric text, media files, device identifiers or signing material are included here.

**Verified end to end with the owner.** After the upgrade, the DX340 recorded a new encrypted subscription and approved controller at 17:19:27 HKT. The owner opened Lyrics on the same paused song and confirmed both the words and the translation on the iPhone. This was the visible excerpt. It does not establish full-song lyrics, continuous scrolling or support for every Apple Music layout.

**Preservation check.** In Apple Music’s own Settings → Downloads selector, SD Card was selected and Device Storage was unselected. Returned to the same paused song with its lyrics selected. Both session positions, metadata and output level 35 matched the pre-check readings. No download, backup, media file or pairing was changed by the test. No per-file integrity, audibility or sound-quality test was performed.

## Second layout after a song change

**Reproduced on the preceding update.** The owner reported an error after a fresh tap on **Lyrics** or **Open current lyrics** for a different song. At 18:20 HKT the new Apple Music session was paused at 0 of 303,231 ms. The player reported a lyrics key, the title and artist matched its active lyrics panel and the lyrics control was selected. Two redacted inspections showed six `song_lyrics_line_container` groups with one direct `song_lyrics_line` label each. The word-timed fix recognized direct list labels and karaoke groups but skipped all six wrapped rows.

**Change.** For each recognized whole-line group, require one enabled text label and at most one enabled translation in the same group. Ignore pronunciation guides. Retain the excerpt designation, track checks, two matching observations and masking in diagnostics. Fixtures use synthetic text for both layouts.

**Verified locally.** Repeated the five Gradle build, test and lint tasks with the second layout. All 225 host tests and 304 source tests passed, including 8 reader tests and 12 lyric parser tests. These cover the six-row shape and a switch from an expired request to a fresh one in the same window. Lint reported 44 warnings, no new findings in the edited code and no errors. Both layout identifiers are present in the packaged DEX.

**Verified on DX340 at 19:16 HKT.** Checked the installed certificate against the original and the offline kit. Verified the new APK's payload and signer before an in-place update. Read back the installed APK and matched SHA-256 `cb50d619aa66a314f655aa68fd241513c004f071a2ba36180e6afa84a76b7ad3`. Companion restored its Bluetooth service. All seven OS bonds, four controller approvals, library preferences, volume command history, storage mounts and app permission records matched. Both source apps remained paused on the same recordings at 0 and 118,287 ms, with wired volume 35. A redacted accessibility check found the six groups and six labels under the selected panel, with the correct title and artist.

**Verified by the owner on iPhone at 19:43 HKT.** Companion recorded a fresh encrypted subscription and approved iPhone connection at 19:41:07. The owner retried **Player → Lyrics** and confirmed that the new song's lines appeared. The same iPhone release handled both layouts. The six-row count was observed on the DX340. The owner confirmed that lines appeared on the phone without specifying a count. This check covers a fresh request after a song change. Automatic refresh and complete lyrics remain unverified.
