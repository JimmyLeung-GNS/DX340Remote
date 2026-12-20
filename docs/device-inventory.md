# Device inventory

## 21 December 2026 · Player output and source checks

Verified on the DX340 (Android 13, `eng.iBasso.20260812.181952`) and Pixel 9a (Android 17, `CP3A.261005.005`). Apple Music 7.1.0 (1635), Mango 4.1.37 (240). [Installed 124/74 digests, signing continuity and source revisions](test-results/2026-12-21-output-recovery.md) · [sanitized observations](test-results/2026-12-21-output-recovery.json). The player recalled 34 wired and 50 on the paired Windows receiver without a remote volume change. A receiver disconnect stopped paused Mango while the Pixel retained control. On 124/73 the same stop occurred during attachment and persisted through release. Both neighboring tracks and a nonadjacent queue row were tested after wired return. The original street accessory was unavailable. The phone lacks a ready SIM, and the explicit mobile-data preference remained enabled.

## 19–20 December 2026 · Library recovery on Apple Music 7.1

The iBasso DX340 runs Android 13 / API 33, build `eng.iBasso.20260812.181952`, Apple Music **7.1.0 (1635)** in English and Mango **4.1.37 (240)**. In Apple Music, Settings and its download location selector showed **SD Card**. The Pixel 9a runs Android 17 / API 37, build `CP3A.261005.005`. The measured headset setting was **34**. The paired Windows Bluetooth audio receiver selected a different level while connected. No level was changed by Remote. Recheck the actual output before any playback test.

The [test log](test-results/2026-12-19-apple-library.md) and [APK digests](test-results/2026-12-19-apple-library.json) identify each installed combination. The installed pair is **Companion 118 and Remote 65**. Numbers identify local test builds. The installed APKs matched their local artifacts. Settings, access, controller approval, paused sessions, mounted volume and the wired level were preserved. The display was off at the checks.

### In-place updates

Time starts at installation and includes return to the saved Bluetooth connection. It does not measure a normal launch. USB provided power and observation. The Windows Bluetooth audio receiver and the original street accessory are separate tests.

