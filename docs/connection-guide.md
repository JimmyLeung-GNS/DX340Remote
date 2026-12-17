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

None of these steps needs a new pairing window for an approved, bonded phone. Recovery discards pending commands. Check the current track before trying an interrupted action again. If another approved phone changed the music app, check **Player → Music app** as well.

## First setup

1. Open Companion and enable Bluetooth. If needed, open **Manage permissions and startup** to grant playback access. Disconnect any current controller before adding a new phone.
2. Choose **Set up first phone**. If a controller is already approved, choose **Enable phone control** if shown, then **Set up a new phone**.
3. On the phone, open Remote and tap **Connect** from Player or Setup. Allow Bluetooth or Nearby Devices access. Choose the intended player if a list appears.
4. Confirm matching system codes on both devices if prompted. Check the notification shade for an Android pairing request.
5. In Companion, find **Phone request**. Check the identity and tap **Approve** for that phone. Remote checks the approval automatically. Player opens the controls directly. If you started on Setup, choose **Open Player**.

If the window expires, reopen phone setup on the player and retry **Connect** if needed. A system bond and Companion approval are separate. For iPhone, see [personal installation without the App Store](iphone-without-app-store.md).

## Browsing and playback

**Music** opens the folders under Internal storage → Music. If Library remembers the last folder you visited, tap **Music** at the top again to return to the folder list. **Apple Music** starts with the playlists downloaded on the player. Switch between them at the top of **Library**. The phone waits for the player to confirm the selected source. Companion remembers the music app you last chose from an approved phone. If Companion restarts, it tries that app first if it is still available. Choosing an app or reconnecting does not start a song.

### One-time choices on the player

Open **Companion → Manage browsing**. You can leave these options on and close the Companion window.

1. Tap **Choose Music folder** and grant access to **Internal storage → Music**. Companion keeps read access only. Remote can now list these folders with the display off. The menu beside **Music** still opens Mango categories.
2. Enable optional Mango browsing to play a WAV or FLAC through Mango. Enable optional Apple Music browsing for downloaded music. Use **Open Accessibility settings** to grant only the corresponding services. **Version not verified** means the installed version needs separate testing. The current Apple layout was checked on 7.1.0 (1635) in English.
3. To play files or browse Apple Music without reaching for the DX340, choose **Let the phone wake this player for music**. A request may light the screen, dismiss a swipe-only screen and bring the music app forward. A secure lock or a prompt in the music app can still require you. Ordinary reconnection and listing the chosen Music folder do not need this.
4. For images, choose **Show Apple Music cover previews on the phone**. On this DX340, Companion temporarily captures the visible screen, checks the Apple Music layout and sends small cover crops to the approved phone. It does not save a screen image. Leave this option off for text-only library browsing.

### Browse once, reuse covers offline

1. **While the player is online**, open **Library → Apple Music** on the phone. Browse Playlists, Artists, Albums or Songs. The phone saves the small previews it receives over Bluetooth. The phone itself can stay offline.
2. **To save more without scrolling**, tap **Save covers** in the top bar of an open Apple Music section. On a small screen, use the download icon. This action appears when previews are enabled and the section has more pages. Remote reads up to four more pages of that section, including a page already loading. Stay in Library. Tap **Stop** to finish after the current read. The app does not open each album, download songs or start playback. Several items can share a picture. The number shown at the end is the total on this phone.
3. **For a blank tile**, open the album or playlist while the player is online. Give Apple Music a moment to show the artwork, then return to the list. Remote can use the larger image to fill the tile. Unseen, hidden or unrecognized pictures can stay blank. Internet access alone does not scan the whole library.
4. **Check the count** in **Setup → Apple Music covers**. The number counts distinct saved previews on this phone across players. Two sizes of the same cover can count separately. Temporary previews are excluded. If a save failed, free some space and browse that page again. The phone can save a matching preview it still has in memory. **Cover options → Clear saved covers → Clear** removes library previews for all players on this phone. Music stays on the player. To stop receiving new images, turn off previews in Companion.

When you are out, browse the same player over Bluetooth. Remote reuses a saved preview when it can identify the same item. On the first visit after an update, the player may send some pictures again. On later visits the phone tells the player which pictures it already has for that page. The list and playback commands still come from the player. The phone keeps up to 512 preview entries and may remove them to free space. After you select a song in an album, Remote can show its saved cover while it waits for the matching track picture. It keeps up to 100 track pictures separately. **Clear saved covers** clears library previews only.

Scroll to see more. Supported lists load the next rows automatically. After saving covers, tap the item you want once. **Finding your selection…** means the phone is checking the current row on the player. After loading several more pages, finding an earlier song can take 15 seconds or longer. If the library has changed, reopen the section and choose the item again. You can tap another section once while more tracks load. If you see **Opening Albums…**, Remote is finishing the current read before it switches. If you leave Library or lose the connection, the switch is canceled.

Apple Music search filters the rows loaded so far. Clear the filter to continue scrolling. In an album or playlist tap a track, or use **Play first song** when available. On an expired page, the reload icon reopens the section without playing anything. In **Player**, tap **Lyrics** for the current Apple Music song. Some songs have no available words or only an excerpt. Closing the sheet discards the text. Keep Apple Music downloads managed by Apple Music on **SD Card**.

### When playback changes

Tap the song once. A progress indicator marks your choice while the player responds. During that time, tapping another row does nothing. To change songs, wait for the indicator to clear and tap the song you want. If Library reports that a source is unavailable, tap **Back to Player** to use its available controls.

**After changing headphones**, allow a moment for the output to settle. Check the volume number for the new output. The DX340 can remember a different number for each route. Open **Player** on your phone. If playback has continued, leave it playing. If paused, tap **Play** once. When Mango stops and resets the position, tap **Restart** once to start that track from the beginning. It can take about three seconds to confirm. In [the DX340 tests](test-results/2026-12-17-bluetooth-output.md), this worked with the screen off and without Refresh.

If a song request was interrupted, check Player before trying again. You can save a report under **Setup → Connection help** without reconnecting or starting a song.

If Mango shows a title but stops, its music index may point to an old file. When offered, use **Open local folders** and select the actual file once. If a page expires, browse again. A second track with the same title can be a different queue entry. Check Player first if you see a selection warning.

If Mango folders say **browsing isn’t running**, open **Companion → Manage browsing → Open Accessibility settings** on the player. If **DX340 Mango browsing** is already on but stays inactive, turn just that service off and on again. Tap **Browse source library** once on the phone. You can keep using the supported playback controls and native albums without this step.

If Queue says **Read-only queue**, choose tracks from **Library**. Some sources only allow the queue to be displayed. Those entries stay disabled.

If Remote reports an Apple Music region notice, check the notice on the player and handle it there. Then use the reload icon in Library. The app never accepts a music-service prompt on your behalf.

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
