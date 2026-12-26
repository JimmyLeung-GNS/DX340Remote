# Use DX340 Remote on your own iPhone

**26 December 2026.** For the current timing and lyrics fixes, [check both installed builds](mac-iphone-quickstart.md#check-the-installed-builds-first) before and after personal installation. Use the ordinary iPhone app and LyricsLive **0.2.0 (7)** plus Watch and launcher **0.2.0 (8)**. Retain the existing bundle IDs, approved team, data, Bluetooth approvals and pairings. The earlier device packages below predate these fixes.

**Live Lyrics, 22 December 2026.** Use a fresh build from this checkpoint for the revised iPhone screens, lyrics reader and Lock Screen extension. The older Remote 65 package below predates these changes. Keep the embedded `PlugIns/LyricsLive.appex` when signing. Sign Runner and LyricsLive with the same development team and distinct identifiers. The extension’s identifier is the app’s ID followed by `.LyricsLive`. A signing tool that strips extensions cannot provide Live Lyrics. The automatic workflow checks unsigned device packaging and only returns a JSON summary for that step. Use the separate [private transfer](#build-a-new-copy) or build locally for installation. Personal signing and physical Bluetooth still require an iPhone.

**Build scope, 21 December 2026 (Hong Kong).** The unsigned device package linked below is from `df932e6` (Remote 65). Its archive integrity, bundle identifier, version and recorded SHA-256 were rechecked locally. The newer output checks, direct Player shortcuts, artwork viewer, numbered Mango queue, live Apple Music queue refresh, Music folder and queue search, controls in Lyrics and iPhone Bluetooth restoration fixes require a new [build and physical check](mac-iphone-quickstart.md). The earlier archive does not include those changes. Personally signed physical iPhone and Bluetooth testing is still open.

The shared Remote uses Core Bluetooth to control Companion. Music plays through the apps on your player. You can install Remote for personal testing without submitting it to the App Store or using TestFlight.

With a Mac, use Xcode and your Apple Account. With only Windows, use a local signing tool you trust and the unsigned iPhone build. **An unsigned IPA needs an Apple signature and provisioning profile before it can run.** Android APKs, the Android debug keystore and iOS Simulator builds cannot substitute for those.

This build targets iOS 17 or later. A free Personal Team profile lasts **seven days**. Renew before expiry. Keep the same account, team and resulting bundle identifier across updates to retain app data when possible. Changing identity or deleting the app can require setup again. See [Apple’s account limits](https://developer.apple.com/help/account/basics/about-your-developer-account/) and [testing on development devices](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices).

## From Windows

1. The [20 December unsigned build](https://github.com/JimmyLeung-GNS/DX340Remote/actions/runs/50528478003) includes Music folders, saved covers and on-demand lyrics. For downloaded Apple Music it includes [Play from start and Shuffle](test-results/2026-12-19-apple-library.md#start-and-shuffle-a-downloaded-playlist), [one tap back to playlist controls](test-results/2026-12-19-apple-library.md#one-tap-back-to-the-controls), [song search](test-results/2026-12-19-apple-library.md#finding-a-downloaded-song), [cancellation of pending selections on edit](test-results/2026-12-19-apple-library.md#editing-a-search-while-the-player-is-responding), [returning to Songs after a dropped search](test-results/2026-12-19-apple-library.md#bluetooth-drops-during-a-downloaded-song-search) and [reopening Albums after a Bluetooth interruption](test-results/2026-12-19-apple-library.md#bluetooth-drops-during-a-song-selection). It passed the build and file checks. Personal signing and Bluetooth on a physical iPhone are still unverified. On the build PC the verified unsigned copy is at `artifacts/iphone/df932e6e4c049e798a9094fd06fd63d92d86febc/DX340Remote-unsigned.ipa`. Its SHA-256 is `656ed9e650234bae9c12ffa1b012c3c2a556eb9311f1f59ca91357d975f35e88`. The file is excluded from Git. If missing, follow [Build a new copy](#build-a-new-copy) and compare with the receipt from the new run.
2. Choose a signer. [Sideloadly](https://sideloadly.io/) supports Windows USB installation of a personal IPA. Check its current Windows requirements before changing any Apple drivers or tools. This third-party software needs access to your phone and Apple sign-in. If you prefer an Apple-only route, use Xcode. **Keep credentials and two-factor codes out of Git, workflows, logs and chat.**
3. Connect and unlock the iPhone over USB. Trust your own PC when prompted. Choose the iPhone and local IPA in the signer. Use normal Apple ID signing with your own account. Leave code injection, tweaks, extra libraries and cloning off. If the signer needs a unique identifier, record the resulting identifier locally for updates.
4. Complete any Apple sign-in, profile trust and Developer Mode prompts on your devices. Check **Settings → General → VPN & Device Management** for trust and **Settings → Privacy & Security → Developer Mode** if requested. Follow [Apple’s Developer Mode guidance](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). Open DX340 Remote and allow Bluetooth.
5. Renew using the same signer before expiry. [AltStore Classic for Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) with its [My Apps refresh controls](https://faq.altstore.io/altstore-classic/your-altstore) is another option. Pick one route and follow its current prerequisites. Signing or renewal may require a computer and internet access. Everyday playback control uses Bluetooth.

## From a Mac with Xcode

Follow [Mac/iPhone test commands](mac-iphone-quickstart.md#1-inventory-before-choosing-a-device). Use the shared `phone/ios/Runner.xcworkspace`, an Apple Account in Xcode and your signing team. Select the physical iPhone as the destination, use automatic signing, and register a unique bundle ID if required. For the staged commands, pass the same ID with `--bundle-id`. Build the ordinary Release app from `lib/main.dart`, then install the checked build. See [Flutter’s iOS setup](https://docs.flutter.dev/platform-integration/ios/setup).

For a personal identifier use the project setting `DX340_APP_ID`. The staged command sets this automatically. Keep each target’s own bundle identifier expression intact. Verify both targets under Signing & Capabilities. After setup, try [a timed document](connection-guide.md#read-lyrics-on-the-phone), allow Live Activities, start one from the open app and check the same song while locked. Confirm pause, seek, next song, dismissal and loss of Bluetooth separately.

## Pair once, then connect from your phone

1. Disconnect any active controller before enrolling a **new** phone. Existing controller approvals remain saved.
2. On your player, turn on Bluetooth and start Companion. Choose **Set up first phone** or **Set up a new phone**. Allow Bluetooth and grant playback access if needed.
3. On iPhone, open Remote and press **Connect**. Choose the intended player if more than one appears. Confirm matching system pairing codes if prompted. Review the identified phone in Companion and approve it. If the window expired, reopen setup. Remote checks approval automatically.
4. Once connected, press **Home** or **Back**, or choose **Keep running in background** on the player. You can turn off its display. Opening Remote should reconnect to its saved player. If the player firmware stopped Companion, reopen it once. If **another approved phone** owns the link, explicitly choose **Take control on this phone**. This never starts music on its own.
5. **Disconnect** or **Cancel connection** stops automatic reconnection on that phone until you choose Connect. **Stop phone control** on the player stays off until re-enabled. Native playback controls and supported Mango library pages can work with the display off. For Apple Music and other screen-assisted actions, enable the [optional services](connection-guide.md#one-time-choices-on-the-player) on a supported app version. The player can wake for an explicit request. A secure lock needs local unlocking.

For physical acceptance, record the iPhone model and OS, signed bundle ID, build hash and player version. Check the song and volume before playing. Verify a fresh read, deliberate play/pause, background/return, a Bluetooth interruption, intentional Disconnect and a second launch. Verify takeover separately with two approved phones. Signing and simulator launches leave physical Bluetooth untested.

For the current library tests, start with both players paused and put the DX340 to sleep. From the iPhone, use **Library → Apple Music → Playlists** and choose a downloaded playlist. Try **Play from start**, **Shuffle**, then **Play from start** again. Check the first song, the changed queue and the original order on return. In **Songs**, edit a search while the player is locating a distant row. Check that only a new tap can start the song. Separately, interrupt Bluetooth on the player while a search is opening. After the saved connection returns, look for **Open Songs**. Check for no replay and a fresh list on one tap. Record any missing controls or delay using the [phone reliability procedure](phone-reliability-runbook.md).

### Check Live Lyrics on a personal iPhone

1. For this check, use [the sample LRC](../phone/test_support/Glass-Harbor.lrc) in Files and a named song longer than 1:20. In **Player → Lyrics → Add lyrics**, choose **Open LRC or TXT file**. Leave this test copy unsaved.
2. At 0:30, look for **Paper boats** and **紙船**. At 0:35, the active line becomes **City lights**. Pause and check that the highlight holds. Seek back to check the first cue again. This example follows the time of the playing track and contains no recording.
3. If the words can be visible to others, choose **Live Lyrics → Show on Lock Screen**. Compare the visible lines and paused indicator on the locked phone with the player time. On compatible hardware, expand Dynamic Island. Record the actual update delay. If the phone shows a refresh notice, record that separately.
4. Dismiss the activity, check that the phone stops sharing, and repeat with a song change and a Bluetooth interruption. Check that an earlier activity cannot show the next song’s words. A foreground reader test alone covers none of these background actions.

### Returning to Remote while the player is unavailable

Use a build containing the 21 December iPhone reconnect changes. The earlier unsigned IPA does not include them. These steps still need a personally signed physical iPhone.

1. Start with an approved iPhone, paused music and wired output. Leave the Companion service running and close its window. Record the starting level and both positions. Ensure nothing else needs the player's radio before testing an interruption.
2. Interrupt only the player's Bluetooth. During the initial **Waiting** period, leave Remote and return twice. Check the connection report. Returning to the phone should preserve the same pending wait. It should not start a second search or extend the original deadline.
3. Restore the radio. Check that the saved phone returns to live controls and there is exactly one successful HELLO and AUTHORIZE for the new link. Confirm no playback command and no change to either paused song. Test Play and Pause separately after verifying the active output.
4. In a separate trial leave Remote during the final **3 more minutes** wait. That extra wait should end. Opening the app again may begin a new attempt. Repeat with **Cancel connection**. Cancellation must persist until an explicit Connect.
5. On a system restoration, check that a connected player discovers the service once and requests authorization once. If the exact restored TX characteristic is [already subscribed](https://developer.apple.com/documentation/corebluetooth/cbcharacteristic/isnotifying), it should go directly to HELLO. Otherwise check for one successful subscription first. Both paths need fresh authorization. Record system restoration separately from an ordinary foreground return or a manual force quit.
6. If the system has no cached peripheral for the approved identifier, record the saved-player search. Another nearby player should be ignored. After the exact player is found, a connection failure should lead to the remaining direct attempt without repeating the scan. Verify **Cancel connection** stops that attempt. If this situation does not occur, leave the case open. Preserve pairing and stored approvals.
7. During a saved reconnect, interrupt the link while Remote is subscribing to player updates. Capture which callback arrived first. If the [subscription callback](https://developer.apple.com/documentation/corebluetooth/cbperipheraldelegate/peripheral%28_%3Adidupdatenotificationstatefor%3Aerror%3A%29) reports a [link loss](https://developer.apple.com/documentation/corebluetooth/cberror-swift.struct/code) before the disconnect callback, the phone should retain automatic return for that player. Expect a bounded retry and a fresh HELLO and AUTHORIZE, with no command replay. If the error cannot be reproduced, record the observed order and leave this case open. Keep genuine pairing failures and user cancellation separate.

Apple describes [restoring peripherals and existing subscriptions](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/CoreBluetoothBackgroundProcessingForIOSApps/PerformingTasksWhileYourAppIsInTheBackground.html). The [Apple connection API](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/connect%28_%3Aoptions%3A%29) keeps a pending request until completion or cancellation. [Cancellation](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/cancelperipheralconnection%28_%3A%29) returns before the underlying radio link necessarily closes. Remote retains its own time limits. A [system restoration](https://developer.apple.com/documentation/corebluetooth/cbcentralmanagerdelegate/centralmanager%28_%3Awillrestorestate%3A%29) can return a player that already has a connection in progress.

### Using the new search controls

With an approved, personally signed iPhone and a build containing `4911ec5`, leave the player asleep. Open Queue and tap the magnifying glass. Find a song further down the list, then use × to clear the query and **Cancel** to return. Check that the player has stayed asleep and playback has stayed paused while typing. Tap the song once and compare the displayed title, state and advancing position with the existing source. For Apple Music, compare the new first song after the live update. For Mango, verify the selected queue number. Check one fresh **Music folders** search separately. Selecting an actual file can wake Mango.

Record those results under the new device build and signer profile type without collecting private signing data. [The shared phone runbook](phone-reliability-runbook.md#find-a-song-in-the-current-queue) lists the controls, recovery and accessibility checks.

## Build a new copy

A hosted Mac handles the [Flutter iOS build](https://docs.flutter.dev/deployment/ios). The Windows PC can prepare the public transfer certificate, start the run and recover the unsigned package. No Apple account or signing credential goes to GitHub. The [shared phone workflow](../.github/workflows/phone-verification.yml) accepts a public certificate on a manual run. This job runs only on the public repository. No signed or plaintext IPA is uploaded.

From the repository root on the receiving PC, use Python 3 and OpenSSL 3. Set the `OPENSSL` environment variable to the executable path if needed.

```powershell
python -m unittest discover -s scripts -p 'test_iphone_transfer.py'
python scripts/iphone-transfer.py recipient
```

The second command creates a seven-day transfer certificate and prints **only its public Base64 value**. Keep `work/iphone-transfer/local.pem` private on this computer. The tool refuses to overwrite a key directory. To reuse the public certificate before it expires, run the following in PowerShell.

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path work/iphone-transfer/recipient.der)))
```

If expired, first finish opening pending downloads with the original key, then move the old directory into secure private storage before generating another. The transfer certificate and Apple provisioning profile serve different purposes.

In [GitHub Actions](https://github.com/JimmyLeung-GNS/DX340Remote/actions/workflows/phone-verification.yml), select **Run workflow**, choose `codex/source-recovery-checkpoint` and enter just the public value in **recipient**. Leaving it empty runs the simulator and unsigned Release checks without returning an IPA. Verify the selected run and its 40-character commit. Download `shared-phone-unsigned-encrypted` within one day and unzip its two files into a fresh directory under `work/`. Take the commit from the trusted run page independently of the downloaded receipt.

```powershell
python scripts/iphone-transfer.py open work/iphone-download YOUR_40_CHARACTER_RUN_COMMIT
Get-FileHash -Algorithm SHA256 artifacts/iphone/YOUR_40_CHARACTER_RUN_COMMIT/DX340Remote-unsigned.ipa
```

The runner checks the ordinary target, device platform, app tree and arm64 binaries, encrypts the IPA, then returns the ciphertext and receipt. The receiver checks the requested commit, recipient, both digests, package paths, bundle identity, iPhoneOS platform, Bluetooth usage and background declaration. Verify the GitHub run provenance before trusting the files. Encryption protects the transfer. Apple signing and physical testing are separate steps.