| Updated app | Companion | Remote | Time to reconnect | Updated APK SHA-256 prefix |
| --- | ---: | ---: | ---: | --- |
| Companion 93 | 93 | 43 | 3.27 s | `4a51fbc75501…` |
| Remote 44 | 93 | 44 | 6.28 s | `aa8110022372…` |
| Remote 45 | 93 | 45 | 6.25 s | `e08f60325c1e…` |
| Companion 94 | 94 | 45 | 3.17 s | `c8fa3c966942…` |
| Companion 95 | 95 | 45 | 3.23 s | `b8927f2fb941…` |
| Companion 96 | 96 | 45 | 3.06 s | `09829f4759fb…` |
| Companion 97 | 97 | 45 | 3.12 s | `f3487778d3f1…` |
| Companion 98 | 98 | 45 | 3.11 s | `29b0600815a0…` |
| Companion 99 | 99 | 45 | 3.09 s | `41e238f76246…` |
| Remote 46 | 99 | 46 | 6.05 s | `f90194a69a19…` |
| Companion 100 | 100 | 46 | 3.28 s | `ac041ec6f29e…` |
| Remote 47 | 100 | 47 | 6.09 s | `892399e223d0…` |
| Companion 101 | 101 | 47 | 3.16 s | `4285e0da58d8…` |
| Companion 102 | 102 | 47 | 3.19 s | `3c4d0682805b…` |
| Companion 103 | 103 | 47 | 3.17 s | `db1354403fd7…` |
| Companion 104 | 104 | 47 | 3.12 s | `bb9ea7dfc2f3…` |
| Companion 105 | 105 | 47 | 3.14 s | `f47d51e37993…` |
| Remote 48 | 105 | 48 | 6.16 s | `d0ed8b831472…` |
| Companion 106 | 106 | 48 | 3.02 s | `a61650d6b127…` |
| Companion 107 | 107 | 48 | 3.14 s | `2f587fff0053…` |
| Remote 49 | 107 | 49 | 6.00 s | `c0c051065500…` |
| Remote 50 | 107 | 50 | 6.06 s | `6ab78a85308f…` |
| Remote 51 | 107 | 51 | 6.02 s | `f62dc84899bf…` |
| Companion 108 | 108 | 51 | 3.16 s | `4760df593b05…` |
| Remote 52 | 108 | 52 | 6.41 s | `fa2f0cabb74c…` |
| Remote 53 | 108 | 53 | 6.33 s | `7437f6fad73a…` |
| Companion 109 | 109 | 53 | 3.23 s | `957697405ac6…` |
| Remote 54 | 109 | 54 | 6.08 s | `58e99338f7f3…` |
| Companion 110 | 110 | 54 | 3.27 s | `219ad24e233b…` |
| Companion 111 | 111 | 54 | 3.25 s | `5278d45e05fe…` |
| Remote 55 | 111 | 55 | 5.97 s | `107fbb99e5ef…` |
| Companion 112 | 112 | 55 | 3.16 s | `bfdc0abd9317…` |
| Remote 56 | 112 | 56 | 6.03 s | `31c50727e7b3…` |
| Companion 113 | 113 | 56 | 3.17 s | `78ee1bb74a8a…` |
| Companion 114 | 114 | 56 | 3.19 s | `05dbebe1aa40…` |
| Companion 115 | 115 | 56 | 3.25 s | `d9450678ccf9…` |
| Remote 57 | 115 | 57 | 6.02 s | `94d6c7521c2a…` |
| Remote 58 | 115 | 58 | 5.95 s | `67e63fe5b144…` |
| Remote 59 | 115 | 59 | 6.06 s | `0858d232dc2c…` |
| Companion 116 | 116 | 59 | 3.20 s | `c59911e4d2eb…` |
| Remote 60 | 116 | 60 | 6.20 s | `8301ffde8069…` |
| Companion 117 | 117 | 60 | 3.28 s | `3fcf4b4a297f…` |
| Remote 61 | 117 | 61 | 6.03 s | `e50e4740ba9c…` |
| Companion 118 | 118 | 61 | 3.08 s | `e2752e33434c…` |
| Remote 62 | 118 | 62 | 5.86 s | `38046c9214e8…` |
| Remote 63 | 118 | 63 | 6.05 s | `7a4c584e2327…` |
| Remote 64 | 118 | 64 | 6.16 s | `dc2dcd898730…` |
| Remote 65 | 118 | 65 | 6.19 s | `622d923d61d6…` |

## 16 December 2026 · Active development

The [connection inventory and test record](test-results/2026-12-16-connection-recovery.md) and [APK identities](test-results/2026-12-16-connection-recovery.json) supersede the November transfer inventory for this run. The DX340 is still on Android 13 / API 33, build `eng.iBasso.20260812.181952`. Mango remains 4.1.37 (240). Apple Music is now **7.0.3 (1626)**. The Pixel 9a now runs Android 17 / API 37, `CP3A.261005.005`. The tested headset route read **33**. Preserve the current setting. Previous 37 observations belong to previous sessions. This Windows PC, the player and the phone participated in physical Bluetooth tests. The Mac was a hosted runner. No physical iPhone or Watch was present.

The final installed pair for this series was Companion `a9e449e`, APK `7d62a40d…`, and the Android Remote at `1be2731`, APK `2fe90617…`. Three controller approvals were preserved. DX340 reported advertising power level 3. During the final system stop the existing Mango accessibility service became inactive. Its binding and the phone’s two storage choices were verified after restoration. Apple Music remained on SD Card at the last destination check. Check live state again before testing.

## Earlier inventory

