# Pending task UX-01: app UI and logo design

## 24 December 2026 · Lyrics and artwork on the street

Assume both devices are offline. Show the current song’s lyrics from Player and the mini-player in Library or Queue when space allows. Mark local file pairs without moving a row. Offer **Find in Music** before online search when exact matching fails. Show the current album above local candidates so a concert version can be chosen without starting playback. [Reader and cover checks](test-results/2026-12-24-offline-lyrics-covers.md) distinguish simulated devices from the installed builds.

## 23 December 2026 · Volume beside Play

Tap the speaker in Library or Queue to see the player name, current output, slider and one-step buttons without leaving the list. Narrow large-text layouts can stack the shortcuts. Use Player if space is limited. [The layout and interruption checks](test-results/2026-12-23-browsing-volume.md) include both shared platform styles, a 0–15 test scale and silent Bluetooth adjustments. A phone's physical keys retain their normal behavior.

## 23 December 2026 · Other downloads

The last Apple Music section gets the first button on an expired empty list. The remaining three move into full-width rows below it when the tabs have been displaced. At large text sizes, the reader can open the full status in a dialog. Unresolved player notices keep their own action. See the [layout and interruption checks](test-results/2026-12-23-apple-return.md).

## 23 December 2026 · Returning to Music

The Music folder stays visible during an automatic Bluetooth retry. A reconnect message and a labeled Cancel control take the place of the source picker. Rows stay disabled until the phone recognizes the saved player and the same directory. The normal list keeps its place even when Cancel, Back or a track was held. Search terms and unfinished actions do not return.

If the phone retained only a later page, **Show entire folder** starts that folder at the first row. **Open Music folders** recovers an empty list. The [layout and Bluetooth checks](test-results/2026-12-23-music-return.md) distinguish rendered iPhone layouts from Android virtual Bluetooth and the open physical checks.

## 23 December 2026 · Keeping controls steady

**Cancel connection** stays in one place during a retry or wait. An old press cannot disconnect the newly authorized player. Player and Lyrics reserve space for the largest number on the volume scale. Large increases show which output is active, the current and requested levels and how many steps the change will take. These controls use the scale reported by the player.

The [latest layout and playback control tests](test-results/2026-12-23-saved-player-return.md) include large text, compact phones, a change of output while a confirmation is open, and a missing reply. VoiceOver, physical screen readability, real output changes and iPhone Lock Screen delivery remain open.

## 22 December 2026 · Player, lyrics and first setup

The shared player keeps the reported number visible during an interrupted adjustment and offers a read-only refresh when necessary. In the lyrics reader, the speaker reveals the same guarded slider while keeping the current line visible. Compact landscape layouts keep the full controls on Player. First setup points to Android pairing notifications. The saved connection keeps its shorter instructions. An unavailable app no longer looks connected or shows controls for a cached song.

The [latest evidence](test-results/2026-12-22-player-recovery.md) separates the phone fixture, two virtual Android devices and the installed DX340. The Apple simulator suite includes separate captures for the direct slider, both limits, the read-only case and the bilingual reader.

## 22 December 2026 · iPhone and shared lyrics

The shared iPhone layout uses native tab glyphs, light and dark surfaces, a setup illustration, a compact player with artwork, clearer library and queue rows, and separate controls for volume and lyrics. In the full-screen reader, timed lines follow playback until a manual scroll. Follow returns to the current cue. Rotating the display preserves this choice. Versions opens the last results while the song’s reader is in the foreground. Connection headings account for large text and a short playlist title can stay in the navigation bar alone. The phone can keep a chosen copy offline. Lock Screen display is a separate per-song choice for timed phone lyrics. Verify the [synthetic and device results](test-results/2026-12-22-lyrics-volume.md) separately. Personal iPhone use remains open.

## 21 December 2026 · Controls on the shared phone screen

The Pixel reached Apple Music rows 96, 84 and 101 in separate offline searches. Each query needed two more pages. With Companion 126, the new queue appeared while the cover was still arriving. Both playback and the updated first-row marker were checked on Android. See the [device observations](test-results/2026-12-21-output-recovery.md).

