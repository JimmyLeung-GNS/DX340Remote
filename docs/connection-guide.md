# Connecting your phone to the player

**Open Remote on an approved phone.** Leave Bluetooth on and phone control enabled on your player. Remote reconnects to the saved player on launch and when you return to it. Music stays in the existing player app. Everyday control uses Bluetooth with no Wi-Fi, hotspot or internet dependency.

**Use more than one remote.** With the shared-control Companion, open Remote on each approved phone or Watch. Leave the first one connected. Check the connection count in Companion and wait for the current track and level on each remote. If two actions overlap, the player may be busy. Wait for a fresh reading before acting again. Disconnecting one remote leaves others connected. New approvals still require a separate setup window with all active remotes disconnected.

Once phone control is ready, press **Home** or **Back**, or choose **Keep running in background** to close the Companion window. Home keeps an open settings panel or phone request available for your return. The Bluetooth service has its own notification. You can turn the display off. Avoid swiping Companion away in Recents on DX340. Its firmware has stopped the service and removed optional browsing access after a swipe.

| What happened | How to reconnect |
| --- | --- |
| You left Companion with Home, Back or its background button | Open Remote. Leave the player in your bag. |
| You turned off Bluetooth on the player | Turn it back on. Companion becomes available again while its service is running. You can also open Remote first. Leave it open while the player starts. |
| Companion says **Restoring phone control** | Leave Bluetooth on. Companion will try again automatically. You can close its window. |
| Companion says **Bluetooth needs a restart** | Reopen Companion once after a temporary failure. If the message remains, tap **Restart phone control** and then Connect on the phone. |
| Remote shows **Reconnecting** | Give it a moment. Remote retries by itself. If you cancel, tap **Connect** when you want control again. |
| Remote shows **Waiting for DX340** | On Android, returning from Home keeps the first one-minute wait running. If Remote asks you to keep it open for up to three more minutes, stay in the app. Leaving during that extra wait ends it. Open Remote to try again. |
| Remote was in the background when the connection broke | Open Remote first. If its background wait ended, opening it starts a fresh attempt. Leave the player asleep unless Companion actually stopped. |
| The player stopped the app | Reopen Companion once. If it says **Phone control will resume when Bluetooth is on**, you can press Back. Turn Bluetooth on and open Remote on the phone. If you previously chose Disconnect, tap **Connect**. |
| You chose **Disconnect** or **Cancel connection** on the phone | Tap the saved player’s **Connect** button to start again. Your approval is retained. |
| You chose **Stop phone control** in the player notification or **Stop Bluetooth remote** in Advanced | Choose **Enable phone control** on the player. Stopping is remembered across launches. |
| The player rebooted | Open Companion once. For future restarts there is an optional **Resume phone control after restarting the player** checkbox under **Manage permissions and startup**. Its boot behavior depends on firmware and still needs physical testing. |

None of these steps needs a new pairing window for an approved, bonded phone. Recovery discards pending commands. Check the current track before trying an interrupted action again. If another approved phone changed the music app, check **Player → Music app** as well.

## First setup

For an Apple Watch, follow [the Watch steps](apple-watch.md). The Watch needs its own first approval even when the iPhone is already paired.

1. Open Companion and enable Bluetooth. If needed, open **Manage permissions and startup** to grant playback access. Disconnect any current controller before adding a new phone.
2. Choose **Set up first phone**. If a controller is already approved, choose **Enable phone control** if shown, then **Set up a new phone**.
3. On the phone, open Remote and tap **Connect** from Player or Setup. Allow Bluetooth or Nearby Devices access. Choose the intended player if a list appears.
4. If you see **Connecting** but no Bluetooth prompt, swipe down on the player and on any Android phone. Open **Pairing request** in the notifications. On iPhone, check the system prompt. Confirm only matching codes. Contacts and call history are unnecessary.
5. In Companion, find **Phone request**. Check the identity and tap **Approve** for that phone. Remote checks the approval automatically. Player opens the controls directly. If you started on Setup, choose **Open Player**.

If the window expires, reopen phone setup on the player and retry **Connect** if needed. A system bond and Companion approval are separate. For iPhone, see [personal installation without the App Store](iphone-without-app-store.md).

## Browsing and playback

**Music** opens the folders under Internal storage → Music. To reread the folder you’re in, tap the circular arrow **Reload folder** beside its title. This returns to the first row and keeps the Back button. Tap **Music** at the top to start from Internal storage → Music again. Neither action starts a song. **Apple Music** starts with the playlists downloaded on the player. Switch between them at the top of **Library**. The phone waits for the player to confirm the selected source. Companion remembers the music app you last chose from an approved phone. If Companion restarts, it tries that app first if it is still available. Choosing an app or reconnecting does not start a song.