Latest 1 November2026,08:14: current Pixel9f085bc2/source07c installed (PID1355), hoste1/source731 unchanged (PID21079/epoch2159b3e5).90Flutter/analyze/Android release/lint pass. Fixed Library iPhone action contrast measured4.01698→7.56089; shared07c41254110437 and prior3571 CIs SUCCESS/archive verified/CLOSED, no polling. Current actual Android20 Apple tracks across5albums/2playlists pass expected reported playback/offline observations; first outside full101 prior queue, no hearing/quality proof. Native0→2→129, exact20PLAY_ITEM/old rows preserved/no evictions; GET_STATE ACKp95775ms misses500ms target. Final bothpaused37/targetMango/normalDisconnect/prefs/settings/grants/bonds/bindings/SD retained.832 Apple and67 contrast raw hashes frozen. [Apple matrix](test-results/2026-11-01-apple-selection-matrix.md), [contrast](test-results/2026-11-01-library-contrast.md). Next100 playback controls/source and isolated timing; fullT01–T18/owner-iPhone/signing/Watch and earlier failures remain open.

Latest1 November2026,07:36: Pixel original-signer5d708234/source3571 installed; hoste1/source731 unchanged. Fixed Library Browse toolbar keeps fresh browsing reachable after scrolling/expiry; stale/pending/disconnected guards remain.86Flutter/analyze/Android release/lint pass; current3Mango+oneApple outsideFULL21 prior queue observed, selected rows/toolbar stable, hearing untested/prompts waived. Native48994bfe2→34/old2 retained/zeroevictions/exact4PLAY_ITEM/allapplied. Final bothpaused37/prefs/settings/grants/bonds/bindings/SD retained; phone normalDisconnect/help collapsed/targetMango. Shared iPhone job41252477906/source3571 still live pending terminal/artifact review; do not duplicate it or poll closed older jobs. Prior20 e1/dac selections keep their old binary scope. [Current evidence](test-results/2026-11-01-library-recovery-toolbar.md). Full acceptance/earlier stalls remain open. Original icon assets already implemented31Oct; broader UX incomplete.

Latest1 November2026,07:18: unchanged731 pair e1a02429/dac6016c verifies20 actual Pixel Mango selections across4folders (17FLAC/3WAV signatures), expected reported playback/progress and stable row bounds; hearing waived/NOT TESTED. Native8→171 preserves old8/zeroevictions/exact20PLAY_ITEM; no loss/errors in this cohort. Exposed playlists returned no items. Final bothpaused37/prefs/settings/PIDs/grants/bonds/bindings/SD retained, phone normalDisconnect/help collapsed, host enabled/advertising.794 raw hashes; no new build/install/CI. Earlier interrupted-link stalls/full both-phone/source/audio/lifecycle acceptance remain open. [Current observed subset](test-results/2026-11-01-observed-mango-matrix.md). Next Apple current-pair offline matrix and clearer post-selection browsing.

Latest1 November2026,06:32: original-signer source731 pair installed/hash exact: Companion e1a02429/PID21079 and Pixel dac6016c/PID15533.268 JVM/native builds/lint/shared Android analysis/release/lint pass; prior f1 release20 scope retained. Input response failure now discards without dispatch (negative path software only). Real Service Changed during discovery drains/re-discovers on same client and automatically reauthorizes after controlled own-service restart; fresh read477ms. Initial failed normal/recovery attempts remain: one manual Pixel off/on cleanup was needed before the working-transport trial, not an automatic-recovery pass. Final paused37, original prefs/settings/grants/bonds/bindings/SD retained, phone normalDisconnect, host enabled/foreground/advertising. [Current result](test-results/2026-11-01-service-change-recovery.md), [input guard](test-results/2026-11-01-input-response-guard.md), [during-stall topology](test-results/2026-11-01-gatt-stall-topology.md). Full acceptance remains incomplete; older entries below are historical.