Remote 78 adds **Find in queue** to both phone layouts. Search and Refresh share the top bar on a loaded list. A filtered song keeps its original number, title and current-song marker. Results replace the unfiltered count and make room for longer titles. On iPhone, the small × clears the text and **Cancel** leaves search. Android uses the top-right × or Back after closing the keyboard. Large text, duplicate titles and stale gestures have separate widget tests. A rendered iPhone layout is a simulation.

Remote 77 adds **Find in folder** beside Reload in the current Music directory. The keyboard never chooses a result. Filtering keeps the original checked row IDs and clears on exit or a change of destination. A new query starts at the top. An output change cancels a held press while retaining the visible rows. Flutter tests cover both platform layouts, including large text and Android Back.

On the Pixel, filtering a 28-file album down to its final row retained the intended file and track number through playback. Android Back after a no-match query restored the open folder. Closing search after playback returned to the same unfiltered row positions. See [the three phone searches](test-results/2026-12-21-output-recovery.md#125--77).

Remote 75 marks Apple Music’s active song when its public queue ID and title agree. Buttons stay in place while Queue updates, including at twice the text size in both phone layouts. The Pixel’s third row showed *Koe*, then *Mabataki* after a new queue arrived. A fresh tap was required. Keep these Android checks separate from the physical iPhone test.

Remote 74 puts **Refresh** in the Player header and keeps full song information one tap away. The previous layout pushed most of Playlists behind navigation on a long live album. On the Pixel, details and enlarged artwork closed back to the same controls without a playback command. Recheck the long and short layouts at large text sizes and on both phones.

Remote 73 marks the current Mango row by number and playback state. A stopped source must not appear paused. Retain the row positions when moving the marker or rechecking a playlist.

Remote 72 adapts the shortcuts and Library to the apps Companion can actually use. A Mango-only player with a Music folder and category access shows **Music** and **Mango categories** side by side. An Apple-only player can go straight to **Playlists**. Keep setup guidance visible if neither source is available. Tested the single-source cases in Flutter. Both sources were present on the physical DX340.

Remote 71 puts a number beside each checked Mango queue title so repeated song names can be distinguished. The Pixel showed eight full rows above the playback bar and retained each tap position through playback and Pause. Unavailable rows have separate read-only semantics. Keep automatic paging anchored to the current list.

On [the Pixel and DX340](test-results/2026-12-21-output-recovery.md), Player leads straight to **Music folders** and **Playlists** when available. Tapping available cover art opens a larger view. Lyrics keeps Play and Pause within reach and clears the text on dismissal. The volume number stays visible when adjustment is unavailable. Held presses expire if the target changes or the app goes behind Home.

After an audio disconnect leaves Mango stopped, the center button says **Restart** with an explanation below. The first rendering on Remote 69 split the word on the Pixel. Remote 70 fits it on one line. Both side controls stayed in place across the tested transitions to Pause and back. Phone screenshots and interaction checks are Android evidence. Cupertino rendering tests do not replace checking VoiceOver, Dynamic Type, personal installation and BLE on a physical iPhone.

## Earlier design history

1 November2026 final scoped toolbar confirmation: source07c native iPhone Browse action uses contrast-safe system blue; measured7.56089:1 after old4.01698 failure.90Flutter/Android build/lint and exact shared iPhone41254110437 SUCCESS/archive/capture checks pass. Both07c and prior3571 jobs are CLOSED; no pending review or additional polish loop for this correction. [Evidence](test-results/2026-11-01-library-contrast.md). Original icons already implemented31Oct; full broaderUX/physical iPhone acceptance remains incomplete.

1 November2026 continuation: the original icon family was already implemented and verified in [31 October icon evidence](test-results/2026-10-31-icon-family.md); older pending-icon entries below are historical. Current3571 Library recovery toolbar has86 Flutter/Android build/lint and focused Pixel source checks; [evidence](test-results/2026-11-01-library-recovery-toolbar.md). Shared iPhone41252477906 is still live until its terminal artifact/capture review is recorded. Broader UX/physical iPhone/accessibility/acceptance remain incomplete.

31 October recovery follow-up: installed original-signer Pixel4449ee74… / unchanged Companionb0e1f582…. Bluetooth-off Connect no longer starts foreground service; explicit Disconnect/Cancel removes foreground state while the UI stays bound. Emulator off/scan/cancel/restart and actual Pixel saved-grant Connect/GET_STATE/Disconnect cleanup pass; all4 host preferences preserved, both paused37/prooffalse, browsingON and approvals retained.67 Flutter/analyze/release/lint and native/reference rebuild/lint pass; unchanged protocol/cache/adapter166 prior tests remain scoped. Cde1aa8 native16/shared63 hosted jobs both SUCCESS, archives verified. First15 simulated Setup review requires one iOS contrast fix; semantic correction and text3.2 tests pass, new hosted capture confirmation pending. Background attempt ABORTED:27 samples/last853.066s, phone foreground; no30-minute pass. Observer now checks top activity and supports a verified graceful stop file. Fresh30-minute owner availability response is pending, no observer active. Read docs/test-results/2026-10-31-setup-recovery-validation.md/.json. Physical iPhone, source/audio/formats/SD/background/range/reliability, fresh approval, icons, signing/store/Watch remain open; full goal ACTIVE/incomplete. Earlier states below are historical.

31 October guided connection: owner-requested one Connect / remembered approved player / automatic approval observation implemented in shared UI and Kotlin/Swift bridges, plus Companion start/enrollment guidance. Current original-signer hostb0e1f582… and Pixele309eccf… verify existing-grant one-action and cold-launch reconnect, normal Disconnect and explicit search/Cancel;166 JVM/63 Flutter/Android builds/lint/analyze pass. Seven default Android renders have scoped ship review, not full dark/large/error/approval/accessibility or iOS acceptance. Native Apple41131663595/shared41131662763 atcde1aa8 remain IN PROGRESS. See docs/test-results/2026-10-31-guided-connection.md. Original icon family and full UX-01 remain unfinished; user wider-DAP and personal Play direction does not imply universal compatibility or release signing/store approval.

31 October Companion stage: installed original-signer host9578394c…/new UI correction over8ba7dc8, Pixel ea9f165d… unchanged. Connection/pending approval now lead the screen; permissions/browsing/diagnostics are grouped, primary theme text and status-bar contrast corrected, grant vs service-readiness distinguished.164 JVM/build/lint and scoped nine-capture review pass; actual saved-grant Pixel connect/GET_STATE/Disconnect succeeds without new approval/window or playback/volume commands. All4 host preferences preserved; both paused37/proof false, Mango/Apple optional+Accessibility ON, originalDXfont1/nightyes restored. Previous Apple31047c22 native14/shared56 jobs both SUCCESS and archives verified. Read docs/test-results/2026-10-31-companion-setup.md. Owner now explicitly requests easier mechanism AND UI on both ends: guided one-action connection, remembered approved host and automatic approval detection are active next work, not fulfilled by the screen reorder. Full UX-01/icons and full physical/source/background/iPhone/signing/Watch gates remain incomplete. Earlier package/pending-CI entries are historical.


31 October latest: source31047c22/current installed original-signer Pixel ea9f165d…; companion58314b84… unchanged. Consumed Mango assisted pages now retain row geometry but disable stale song/folder/Back/page actions; explicit fresh browsing recovers without playback replay.56 Flutter/164 JVM/Android release/lint pass. Intro and OPENING VTR on this same package are separately owner-audible; fresh-root/folder recovery during playback and both phone Pauses pass. New Apple native41119813702/shared41119813675 are still in progress, not passed. Final both paused37/proof false, Pixel normal Disconnect, approvals/bonds preserved. Mango app mode/Accessibility now stay ON per owner preference, Apple ON; this supersedes earlier restoration-off notes. Read docs/test-results/2026-10-31-assisted-page-recovery.md. Metadata lag/lingering dispatched status, original133/full failure, broader UX-01/icons and physical iPhone/source/format/SD/background/reliability/signing/Watch remain open; full goal ACTIVE/incomplete. Earlier pending states below are historical.


31 October follow-up: Mango post-selection page recovery is implemented in Kotlin/Swift/shared Flutter. Host code deliberately discards assisted action IDs after play; matching terminal/timeout/loss now retires that displayed page without moving its rows or replaying playback.56 Flutter/164 JVM and Android release/lint pass; confirmation captures, physical recovery and new Apple CI are still pending. The owner now prefers Mango optional browsing kept enabled: app mode and Accessibility were enabled through visible UI, Apple remains on, grants/bonds retained. This supersedes earlier test-only restoration-off notes. Read docs/test-results/2026-10-31-assisted-page-recovery.md; full goal ACTIVE/incomplete.


Requested31 October2026 during the device-switch handoff. **IN PROGRESS — connection/setup clarity selected by the owner.** Original logos/icons and the broader setup/Companion redesign remain pending.

Latestf5f5a03: source-scoped page scroll restoration fixes the second inherited-offset defect;53 Flutter/162 JVM and hosted Swift12/shared53 builds pass. Current Pixel765… has two owner-audible assisted-folder selections, stable pending/tab-return bounds and saved-grant reconnect; earlier Intro is208… evidence. Seven-image follow-up review is scoped to supplied Pixel/simulator renders. Bounded native setup cleanup is implemented; unapproved current-Pixel/iPhone expiration and full accessibility remain untested. Stale Back after playback still requires fresh-root recovery; improve that guidance and approval visibility next. [Current evidence](test-results/2026-10-31-mango-phone-selection.md); no full UX-01/icon completion.

The owner then reported Library rows jumping under a finger, failed subsequent playback and a lost connection. Prioritize that defect before the broader layout work. Source42b68ab isolates changing Library/Queue status from row geometry, keys row identity and rejects stale selections;51 Flutter tests and Android release/lint pass. Updated ordinary Pixel app208a797e… is installed with the original signer. Four disconnected Pixel light/dark/default/large captures have a narrow ship review. Connection/local approval and original playback failures remain separate unfinished physical work. See [incident and correction](test-results/2026-10-31-library-target-stability.md). No full UX-01 or actual iPhone acceptance follows from this fix.

Improve the DX340 Companion and shared Android/iPhone Remote interface and create a coherent, original app-icon family. Preserve the user's existing choice: one shared Flutter phone interface with native system appearance, Kotlin/Swift Bluetooth underneath, and Kotlin companion/source adapters. Keep Mango playback and Apple-managed downloads.

Deliverables:

- Review the actual current setup, approval expiry/retry, Player, Library, Queue, source switching, pending actions, disconnected/error/invalidated states and the companion's long scrolling screen. Improve hierarchy, navigation, readable metadata, touch targets and recovery guidance.
- Produce consistent light/dark designs using native platform conventions. Validate large text, contrast, TalkBack/VoiceOver and supported/unsupported controls. Keep Bluetooth connection state separate from playback state; preserve safe volume gating, source/epoch checks and explicit controller handoff.
- Create original Remote and Companion icons with a recognizable family and clearly different roles. Supply editable source masters, Android adaptive/monochrome assets and iOS AppIcon assets. Prepare a Watch variant when that target is implemented; the phone-stability gate for Watch remains intact.
- Implement and review the designs on Android and iPhone, using real device states where available and explicitly labelled fixtures otherwise. Record screenshots/builds and limits of physical verification. Retain native reference clients until shared parity is verified.

Do not add Wi-Fi/cloud dependencies, hide screen-on/unlock requirements for optional browsing, enable unverified actions or replace playback engines as part of the redesign. Keep protocol and lifecycle behavior intact while changing presentation.

Acceptance: an agreed design direction, complete source/platform icon assets, both phone builds plus companion build, inspected state/accessibility coverage, and no regression of verified Bluetooth/source behavior. Physical iPhone, audio and reliability requirements remain separate evidence gates.

Read development-handoff.md/status.md and the latest dated test report before starting. Use current app versions and user decisions; do not restart old framework/style questions already answered.
