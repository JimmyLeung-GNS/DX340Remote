# 23 December 2026 · Return to Apple Music downloads

Windows, Hong Kong time. [Connection guide](../connection-guide.md) · [Music folder checks](2026-12-23-music-return.md) · [GitHub run history](../continuous-verification.md)

**Verified in Flutter on Windows.** If an Apple Music read expires and reconnecting leaves no usable list, the first action reopens the last recognized section. In a routine interruption, the three other downloaded sections are directly available without loading a list the listener does not want. No song, search text, old item ID or parent goes into the request. An open list that remains on screen keeps its original position and existing retry behavior. A player notice, missing permission or unsupported source does not offer the alternate destinations.

## What changed during testing

* The large button appeared below two paragraphs and, on small phones, an empty row reserved for the tabs. A compact status could split a word in half. The first fix moved the action up. The second made long instructions readable through the information button and kept clear player notices ahead of the alternatives.
* **Failed in an intermediate build.** Pressing and holding the action or Reload, receiving a prompt and releasing before Flutter painted the notice could still issue a browse. A held alternative could also survive leaving Library and returning. The recovered empty page now gets a new identity when the relevant state changes. Routine player updates keep the tap valid.
* **Verified after the fix.** Both phone styles passed 28 tests in [apple_return_test.dart](../../phone/test/apple_return_test.dart). Each of three controls on each style rejected held taps through 12 types of interruption, including a prompt, lost wake permission and a busy state that cleared before repaint. A status-only refresh still allowed one request. The tests also covered a second tap during an outstanding request, all four destinations and a deliberate scroll to Songs at 3.2× text. The existing in-place retry and paging tests stayed green.

## Local measurements

The same synthetic album detail was interrupted in eight phone layouts per platform. These are Flutter renderings on Windows, using both platform styles, light and dark, portrait and landscape and text up to 3.2×. Each case checked the **Open Albums** target before scrolling and counted any bridge requests.

| State | Before | After | Automatic requests after |
| --- | --- | --- | --- |
| Lost list after reconnect | 10/16 | 16/16 | 0 |
| List changed | 10/16 | 16/16 | 0 |
| Apple Music notice | 10/16 | 16/16 | 0 |
| Empty and connected, normal tabs available | 10/16 | 16/16 | 0 |

Other destinations can require scrolling on short displays and at large type. On the lost list, **Songs** was in the initial viewport in 9/16 layouts. The primary button is the one guaranteed by these measurements. Notice screens kept the alternate panel hidden. No region prompt was dismissed.

In `phone/`, Flutter 3.41.4 analysis was clean and all 1,451 tests belonging to the Apple recovery revision passed. The separate volume shortcut work was excluded from that count. The new debug simulator presentation checks the empty Apple screen, four fresh destinations and absence of old rows. Its bridge rejects all real control and browse requests.

## Physical scope

**Not tested on a physical phone.** Only the Android 13 DX340 was available to ADB. No personal app, player settings, controller, audio level or Apple Music storage destination changed. These local renders do not demonstrate Bluetooth or playback. Use the [phone runbook](../phone-reliability-runbook.md) for the next physical test, including the original street accessory. Keep the earlier offline selection and user listening records on their original builds.