Latest1 November2026,05:48: Pixeldaa9f5e5/source84e56ac/PID12008 installed with original signer; host3a/source5f/PID16085 unchanged. Callback-ordered GATT cleanup/2s fallback and253 JVM/native build/lint/shared Android analysis/release/lint pass. Actual callback precedes close, but23s recovery observation FAILED and eventual auto-approval81580ms after logical host retirement shows no demonstrated improvement over81526ms. Two30s discovery stalls persist. Native2→6/old rows unchanged/no replay/fresh read418ms; final paused37/prefs/settings/grants/bindings/SD retained/phone normalDisconnect.239 raw hashes. [Detailed evidence](test-results/2026-11-01-gatt-retirement.md). Host cancel marker does not prove physical ACL teardown; before/final same-peer OS/Google GATT server connections suggest a discriminating next measurement, not a proven cause or permission to alter those services. Older results retain exact binary scopes.

Latest1 November2026,05:35: Companion3a32689a/source5f4f1f2/PID16085 and unchanged Pixela65/source d06/PID4427. Bounded debug held-input harness/build/lint/248 JVM plus20 release tests pass; release receiver absent. Actual pending write now verified (noACK/loss767ms); fallback closes5002ms but23s observation FAILED and eventual saved auto-approval takes81526ms after close. Slow discovery recovery remains unresolved. Journal9→10→13→16→17/old rows preserved/no replay; final paused37/prefs/settings/grants/bindings/SD retained/phone normalDisconnect. [Current evidence](test-results/2026-11-01-held-input-write.md). Owner requests direct routine screen/state/progress playback checks without listening prompts; hearing remains unverified and older unanswered questions no longer block development. Older entries retain their original scope.

Latest1 November: installed Pixela65ac6a9/source d06a481/PID4427 and unchanged host61153223/source9fb/PID10544. New first-submission diagnostics are verified; requested pending-input-write phase is NOT MET (ACK144ms before loss363ms). Real controller-radio interruption also verifies un-injected host timeout/advertising recovery693ms, no replay/saved recovery. Both new Apple jobs closedSUCCESS/archiveverified, simulator only. All source hearing answers/currenta65 audio/full acceptance remain unproved. [Detailed report](test-results/2026-11-01-first-write-submission.md). Older inventory/results below keep exact scopes.

Current611/95 pair also verifies three source PLAYING selections and stable sampled song rows; all three fresh listening answers remain pending. Final04:11:50 both sources paused37, grants/settings preserved and phone disconnected. [Source selection evidence](test-results/2026-11-01-current-pair-source-selection.md).

Latest1 November2026: Current installed Companion is now61153223/source9fb503a, verified by original-signer comparison and pulled APK byte match. Host PID10544, Pixel95/PID25153 unchanged. Owner confirms only Windows/Android available now; physical owner Mac/iPhone/signing unavailable for current tests. See [injected timeout evidence](test-results/2026-11-01-injected-indication-recovery.md). Older inventory/results below retain their exact binary scope.

## Current verified inventory —1 November2026

Full goal remains ACTIVE/incomplete. The [acceptance reconciliation](test-results/2026-11-01-acceptance-reconciliation.json) and [current matrix](compatibility-matrix.md) supersede the older checkpoint summaries below. Direct read-only inventory again finds both physical Android devices and confirms their installed APK hashes:

