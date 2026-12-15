# Connecting your phone to the player

**Open Remote on an approved phone.** Leave Bluetooth on and phone control enabled on your player. Remote reconnects to the saved player on launch and when you return to it. Music stays in the existing player app. Everyday control uses Bluetooth with no Wi-Fi, hotspot or internet dependency.

On the player, choose **Keep running in background** to close the Companion window. The Bluetooth service has its own notification. You can turn the display off. Avoid swiping Companion away in Recents on DX340. Its firmware has stopped the service and removed optional browsing access after a swipe.

| What happened | How to reconnect |
| --- | --- |
| You closed the screen or used Home | Open Remote. Leave the player in your bag. |
| You turned off Bluetooth on the player | Turn it back on. Enabled Companion resumes advertising while its service is running. |
| Companion says **Restoring phone control** | Leave Bluetooth on. Companion will try again automatically. You can close its window. |
| Companion says **Bluetooth needs a restart** | Reopen Companion once after a temporary failure. If the message remains, tap **Restart phone control** and then Connect on the phone. |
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

Use Player, Library and Queue for the capabilities available from the chosen source. Optional Apple Music downloads and Mango folders/playlists browsing need the DX340 awake and unlocked. These browsing options can stay enabled; ordinary supported playback controls and optional screen-assisted browsing have different requirements.

If Queue says **Read-only queue**, choose tracks from **Library**. Some sources expose a queue for display without supporting selection from it; those entries stay disabled.

If browsing asks you to close a dialog, check the music app on the player, handle its prompt locally, then browse again from the phone. The remote leaves source-app prompts for you to decide.

Mango can keep an old SD-folder listing. A fresh SD-root browse may briefly switch the player through Internal Storage and back to reload it. If an old folder was removed, browse again after the error; the remote does not retry that folder action.

If **SD Card** is unavailable, check the card on your player and browse again after it is mounted. Internal Storage stays separate. A cached SD screen can still require local player handling; the current test report records that limitation.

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

The [earlier background process test](test-results/2026-10-31-host-automatic-recovery.md) covers Android restarting a service after ordinary process loss. Recents removal, a force-stop, reboot and device power-off are different cases. Remote cannot turn on a powered-off player.

This guide describes the current shared interface. Recorded physical checks cover the DX340 and Pixel9a at the package versions in [status](status.md); iPhone device signing/Bluetooth and wider player compatibility remain unverified. Native reference apps and older APKs may have different labels. Keep existing approved controllers and system bonds when troubleshooting; do not remove them as a routine reconnect step.