**If Bluetooth drops in a Music folder**, leave Remote on **Library**. During an automatic retry the checked songs stay in place and are temporarily unavailable. The × beside **Reconnecting** cancels the connection. Once the same folder returns, tap a song to play it. Remote clears the search and drops any tap made during the interruption.

**If the phone was asleep**, open Remote first. It can reconnect when it opens even if it stopped trying in the background. If **Connect** stays on screen, tap it once. A manual connection starts fresh.

**If the list starts halfway through a folder**, tap **Show entire folder**. Remote reads the first page of that same folder. Keep scrolling to load more songs. If the list is empty, tap **Open Music folders**. You can also tap **Library** again on an empty or expired Music page to return to the shared Music folder. None of these steps starts playback.

**Go straight to local folders.** Tap **Player → Music folders**. Even from Apple Music, this opens the Music folder you granted to Companion without first waking Apple Music. Browsing keeps the display off. Choosing a file may wake the player to find it in Mango. If the shortcut is missing, check **Choose Music folder** below. On an older phone build, select **Mango Player** in **Music app** first, then open **Library**.

If Mango opens on the album you last used, Companion 127 checks that folder first. Leave the DX340 alone while it finds the file. For a song already in **Queue**, use the search icon there to play it with the display off.

**Find a long title.** Tap the song name on **Player** to see the full title, artist and album. Tap **Done** to return to the controls. Use the refresh icon at the top if you need to check the latest player state.

**Find a folder or song by name.** In **Music**, tap the magnifying glass. Type part of the artist folder, album folder or file name. Remote checks only the folder you have open. Open a matching folder to search inside it. Your query stays on the phone. If the count says more names remain, scroll toward the end to keep checking or tap **Search further in this folder**. A tap on a song starts playback. The keyboard’s Search button only hides the keyboard. Tap **×** to leave search and see the whole folder again.

**Go straight to downloaded playlists.** Tap **Player → Playlists**. Remote waits for Apple Music to be selected. A fresh read can wake the player. When the same downloaded playlist list is still open and valid, Remote 67 returns to it locally. To check for changes, tap **Playlists** inside Library. To return to an open album, song list or playlist detail, tap **Library** instead. Choosing just an app name under **Music app** switches control without opening a library or starting a track.

**For a Mango playlist**, open **Library** and choose **Music**. When both apps are available, tap the three dots next to **Apple Music**. With Mango alone, choose **Mango categories**. If the player offers **Playlists · assisted**, selecting it opens Mango on the player. If Mango has no saved playlists, browse **Music** for your files. **Play from start** and **Shuffle** are currently available only on supported downloaded Apple Music playlists.

### One-time choices on the player

Open **Companion → Manage browsing**. You can leave these options on and close the Companion window.

1. Tap **Choose Music folder** and grant access to **Internal storage → Music**. Companion keeps read access only. Remote can now list these folders with the display off. The menu beside **Music** still opens Mango categories.
2. Enable optional Mango browsing to play a WAV or FLAC through Mango. Enable optional Apple Music browsing for downloaded music. Use **Open Accessibility settings** to grant only the corresponding services. **Version not verified** means the installed version needs separate testing. The current Apple layout was checked on 7.1.0 (1635) in English.
3. To play files or browse Apple Music without reaching for the DX340, choose **Let the phone wake this player for music**. A request may light the screen, dismiss a swipe-only screen and bring the music app forward. A secure lock or a prompt in the music app can still require you. Ordinary reconnection and listing the chosen Music folder do not need this.
4. For images, choose **Show Apple Music cover previews on the phone**. On this DX340, Companion temporarily captures the visible screen, checks the Apple Music layout and sends small cover crops to the approved phone. It does not save a screen image. Leave this option off for text-only library browsing.

### Open downloaded music from the phone