| Item | Current evidence | Limit |
|---|---|---|
| DX340 | Android13/API33, eng.iBasso.20260812.181952; original-signer Companion0.1.0/code1 SHA dc53629d33cecb25fb381d464fe3e55656b35ca5575c32211da3971fbda7e775/source1e3c551 | Latest source/control/audio/reliability results remain scoped; automatic indication-timeout recovery unverified physically. |
| Pixel9a | Android16/API36 CP1A.260405.005; original-signer shared Remote0.2.0/code2 SHA95d29be69f09e90b978a6907e46d2ec9952b5a0676ccd0a7da0d36fa54d06bca/sourcee40b822 | Pending-browse loss/reconnect/fresh browse verified; current-build hearing/full acceptance incomplete. |
| Current Windows PC | Microsoft Windows11 Pro10.0.26300; Android Studio JBR21.0.7 and pinned Flutter3.41.4/ff37bef603469fb030f2b72995ab929ccfc227f0 directly verified | `adb` on PATH resolves to the existing WinGet scrcpy3.3.3 package, while signing preflight uses explicit Android SDK tools. No global toolchain/configuration change. |
| Android signing | Original private keystore remains present outside Git; original-signer update comparisons and installed hashes are in the dated reports | No private key is tracked or replaced; report certificates do not prove production distribution signing. |
| Owner Mac/iPhone | Current Xcode tool inventory fails spawn xcrun ENOENT in this Windows connection; actual Mac/iPhone/team availability question pending | Hosted macOS26.6.2/Xcode26.6/iPhoneAir iOS26.5 simulator archives are not an owner Mac/signing/phone-BLE inventory. Reported iOS27.2 remains unverified. |
| Watch/other DAPs | Hardware/OS not inventoried; Watch implementation gated on stable phones | No universal DAP or Watch support claim. |

Raw `artifacts/acceptance-reconciliation-20261101/inventory.json` and `xcode-tool-inventory.json` are ignored. This reconciliation changes no package, source engine, volume, bond, radio, network, storage or power setting. The last physical-case final snapshots remain paused37/headset(4), normal phone Disconnect and mounted SD; inspect fresh state before another test. Source versions remain Mango4.1.37/code240 and Apple Music6.5.3/code1599.

## Historical inventories

The following dated records retain their original conditions. Old Current/availability labels are historical; use the current section and docs/status.md before acting.

31 October device-switch checkpoint: shared phone **2dce4f99…/source5b8175d**, companion unchanged **58314b84…/sourcecf3bccc**. Context-invalidation guidance implemented in Kotlin/Swift;160 aggregate JVM/46 Flutter/10 Swift checks and Android build/lint plus both hosted Mac simulator jobs pass. Physical Pixel native album/queue synthetic invalidation now shows clear refresh guidance and recovers23 queue rows. Assisted-message physical test not executed because Mango optional UI mode was observed off (cause unconfirmed); Apple mode on, preserve current settings. [Current evidence](test-results/2026-10-31-refresh-background.md) retains first347.428s run interrupted by unexplained playback (single local Pause recovery), and repeat1779.414s/56 successful samples ending in device-read failure before30minutes. All successful repeat samples retained processes/services/paused sources/output37, but DX340 woke; no full background/sleep pass or post-return BLE read. Both devices disappeared from ADB before cleanup: final Disconnect and Pixel Wi-Fi restoration NOT VERIFIED/PERFORMED (last Wi-Fi0, original1); last sources paused37/proof false, grants retained. Resume by inspecting devices, ordinary Disconnect and restoring Wi-Fi as appropriate; never infer USB removal ended BLE. **Pending UX-01: improved app UI and original logos/icons**, [brief](ui-branding-plan.md); design not started. Full system ACTIVE/incomplete; physical iPhone/signing, actual SD/rescan, broader phone/audio/reliability/Watch remain open. Earlier paragraphs below are historical and retain their package scope.


Latest companion: original-key **58314b84…/sourcecf3bccc**, build/lint159 JVM tests, installed/pulled bytes match; four preference hashes unchanged across upgrade. Public storage monitor ACTIVE/2 retained volumes/0 actual callbacks. [Synthetic source and real-Pixel invalidation checks](test-results/2026-10-30-storage-invalidation.md) pass without playback. Pixel APK111… unchanged; saved grant reconnect works on583…. Final both sources paused37/proof false, Pixel disconnected/network restored, Pixel/JIMMYAH approvals retained. Actual SD events/new-build audio remain unverified; earlier audible6c… result retains its hash.

