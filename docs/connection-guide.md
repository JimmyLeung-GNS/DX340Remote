# Connecting your phone to the player

**Open Remote on an approved phone.** Leave Bluetooth on and phone control enabled on your player. Remote reconnects to the saved player on launch and when you return to it. Music stays in the existing player app. Everyday control uses Bluetooth with no Wi-Fi, hotspot or internet dependency.

Once phone control is ready, press **Home** or **Back**, or choose **Keep running in background** to close the Companion window. Home keeps an open settings panel or phone request available for your return. The Bluetooth service has its own notification. You can turn the display off. Avoid swiping Companion away in Recents on DX340. Its firmware has stopped the service and removed optional browsing access after a swipe.

| What happened | How to reconnect |
| --- | --- |
| You left Companion with Home, Back or its background button | Open Remote. Leave the player in your bag. |
| You turned off Bluetooth on the player | Turn it back on. Companion becomes available again while its service is running. You can also open Remote first. Leave it open while the player starts. |
| Companion says **Restoring phone control** | Leave Bluetooth on. Companion will try again automatically. You can close its window. |
| Companion says **Bluetooth needs a restart** | Reopen Companion once after a temporary failure. If the message remains, tap **Restart phone control** and then Connect on the phone. |
| Remote shows **Reconnecting** | Give it a moment. Remote retries by itself. If you cancel, tap **Connect** when you want control again. |
| Remote shows **Waiting for DX340** | Leave Remote open. After the usual retries it can wait up to three more minutes for your saved player. If you leave the app during this extra wait, opening Remote again starts another attempt. |
| The player stopped the app | Reopen Companion once. It restores enabled phone control, including when Bluetooth is still off. If the phone stopped waiting, reopen Remote or tap **Connect to DX340**. |
| You chose **Disconnect** or **Cancel connection** on the phone | Tap the saved player’s **Connect** button to start again. Your approval is retained. |
| You chose **Stop phone control** in the player notification or **Stop Bluetooth remote** in Advanced | Choose **Enable phone control** on the player. Stopping is remembered across launches. |
| The player rebooted | Open Companion once. For future restarts there is an optional **Resume phone control after restarting the player** checkbox under **Manage permissions and startup**. Its boot behavior depends on firmware and still needs physical testing. |

None of these steps needs a new pairing window for an approved, bonded phone. Recovery discards pending commands. Check the current track before trying an interrupted action again.

## First setup

1. Open Companion and enable Bluetooth. If needed, open **Manage permissions and startup** to grant playback access. Disconnect any current controller before adding a new phone.
2. Choose **Set up first phone**. If a controller is already approved, choose **Enable phone control** if shown, then **Set up a new phone**.
3. On the phone, open Remote and tap **Connect** from Player or Setup. Allow Bluetooth or Nearby Devices access. Choose the intended player if a list appears.
4. Confirm matching system codes on both devices if prompted. Check the notification shade for an Android pairing request.
5. In Companion, find **Phone request**. Check the identity and tap **Approve** for that phone. Remote checks the approval automatically. Player opens the controls directly. If you started on Setup, choose **Open Player**.

If the window expires, reopen phone setup on the player and retry **Connect** if needed. A system bond and Companion approval are separate. For iPhone, see [personal installation without the App Store](iphone-without-app-store.md).

## Browsing and playback

Use Player, Library and Queue for the capabilities available from the chosen source. Optional Apple Music downloads and Mango folders/playlists browsing need the DX340 awake and unlocked. These options can stay enabled. For a dark player, use ordinary supported controls and the native Mango library. **Version not verified** means Companion cannot drive those app screens. Granting Accessibility access cannot fix a version mismatch. Apple Music 7.0.3 on the tested player is outside the previously verified 6.5.3 adapter. Leave downloads managed by Apple Music on SD Card.

Select a song once. An hourglass marks the song while the player responds. Wait for the result before choosing a different song. If Library reports that a source is unavailable, tap **Back to Player** to use its available controls.

If Mango shows a title but stops, its music index may point to an old file. When offered, use **Open local folders** and select the actual file once. If a page expires, browse again. A second track with the same title can be a different queue entry. Check Player first if you see a selection warning.

If Mango folders say **browsing isn’t running**, open **Companion → Manage browsing → Open Accessibility settings** on the player. If **DX340 Mango browsing** is already on but stays inactive, turn just that service off and on again. Tap **Browse source library** once on the phone. You can keep using the supported playback controls and native albums without this step.

If Queue says **Read-only queue**, choose tracks from **Library**. Some sources only allow the queue to be displayed. Those entries stay disabled.

If browsing asks you to close a dialog, check the music app on the player, handle its prompt locally, then browse again from the phone. The remote leaves source-app prompts for you to decide.

Mango can keep an old SD-folder listing. A fresh SD-root browse may briefly switch the player through Internal Storage and back to reload it. If an old folder was removed, browse again after the error. Remote leaves that choice to you.

If **SD Card** is unavailable, check the card on your player and browse again after it is mounted. Internal Storage stays separate. You may need to clear a stale SD screen on the player.

## If connection needs attention

| What Remote shows | What to do |
| --- | --- |
| Bluetooth is off | On Android, tap **Turn on Bluetooth** and allow the system prompt. On iPhone, turn on Bluetooth in Settings and return. If you disconnected intentionally, tap Connect. |
| Allow Bluetooth access | Allow Nearby Devices/Bluetooth access. If Android no longer asks, use Open app settings → Permissions → Nearby devices → Allow, then return and Connect. |
| Approve this phone on your player | Open Companion's new-phone setup and approve the identified requesting phone while the attempt is live. |
| Another controller is connected | Choose **Take control on this phone** on the current tab to switch. Your music stays on the player. Cancel leaves the other controller in charge. |
| Switching control | Wait for the player to confirm. If control changed in the meantime, tap **Connect** to check again. Remote never repeats the switch automatically. |
| The offer to switch ended | Tap **Connect** on the phone to check who has control. If needed, choose **Take control on this phone** again. |
| Control moved to another device | Tap **Connect** when you want to control the player again. Confirm a switch only if needed. |
| Connection needs another try / timed out | Make sure Companion has phone control enabled and the player is nearby, then Connect again. For an already approved phone, another pairing window is normally unnecessary. |
| Your saved player is unavailable | Use Setup → Choose another player only when you intend to change players. Remote does not silently substitute another player. |
| A library page is stale | Browse again or refresh Queue before selecting. Repeatedly tapping an old song does not recover a stale page. |

The [December tests](test-results/2026-12-16-connection-recovery.md) cover both startup orders, the player window closing, returning after more than 30 minutes with Remote stopped, a short interruption during playback, a late return after about two minutes without Bluetooth and Android restarting the service after ordinary process loss. Recents removal, a force-stop, reboot and device power-off are different cases. Remote cannot turn on a powered-off player.

This guide describes the current shared interface. The physical tests cover the DX340 and Pixel 9a at the versions in [status](status.md). iPhone signing and Bluetooth still need a real device. Other players need separate verification. Native reference apps and older APKs may have different labels. Keep existing approvals and system bonds when reconnecting.