1. Tap **Library → Apple Music**. If Apple Music is already selected, tap **Library** once. Playlists opens first on a new visit. A list you were using may still be open.
2. Wait for **Starting Apple Music…** or **Opening Playlists…** to finish. If Apple Music was closed, **Choose a song** also opens Library. On the tested DX340 a cold start took [about 12 seconds](test-results/2026-12-19-apple-library.md#returning-to-a-list). You can leave it in your bag. There is no need to start playback on the player first.
3. Tap a song once in **Songs**, an album or a playlist. If the display went to sleep, the phone can wake the player and check the row again. Keep Remote open while **Finding your selection…** or **Checking songs…** is visible. The count shows how far the player has checked toward the song you tapped. If **Song unchanged** appears, wait for **Tap a song to continue**, then tap your song once. After a long scroll, checking an earlier song [took about 7–9 seconds on the Pixel](test-results/2026-12-19-apple-library.md#returning-to-a-song-just-beyond-the-first-screen). Other songs can take longer.
4. If you see **List changed**, tap **Reload Albums** or the section shown above the songs. On smaller layouts, use the circular arrow. If the page is empty, tap **Open Albums** or the section shown. You can also tap the selected **Library** tab again. Choose the album and song from the new list. Reloading never repeats an earlier Play command.

**Start a playlist.** In **Playlists**, open a downloaded playlist. Choose **Play from start** for the first song in order or **Shuffle** to let Apple Music mix the playlist. To go back to the original order, choose **Play from start** again. The two buttons appear together when Companion can verify both controls on the player. **Play first song** on another screen selects just that row. Tap any individual song to start there.

If Apple Music briefly shows an empty playlist after a song starts, the phone may keep the rows in view. On your next choice it checks the playlist again before it plays anything. If it cannot confirm the same songs, open the playlist again. You do not need to press Add Music.

**Return to the playlist controls.** After scrolling, tap the up arrow beside the playlist title. This brings the first songs and both buttons back on your phone. Tap a button to start music. After a long scroll, allow a few seconds for the player to check the playlist. If the list has changed, tap **Reload Playlists**, open the playlist again and choose what to play.

**Clear a search on iPhone.** Tap the × in the search field to remove the current query. In Queue and Music folders you can enter another name immediately. Tap **Cancel** to leave search.

**Find a song without scrolling.** Tap **Songs** and type a title or artist. If you’ve scrolled down, tap the magnifying glass at the top to bring back the field and keyboard. Matches from the phone’s loaded rows appear as you type. Tap **Search downloads** or the keyboard’s **Search** key to send the text over Bluetooth to Apple Music’s own Downloaded Songs list. This works offline on the tested English version. Tap a result to play or **All songs** to clear the player’s filter. The phone’s × only clears your typing. Only supported Songs screens offer the player search. Other lists filter the rows already loaded.

**Changing your search.** If the phone is still finding a row, editing the text cancels the pending choice. Tap **Search downloads** to check the new text. For songs far back in a long list, this can be quicker than waiting for the player to scroll. If playback has already started, use **Pause**.

**If Bluetooth drops while Library opens**, stay on Library. When Remote reconnects, tap the large button to open the section again. For example, **Open Songs** starts with all downloaded songs. Enter your search again if you still want it. The phone won’t repeat the previous search or start a song by itself. If the tabs disappear, look under **Other downloads** to switch sections. For example, tap **Songs** to go there directly from an expired Albums screen. At large text sizes, tap the information icon to read the full message. If Apple Music asks for attention on the player, handle that notice before trying again.

If the display went off in the middle of a request, try **Library** again. Unlock the player if it still asks you to. A secure lock or an Apple Music prompt requires attention on the player.

Remote can return to Downloaded from Now Playing, Queue or Lyrics on a recognized screen. On the [tested DX340](test-results/2026-12-24-physical-offline-media.md#return-from-lyrics-to-downloaded-songs) the phone can request Songs even if Apple Music left the Lyrics button selected on a song without words. A return through several screens can take a few seconds.

If you left Apple Music partway down Recently Added, give Remote a few seconds to find Downloaded. The song list can arrive before new artwork. If **Open Playlists** or **Open Songs** appears after a long scroll, tap it once to continue from the current position.

**If the connection drops after you tap a song**, check the title and Pause or Play control at the bottom when the phone reconnects. The song may have started even if the phone missed the reply. If the right song is playing, leave it playing. To choose another, tap **Open Albums** or the section shown and select from the new list. Dimmed rows have expired. Remote never repeats the interrupted song selection.

If you see **The song may already be playing**, check the song and progress on **Player** first. Apple Music received the tap, but Remote could not check the updated list. Tap **Library** to get a fresh list. The earlier tap will not be sent again.

The player still needs your attention for a secure lock, a region or sign-in prompt, or a screen the app cannot verify. A working Play button on the phone only confirms the separate session controls are available.

### Browse once, reuse covers offline

1. **On Bluetooth**, open **Library → Apple Music** on the phone. Browse Playlists, Artists, Albums or Songs. Remote saves the small previews it receives. Both devices can stay offline when Apple Music already has the pictures.
2. **To save more without scrolling**, tap **Save covers** in the top bar of an open Apple Music section. On a small screen, use the download icon. This action appears when previews are enabled and the section has more pages. Remote reads up to four more pages of that section, including a page already loading. Stay in Library. Tap **Stop** to finish after the current read. The app does not open each album, download songs or start playback. Several items can share a picture. The number shown at the end is the total on this phone.
3. **For blank tiles**, tap **Find missing covers → Find covers** when the button appears. In **Playlists**, Remote opens up to four playlists to check their larger covers and returns to the top. In **Songs** or inside a playlist, it checks up to four titles in Downloads. It tries to return to your place if the list still matches. These checks work offline and can wake the player. They leave playback alone.
4. **Check the count** in **Setup → Apple Music covers**. The number counts distinct saved previews on this phone across players. Two sizes of the same cover can count separately. Temporary previews are excluded. If a save failed, free some space and browse that page again. The phone can save a matching preview it still has in memory. **Cover options → Clear saved covers → Clear** removes library previews for all players on this phone. Music stays on the player. To stop receiving new images, turn off previews in Companion.

**Still missing one picture?** Open the album or playlist and return to the list to reuse its larger image. In **Songs**, tap the picture search icon beside the search field to fill in a suggested title, or enter your own. Tap **Search downloads**, then **All songs**. A search can reveal pictures hidden behind the player's controls. Remote can use a verified match to fill the original row, including [two previously blank pictures on the Pixel](test-results/2026-12-25-offline-fix.md). Searching the player works offline and can wake it.

If a title is ambiguous, a picture is hidden or Apple Music has no image offline, you may still see a music note. If the list changed, reopen **Playlists** or **Songs** to refresh it. Remote never downloads artwork from the web.

When you are out, browse the same player over Bluetooth. Remote reuses a saved preview when it can identify the same item. On the first visit after an update, the player may send some pictures again. On later visits the phone tells the player which pictures it already has for that page. The list and playback commands still come from the player. The phone keeps up to 512 distinct previews across players and up to 2,048 places to show them, even after an app restart. New pictures can replace older entries at the limit. Clearing app data or uninstalling removes them. After you select a song in an album, Remote can show its saved cover while it waits for the matching track picture. It keeps up to 100 track pictures separately. **Clear saved covers** clears library previews only.

With previews enabled, a blank row in Songs or a playlist can show the current song’s picture after you tap it. Remote waits for the player to confirm the song. This picture can disappear when you play something else. It does not add a saved library preview.

Scroll to see more. Supported lists load the next rows automatically. After saving covers, tap the item you want once. **Finding your selection…** means the phone is checking the current row on the player. After loading several more pages, finding an earlier song can take 15 seconds or longer. If the library has changed, reopen the section and choose the item again. You can tap another section once while more tracks load. If you see **Opening Albums…**, Remote is finishing the current read before it switches. If you leave Library or lose the connection, the switch is canceled.

When filtering loaded rows, clear the field to continue scrolling. In an album or playlist tap a track. On a playlist with both controls, use **Play from start** or **Shuffle**. **Play first song** selects a single row where available. Keep Apple Music downloads managed by Apple Music on **SD Card**.

**Artwork.** Tap the cover in **Player** to enlarge it. Pinch to zoom. It uses the picture already on your phone, so small previews may look soft. A music note appears when there is no image.

**Long messages.** If the status on Player ends in an ellipsis with an information icon, tap the message to read it in full. You can swipe over the message to scroll to Lyrics or the volume controls, including in landscape with larger text.

### Read lyrics on the phone

From phone build 7, **Setup → Connection help** shows the installed release. A local file can open before the first playback time arrives. Timing starts when the player supplies a usable position. The same file stays open. Sharing a version with the Watch still requires a matching recording clock.

With **Lyrics** open, a song change clears the old lines and checks for the next recording. If a second remote asks for the same local file at the same time, the updated Companion can check Music once for both. From phone build 13 a large file can take up to 45 seconds if it is still arriving. You can leave Lyrics open. A track change discards the previous result. **Lyrics check timed out** means the check did not finish. Tap **Try again** to repeat a Music lookup with the player asleep. If no matching file exists, add your own LRC or TXT below. Only timed lyrics can follow playback.

For Mango, the elapsed time comes from the player when its timer is visible. **Last seen on Mango** marks a frozen reading. A dash means there is no current timer to show. Timed lines can still move using the playback estimate. Pausing can show a reported position while the screen is off.

For an offline example, open [Glass Harbor](../phone/test_support/Glass-Harbor.lrc) and save the raw UTF-8 file on your phone. With a named track on Player, choose **Lyrics → Add lyrics → Open LRC or TXT file**. At 0:30 the example highlights **Paper boats** with **紙船** underneath. Its last cue is a rest at 1:20. The sample contains original test lines and no audio. Close it without saving to keep it separate from that recording.

The [25-second word timing example](../phone/test_support/Glass-Harbor-words.lrc) uses the same bilingual text with faster test cues. At 0:10 it highlights **Paper**, then **boats** at 0:11.5. Use the reader to preview the file without saving it to a real song.

**Away from Wi-Fi and mobile data** you can use **Player → Lyrics** on a playing or paused Mango or Apple Music song. In Library or Queue you can also tap the lyrics icon beside the current song if there is room. It always follows the current song. Opening Lyrics never starts playback.

1. Remote checks for a saved copy on this phone. Tap **Save offline** (or **Save** on a small screen) for each recording you want to keep. The next visit can skip the Bluetooth lyric read.
2. With **Internal storage → Music** already shared, Companion can read a matching UTF-8 `.lrc` over Bluetooth with the player display off. Put it beside the FLAC or WAV with the same name, such as `01. Sample.lrc` and `01. Sample.flac`. Use up to 40 KiB and 600 lines. In Music a lyrics icon means Companion saw a matching filename. The contents are checked when you open Lyrics.
3. A direct Mango selection can identify the file. Both players can also match a unique artist, album and song. For Apple Music you can put a timed file in **Internal storage → Music → Artist → Album → Song title.lrc** without copying any audio. Use the exact title shown on Player, including any version in parentheses. If a matching FLAC or WAV is there, use its filename as in step 2. This leaves Apple Music's SD Card downloads alone.
4. **Different concert or album name?** For Mango, Companion can also check the tags and length when the folder name differs. If it cannot identify a single recording, tap **Find in Music** in the reader or **Lyrics options**. Compare the current album with the album, disc and filename in the list. Choosing lyrics leaves playback unchanged. **Reload list** retries an expired or incomplete search. A large or deeply nested collection can exceed the search limits.
5. **No files listed?** If the search stopped early, some folders are still unchecked. Use **Reload list**, or choose **Add from phone** for a file you already have. On build 8 you can leave **Find in Music** open. At the next song the list closes and Lyrics checks that song’s saved copy and shared Music files automatically. Finish adding or editing a file before changing songs.
6. **Keep a version you chose.** On iPhone, choosing a file in **Find in Music** saves the first offline copy automatically when the recording has a known player, source, title, artist, album and length. Check for **Offline** in the reader. If a copy already exists, another choice is a preview until you choose **Replace offline copy**. On Android, use **Save offline**. The player files are never changed.

**If Bluetooth cuts out while you’re reading**, leave Lyrics open. From phone build 9 the old words disappear and **Reconnecting to player…** can appear. For up to 30 seconds the reader waits for automatic reconnection and a fresh song check from the same saved player. It then checks the phone copy and shared Music folder again. If the song changed, it checks the new recording. The previous choice, screen read and playback commands are never repeated.

If you leave during a file transfer or song change, return to the app. On the same saved connection, Remote checks the current song and opens its saved or matching file. It does not search while hidden. From **build 12**, if a dialog covers Lyrics, dismiss it to resume the check. **Waiting for song details** means the player has yet to confirm the recording. Leave Lyrics open. You do not need to tap again.

If you stopped the connection, changed players, were editing or saw an approval prompt, check the title before reopening Lyrics. **No offline lyrics yet** means the check finished without a matching copy. Look under **Find in Music** or **Add from phone**. Reconnecting cannot supply missing words.

With the updated Remote, opening **Lyrics** checks offline copies and keeps the player asleep even on a miss. To read the Apple Music screen instead, choose **Read Apple Music lyrics** on the empty screen or in **Lyrics options** when available. This separate action can wake the player. For a whole song that scrolls with the music, use a timed LRC or save a synced result on your phone before you go out.

**Visible lines on the player** means you’re seeing what Apple Music exposed on the DX340 at that moment. Some songs highlight whole lines and others highlight individual words. Companion reads either layout and keeps each visible translation directly below its line. The [offline DX340 check](test-results/2026-12-24-physical-offline-media.md#apple-music-vocals-with-the-player-offline) returned five or seven lines on two vocal tracks. It woke the player even from Home. An instrumental can have an empty panel. Near the end of a song you may see only the last line or no words. Tap **Refresh** for a fresh view. This does not seek, scroll the player or start playback.

Reading the panel offline [worked on three songs on the Pixel](test-results/2026-12-25-pixel-offline-apple.md#visible-lyrics) and woke the DX340 each time. Apple Music panel text stays in the open view. Remote discards it on close, background, disconnect or song change. After returning to the app, check the title and tap **Open lyrics again** or **Open current lyrics** if prompted. Returning alone does not read the panel again.

**Mango time on Android, iPhone and Watch.** While Mango’s full player is visible on the unlocked DX340, its existing Companion accessibility option can send the displayed second to Remote. **Last** or **last seen on Mango** means that reading is at least three seconds old. A dash means no matching reading is available. When paused, Remote shows the stationary position. Bring Mango back into view to resume live readings. This check never wakes the DX340. Timed lyrics can keep moving while the screen is off, using the playback clock. Adjusting the lyrics leaves the displayed time unchanged.

**Following another song on Android and iPhone.** Leave **Player → Lyrics** open. When the song changes, Remote clears the previous lines, waits for the new track details, then checks the saved recording and shared Music automatically. If a file or the song details are missing, leave the reader open for the next song. A search, version picker or edit in progress never carries over. You still choose whether to read Apple Music’s screen or search online. After a disconnect or leaving the app, check the title and reopen the reader if prompted. See [what was tested on the Pixel and what remains on iPhone and Watch](test-results/2026-12-26-windows-mango.md).

**When the DX340 has words but Remote does not**, check the source. For Mango, Companion looks for a matching LRC beside the recording in the shared folder. If a concert folder name differs from the album tag, Companion checks the recording tags and duration. Another version with the same title and a different length can be ruled out, even if that version is an M4A. An unknown duration, a second possible match or a conflicting lyric header can prevent automatic display. Use **Find in Music** to choose the right version. For Apple Music, a visible excerpt on the player does not mean a complete file exists in Music.

* **Have the words already?** Choose **Add lyrics**. Paste text or open a UTF-8 `.lrc` or `.txt` file up to 64 KB and 600 lines. Plain text scrolls by hand. LRC timestamps follow the player position. Give two lines the same timestamp to show them together, for example `[00:12.50]Morning` and `[00:12.50]早晨` on separate lines.
* **If Files rejects a selection**, choose another file from the same screen or paste the words. A different set of lyrics opens as a preview. Use **Review → Replace offline copy** only to change a saved version. If you leave Remote again while a file is loading, tap **Open lyrics again** if prompted and check that the right recording is showing. If the reader shows **Waiting for timing**, give the player time to report its position after returning from Files.
* **Need a recording?** Choose **Find online**. Check or edit the title and artist before pressing **Search LRCLIB**. Only this search needs internet on the phone. The request sends those fields to [LRCLIB](https://lrclib.net/docs), an independent service. It receives the usual network information such as your IP address. Choose the version with the right artist, album and length. Catalog coverage, timings and translations vary. You can leave the artist blank or shorten a title. Playback still uses Bluetooth.
* **Wrong version?** Tap **Versions** at the bottom of the reader or **Lyrics options → Other versions** to try another result without repeating the search. Choose **Edit search** to return to the title and artist. Editing alone sends nothing. Tap **Search LRCLIB** when you are ready. The list clears when you edit the fields, leave the reader, put Remote in the background, disconnect or change songs. Selecting a version leaves any saved copy in place until you replace it.
* **Read along.** With timed lyrics open, **Synced** means the reader is following playback. For Mango, this also requires a recent reading from its screen. **Timed** means the words have timestamps. When Mango sleeps, the last observed time stays labelled **Last** and the words can still advance using the playback estimate. When paused, the reader stays at the reported position. **Waiting for timing** means Remote needs a fresh position. Enhanced LRC with word timestamps such as `[00:12.00]Good <00:12.75>morning` also highlights the current word. Plain text and Apple Music’s visible excerpt scroll by hand.
* **Move through the song.** Scroll to read ahead. Tap **Follow** to return immediately, or leave the screen alone for six seconds during playback. If the source supports seeking, tap a timed line and confirm the time to jump there. The highlight updates from the player’s reported position. A paused song stays paused.
* **Adjust the display.** Open **Lyrics options** to adjust text size, show or hide the second line or shift the timing by 0.25 seconds per tap. On iOS 26 or later, supported language pairs installed in Apple Translate can translate phone lyrics into English or Traditional Chinese. Generated translations stay in this view.
* **For later.** Tap **Save** (the **Save offline** action) after adding your own text or choosing a result. This saves your chosen lyrics and timing preference privately on the phone. Matching requires a known player, source, title, artist, album field and duration. An incomplete or changed recording identity can make a saved copy unavailable. Remove a song with **Lyrics options → Remove offline copy**. **Setup → Manage saved lyrics** shows the count and can clear all copies. The limit is 200 songs. Music files and Apple Music downloads stay on the player.
* **On iPhone.** With timed phone lyrics open, tap **Live Lyrics → Show on Lock Screen**. The same action is called **Lock Screen & Dynamic Island** in Lyrics options. Anyone who can see that display may see the words. Allow Live Activities on the phone. The player sends timing only while playing. iOS may delay updates when the phone sleeps. If the activity goes stale, reopen Remote. To end it, use **Stop Live Lyrics** or dismiss the activity. It applies to this song only, for up to one hour. Dynamic Island requires a compatible iPhone. See [personal installation](iphone-without-app-store.md).

* **Apple Watch build 5 or later.** Open **Lyrics** on the Watch for a matching file in shared Music. To use your own iPhone copy, leave that reader open and tap **Lyrics options → Send to Apple Watch** on the phone for the same track. The updated phone shows the reply under Send. On build 6 the Watch also offers a timer button to bring late lyrics forward. See [requirements and test status](apple-watch.md#read-lyrics-on-watch-build-5-and-later).

### When playback changes

Tap the song once. A progress indicator marks your choice while the player responds. During that time, tapping another row does nothing. To change songs, wait for the indicator to clear and tap the song you want. If Library reports that a source is unavailable, tap **Back to Player** to use its available controls.

**When changing folders in Music**, allow Mango time to reach the file. On the [tested DX340](test-results/2026-12-19-apple-library.md#twenty-local-music-files-on-118-and-65), the first song after changing artists took about 11 seconds to appear as playing. You can leave the player in your bag with phone wake enabled. Wait for the title and Pause button before making another choice.

**After changing headphones**, allow a moment for the output to settle. Check the volume number for the new output. The DX340 can remember a different number for each route. Open **Player** on your phone. If playback has continued, leave it playing. If paused, tap **Play** once. When Mango stops and resets the position, tap **Restart** once to start that track from the beginning. It can take about three seconds to confirm. In [the DX340 tests](test-results/2026-12-17-bluetooth-output.md), this worked with the screen off and without Refresh.

**To open Apple Music after changing headphones**, check the output level, then tap **Playlists** from Player. Choose a playlist or switch to **Albums** or **Songs**. You can start there even if the previous song is paused. [On the tested DX340](test-results/2026-12-21-output-recovery.md#127--78), Remote returned from Home with the right track and opened Albums without Refresh. The library may light the player's screen.

**To hear a different song in Mango**, tap **Play previous** or **Play next** beside the center button. These start the neighboring track even if the current one is paused or stopped. You can leave the player in your bag. An unavailable direction is dimmed, for example at the beginning or end of the queue. If the queue changed, check the title before choosing again. While music is playing, the usual skip controls follow Mango’s own behavior. The checked choices require a supported Mango version and an identifiable queue. Use **Music folders** to pick a file directly.

If the output changes mid-tap, Remote can cancel the selection. A source may already have received it. Check the current song, playback state and volume before tapping again. Pause stays available when the player supports it. Reconnecting never repeats a play command.

### Control the player volume

Open **Player** in DX340 Remote. The number beside **Volume** is the level reported by your player. The scale depends on the player and its current output. The number alone cannot tell you how loud the headphones will sound. With both apps updated, no setup is needed.

* **Drag the slider thumb** to preview a level. Release to change the player once. Tapping elsewhere on the track leaves it alone.
* **Tap − or +** for one step. Wait for the player to return the new level. For an increase of more than five steps, check the output, current level and number of steps before confirming. Tap **Cancel** to leave the level alone.
* **Use the wheel** whenever you prefer. Connecting or reconnecting does not set a level.
* **Stay in Library or Queue.** Tap the speaker beside Play to see the output and adjust the player. Tap **Close volume** to return to your songs. If the connection or output changes, check the new level before adjusting again. On a very small screen or with optional limits, use **Player** if you don’t see the speaker.
* **Use the controls in Remote.** The phone’s physical volume buttons still control the phone.
* **Keep reading lyrics** by tapping the speaker at the top of the reader. It shows the same slider when the current player supports it and there is room. Tap **Hide volume** to return to the lyrics controls.
* **Checking volume…** keeps the controls unavailable while Remote waits for a fresh reading. If you see **Last volume**, tap the refresh icon beside the number. This requests the current level without changing it.

The slider works with a local playing or paused session. If you see **Read only**, open the selected music app on the DX340, pause other music apps, and check that the output is adjustable. If the wheel, connection or output changes during a drag or confirmation, Remote drops the pending change. If the player already received it, check the returned level before trying again. Check the level again after changing headphones, amplifier or gain.

**Optional limits** are available in **Companion → Phone volume → Optional volume limits and sources**. With one song playing, choose the maximum with the wheel and tap **Use … as maximum**. Turn down to the minimum, listen to both levels and tap **Enable phone control**. This changes the phone to step buttons inside that range. To return to the slider, choose **Use normal volume · clear all limits**. These temporary limits clear if Android detects an output change or Companion restarts. Older versions may require a local range before showing volume controls.

### If playback or browsing stops

If a song request was interrupted, check Player before trying again. Remote can refresh the state or reconnect to a saved player. It leaves any retry of a song or volume change to you. You can save a report under **Setup → Connection help** without reconnecting or starting a song.

**Player connected** with no music controls means the selected music app is unavailable. Choose an available app below the message. If the list is empty, enable Mango Player or Apple Music on the player and tap **Refresh player**. Bluetooth pairing can stay in place.

If Mango shows a title but stops, its music index may point to an old file. When offered, use **Open local folders** and select the actual file once. If a page expires, browse again. A second track with the same title can be a different queue entry. Check Player first if you see a selection warning.

If Mango folders say **browsing isn’t running**, open **Companion → Manage browsing → Open Accessibility settings** on the player. If **DX340 Mango browsing** is already on but stays inactive, turn just that service off and on again. Tap **Browse source library** once on the phone. You can keep using the supported playback controls and native albums without this step.

**Find a song without waking the player.** On Remote 78, open **Queue** and tap the magnifying glass. Search by title. A result keeps its original number, which helps if two recordings have the same name. Your search text stays on the phone. If there are more titles to check, scroll toward the end or tap **Search further in queue**. Tap the song once to play it. To leave search, tap **Cancel** on iPhone or the top-right × on Android.

Search covers the current queue. For a song outside it, open **Music folders** or the Apple Music library. If Apple Music updates the order, Remote closes the old search so you can see the new list. The circular arrow beside Search refreshes a loaded queue.

**Pick another song in the current Mango queue.** On supported builds, open **Queue** and tap a numbered song. The number distinguishes recordings with the same title. A play or pause marker shows the current song when Mango confirms the exact row. You can leave the DX340 display off. To change albums or select a file by name, use **Player → Music folders**.

**Choose another Apple Music song without waking the player.** Open **Queue** to see the current song and upcoming tracks. On supported versions, tap a numbered song. Apple Music may remove earlier tracks, so the numbers can change. Leave Queue open to see the new order. The marker beside the current song shows whether it is playing or paused.

If the list still says **Queue changed**, tap **Refresh queue**, then select the song again. Remote never repeats the old selection. If Queue says **Read-only queue**, choose tracks from **Library**. Rows without enough information to identify the song stay disabled.

If Remote reports an Apple Music region notice, check the notice on the player and handle it there. Then use the reload icon in Library. The app never accepts a music-service prompt on your behalf.

Mango can keep an old SD-folder listing. A fresh SD-root browse may briefly switch the player through Internal Storage and back to reload it. If an old folder was removed, browse again after the error. Remote leaves that choice to you.

If **SD Card** is unavailable, check the card on your player and browse again after it is mounted. Internal Storage stays separate. You may need to clear a stale SD screen on the player.

## If connection needs attention

| What Remote shows | What to do |
| --- | --- |
| Bluetooth is off | On Android, tap **Turn on Bluetooth** and allow the system prompt. On iPhone, turn on Bluetooth in Settings and return. If you disconnected intentionally, tap Connect. |
| Allow Bluetooth access | Allow Nearby Devices/Bluetooth access. If Android no longer asks, use Open app settings → Permissions → Nearby devices → Allow, then return and Connect. |
| Approve this phone on your player | Open Companion's new-phone setup and approve the identified requesting phone while the attempt is live. |
| Another controller is connected | Older Companion builds require a handoff. Choose **Take control on this phone** on the current tab to switch. Your music stays on the player. Cancel leaves the other controller in charge. |
| Switching control | Wait for the player to confirm. If control changed in the meantime, tap **Connect** to check again. Remote never repeats the switch automatically. |
| The offer to switch ended | Tap **Connect** on the phone to check who has control. If needed, choose **Take control on this phone** again. |
| Control moved to another device | Tap **Connect** when you want to control the player again. Confirm a switch only if needed. |
| Connection needs another try / timed out | Make sure Companion has phone control enabled and the player is nearby, then Connect again. For an already approved phone, another pairing window is normally unnecessary. |
| Your saved player is unavailable | Use Setup → Choose another player only when you intend to change players. Remote does not silently substitute another player. |
| A library page is stale | Browse again or refresh Queue before selecting. Repeatedly tapping an old song does not recover a stale page. |

The [December tests](test-results/2026-12-16-connection-recovery.md) cover both startup orders, the player window closing, returning after more than 30 minutes with Remote stopped, a short interruption during playback, a late return after about two minutes without Bluetooth and Android restarting the service after ordinary process loss. Recents removal, a force-stop, reboot and device power-off are different cases. Remote cannot turn on a powered-off player.

This guide describes the shared interface. See [status](status.md) for the DX340, Pixel 9a and personally signed iPhone builds tested so far. The [Pixel offline checks](test-results/2026-12-25-pixel-offline-apple.md) cover temporary Apple Music excerpts and saved library previews. See the [follow-up tests](test-results/2026-12-25-offline-fix.md) for missing pictures, timed files and display sleep. Other players need separate verification. Native reference apps and older APKs may have different labels. Keep existing approvals and system bonds when reconnecting.