Latest controller: **Google Pixel9a, Android16/API36, CP1A.260405.005, patch2026-04-05**; shared0.2.0/code2 APK111a29f8…/source587ea78/original certificate24f48aa3…. Owner granted Nearby Devices/notifications and companion approval. Actual BLE browsing/one native Mango audible selection/reconnect/Pause is scoped in the [phone report](test-results/2026-10-30-pixel-first-bluetooth.md). Companion6c390636…/sourcead44610 unchanged; final Pixel disconnected/network settings restored, both sources paused37, Pixel/JIMMYAH grants retained. Older only-DX340 inventory below is historical.

30 October native boundary matrix:20/20 planned locations have matching original source states and individual owner audible confirmations on unchanged companion7129c307.../source0164a76;20 attempts/0 rejections.18 Album positions across5 parents plus first/last All Music rows include intros/endings, not20 unique qualified files. Later-page26/33/31 selections pass. Delayed confirmation snapshots2/3 had advanced and remain separate; helper revisions/provenance limits are retained. Fresh inventory22 albums/635 entries vs All Music500,63 requests. Seven planning/summary software tests pass; app code/build scope unchanged. Final both sources paused37/offline/proof false, host/both bindings healthy/all4 preference digests unchanged, PC grant retained without BLE/revoke actions. Read test-results/2026-10-30-native-mango-matrix.md and native-mango-listening-runbook.md. Full qualified-format/playlist/SD/native-context/phone/signing/reliability/Watch acceptance remains open.

30 October native Mango correction: raw Album ID2 selected the next song on04846d60..., so that attempt FAILED and was paused. Installed public source callback analysis explains one-based browser ordinals consumed as zero-based indices. Version-pinned dispatch translation keeps browser IDs/proofs unchanged and rejects old raw-ID approval until a new scheme confirmation. Native build/lint126 tests pass; original-key in-place companion7129c307.../source0164a76 installed/pulled/hash-checked. The owner separately confirms 白日夢 audible through the corrected experimental and production native-album paths (one distinct title). Both sources paused37/offline/volume proof false/services bound; controller and both optional-mode preferences unchanged, source-verification intentionally updated. One zero-frame post-upgrade Windows setup failure is retained; fresh saved-grant state/duplicate read passes and PC remains approved/disconnected, no revocation. See test-results/2026-10-30-mango-native-id-correction.md and its tracked sanitized evidence. Earlier20 folder/audio and PC queue results retain04846d60 scope. Full native/phone/format/SD/reliability/signing/Watch acceptance remains incomplete.

30 October fresh execution host: **JIMMYAH**, Windows26300/PowerShell7.6.5/Microsoft JDK21.0.9/pinned Flutter3.41.4, Android SDK under C:\Users\JimmyLeung\AppData\Local\Android\Sdk. This checkout cleanly resumedc4fb607; the exporting DESKTOP-T9ICUE4 below is a distinct historical host. Only DX340 d is attached. Actual original signing certificate24f48aa3... matches. Read-only two-sided bond inventory matches the actual current radio. Following identified owner approval, one held and one fresh saved-grant BLE read session pass; this PC stays approved/disconnected and other bonds were not changed. Both players paused37/offline/proof false, both browsing bindings healthy, baseline installed04846d60.../23c536e7... hashes unchanged. No signed physical iPhone/Mac or separate Android-phone inventory is inferred. Hosted Mac preparation run41026103457 separately passes on macOS26.6.2/build25G83, Xcode26.6/build17F113, Swift6.3.3 with iPhone Air/iOS26.5 simulator, no physical devices. All18 guards/nativeSwift5/sharedFlutter46 tests and staged simulator build/launch/captures pass; no signed iPhone/radio result. Details: test-results/2026-10-30-resumed-mac-provenance.md.

Historical resumption host **DESKTOP-T9ICUE4**, Windows11 build26300, JBR21.0.7/SDK under C:\Users\user/pinned Flutter3.41.4 in work/flutter; only DX340 d available. GitHub096601a builds native120/Flutter46 and diagnostic23 software tests here. Installed companion04846d60.../ordinary phone23c536e7... remain unchanged; fresh candidates are uninstalled. This PC has one successful protected/unapproved protocol-denial session followed by pairing/INFO/CCCD failures; its test pairing was removed, native re-pairing pending. JIMMYAH bond and its earlier evidence remain separate. See test-results/2026-10-29-github-checkpoint-resume.md and windows-continuation.md for current paths and final state. Earlier inventory paragraphs retain their historical scope.

Twenty Mango local-file selections across five album folders/three artist folders are separately user-confirmed audible:11 WAV/9 FLAC, all inspected headers48kHz/24-bit/stereo. Final two selections reached UI page3. All21 attempts use installed host04846d60...; one filename/title-tag verification failure is preserved, then corrected using the complete embedded title before a fresh5 selection. This is not a clean20-attempt or phone T08 pass. Eight header-parser checks pass separately from native108/unchanged Flutter42/iOS evidence. Both players paused37; volume proof remains disabled, both optional services bound, HiBy stopped. Full phone BLE/native album-playlist/SD/rescan/wider format/quality/reliability/Watch remain open. See test-results/2026-10-29-mango-listening-matrix.md.

Latest native host adds a bounded10-second/200-page metadata cache for Mango native browsing;108 JVM tests/build/lint pass. Installed companion04846d60... preserves four preferences and both browsing bindings. Actual read-only cached pages64–85ms versus fresh110–202ms in sampled local probes; refresh/source switching/expiry bypass or clear cache. Four assisted interruption/recovery regressions pass. Both players paused37; volume proof remains cleared. Native PLAY_ITEM still revalidates freshly twice; assisted UI pages remain live. Phone c24be4c/Flutter42/iOS40857287517 evidence is unchanged. The20 Apple audio confirmations remain scoped to earlier mixed builds; physical phone BLE, full Mango/SD/format/reliability/Watch remain open. See test-results/2026-10-29-native-page-cache.md.

Earlier checkpoints below retain their recorded package/test scope.

Resumed host JIMMYAH uses Microsoft JDK21.0.9 and SDK/pinned Flutter3.41.4 under C:\Users\JimmyLeung\AppData\Local. Earlier JBR/Users-user paths below describe the preceding environment; windows-continuation.md has current exact paths. Windows native pairing reports ENCRYPTION_AND_AUTHENTICATION; four earlier approved protocol reads/fresh post-revocation denial passed, while later ATT1/approval/INFO failures remain unresolved. Companion approval currently absent, OS bond retained. Only DX340 d is connected. AMP15 phone-out Mango and Apple37→36→37 local steps were each user-confirmed audible in92b5f9c2...; later host restarts clear memory proof. Current companion469ce971.../phoneb12f83e4... correspond to application source c24be4c. Twenty offline Apple selections across five albums/two playlists are user-confirmed audible, with four rejections retained across24 attempts/pre-post-fix builds. Shared iOS40857287517 passes42 Flutter tests/build/launch; native40850675500 covers unchanged Swift source. Physical phones/signing remain unavailable. HiBy currently stopped after authorized isolation; both intended players paused37 and both browsing services enabled/bound.

| Component | Result | Evidence |
|---|---|---|
| Development host | VERIFIED current: Windows11 Pro10.0.26300, Android Studio JBR21.0.7 selected per process; Android SDK available | Current Windows/SDK inspection; windows-ble/windows-version.json and preceding build reports |
| PC Bluetooth diagnostic central | VERIFIED: Intel Wireless Bluetooth, driver24.20.0.3, radio already On; WinRT BLE/central support | Real discovery/GATT/unpaired-denial checks in test-results/2026-10-29-windows-ble.md. Authenticated OS bond/four approved reads/fresh revoked denial verified in test-results/2026-10-29-authenticated-windows.md; intermittent failures/live revocation remain open. Not a phone substitute |
| Android toolchain | VERIFIED: Gradle 8.14, AGP 8.11.1, Kotlin 2.1.10, compile/target SDK 36, minimum SDK 31 | Project configuration; Android builds |
| USB target | VERIFIED: iBasso DX340, Android 13 / API 33 | `adb -s d shell getprop` |
| Exact system build | VERIFIED: `DX340-userdebug 13 TKQ1.221013.002 eng.iBasso.20260812.181952 release-keys` | getprop ro.build.display.id |
| Security patch | VERIFIED reported: 2022-10-05 | getprop ro.build.version.security_patch |
| Firmware marketing version | NOT TESTED: reported 1.09.851 not independently confirmed | User input; exact Android build above |
| Mango | VERIFIED installed: `com.ibasso.music`, 4.1.37 / code 240 | dumpsys package; companion probe |
| Apple Music | VERIFIED installed: `com.apple.android.music`, 6.5.3 / code 1599 | dumpsys package; companion probe |
| BLE feature | VERIFIED reported by PackageManager; advertiser/GATT callbacks plus real Windows over-air discovery, uncached service enumeration and unpaired attribute denial | test-results/2026-10-29-windows-ble.md.5 awake/5 USB-powered screen-off discovery rounds; later authenticated Windows reads verified separately; no physical phone/long-duration pass |
| iPhone | NOT TESTED: iOS 27.2 user reported; model/build unknown; unavailable to session | User confirmed only DX340 is connected |
| Android controller | VERIFIED Google Pixel9a/Android16/API36 CP1A.260405.005, patch2026-04-05; shared0.2.0/code2 installed, protected BLE/one selected-track audio/reconnect/Pause sampled | [First Pixel report](test-results/2026-10-30-pixel-first-bluetooth.md); full phone matrix open |
| User's Mac/Xcode/signing | BLOCKED: no access; exact macOS/Xcode/signing account unknown | Windows environment inspection; physical iPhone deployment still requires this |
| Development-only hosted Mac | VERIFIED macOS26.6.2/build25G83, Xcode26.6/build17F113; iPhone Air simulator/iOS26.5 | GitHub CI run40691819981, downloaded logs and native screenshot. No real iPhone/radio claim |
| Watch | NOT TESTED: model/watchOS unknown; phone stability gate not met | Plan P9 |
| Output | USER REPORTED AMP15 phone out; correct Mango and Apple selected-track audio confirmed | Gain/volume mapping/audio quality NOT MEASURED |
| Collection | PARTIAL: current source-exposed Mango All Music500 unique IDs; Apple metadata sampled5 albums/2 playlists; physical files/SD layout/full formats unknown | original-key-upgrade.md and source-library-inventory.md test reports. Metadata/native IDs are not full physical storage or audio acceptance |
| Flutter toolchain | VERIFIED3.41.4 stable/Dart3.11.1, revision ff37bef603469fb030f2b72995ab929ccfc227f0 | User selected shared phone UI; release Android build/lint/9 Dart tests and iPhone simulator build/launch passed. License first-run warning was an earlier inventory result, not a failed final build |

Bluetooth MAC and unrelated notifications are omitted from tracked reports. Raw ADB dumps stay under ignored artifacts/. No root, firmware changes, Wi-Fi setup or source replacement performed.

The early29 October rebuild initially failed signing preflight because this PC's default key differed (test-results/2026-10-29-elapsed-position.md). That historical gate is resolved: the user supplied the original key, it was verified outside Git and both apps were upgraded in place. Current companion40114ff8.../shared phone09aaae78... use that identity; default key/global environment stayed unchanged. Current package/navigation evidence is in test-results/2026-10-29-mango-prefetch.md; preceding controller-management evidence is in test-results/2026-10-29-controller-management.md. The checkout uses process-local JBR21.0.7 and pinned Flutter3.41.4 under work/flutter; global Flutter remains3.41.7. Only DX340 is connected over USB. This PC's newly verified BLE radio provides a real diagnostic central, but no physical Android/iPhone or current Mac build is available. Windows authenticated pairing consent and listening availability are pending user steps; no new audio result is inferred.
