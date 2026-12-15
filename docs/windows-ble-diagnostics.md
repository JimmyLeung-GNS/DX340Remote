# Windows PC diagnostic central

## Saved controllers and handoff, 16 December 2026

Keep the existing Windows, Pixel and other saved approvals. The owner subsequently chose to retain PC control. Older revoke and pairing notes below describe past runs. Check the current PC’s protection, identity and local approval independently before testing. The [December report](test-results/2026-12-16-connection-recovery.md) separates the PC and Android results from two-phone and iPhone acceptance.

Pause both sources. Use a unique label for each run. Each command below is a separate test in the existing diagnostic environment. The PC never asks to take control or sends a playback command.

```powershell
$python = './work/ble-diagnostic/Scripts/python.exe'
& $python scripts/verify-windows-pairing-state.py --serial d --label bond-check-1
& $python scripts/verify-windows-protocol.py busy-boundary --label busy-1
& $python scripts/verify-windows-protocol.py await-handoff --controller-wait 65 --label switch-1
& $python scripts/verify-windows-protocol.py hold-controller --controller-wait 80 --label held-1
```

* For `busy-boundary`, leave the phone connected. Expect only a busy code and opaque revision, followed by a denied state read. Check that the phone stays connected.
* For `await-handoff`, disconnect the phone first. Wait for “PC controller ready.” Then connect the phone and tap **Take control on this phone** once. The PC checks the current host’s control-moved notice. Check the phone separately for refreshed state and the host for one transfer. The measured wait includes operator time.
* For `hold-controller`, start with the phone disconnected. Once the PC is ready, connect the phone and leave the offer alone to test expiry, or explicitly cancel. Inspect the host and phone separately. In a separate stale-offer test use a shorter 17-second hold, wait for the host to record the PC link closing, then tap the offer. Check that control requires a new connection. Both wait modes accept 10–180 seconds and default to 45.
* Inspect the redacted JSON, cleanup status and phone service state after each run. Keep the original grant and system bond. The PC can stay approved without holding a live session.

## Earlier diagnostics

Current additional mode: `authorized-framing --seconds 5 --label UNIQUE-LABEL` uses saved approval and a paused source, then sends nine fixed invalid/incomplete9-byte frames (payload pieces only `x`, never valid JSON). It requires ATT0x0D for invalid magic/out-of-order/duplicate/fifth-partial rejection and four unchanged same-session state reads, including after11s idle expiry. Normal requests remain HELLO/AUTHORIZE/GET_STATE; no playback/volume/source-selection/pairing/revocation. Raw writes are separately counted,5s bounded; whole mode180s. Windows45 software tests and the physical6c... subset pass. Do not treat this as actual oversized/60s slow-drip/phone/full T16 acceptance. [Current evidence](test-results/2026-10-30-pc-framing-faults.md). JIMMYAH stays approved/disconnected; keep its bond.

Latest30 October: keep JIMMYAH approved and preserve its authenticated bond. Sourcead44610 adds explicit `authorized-artwork` for the selected paused source, strict public JPEG/base64/SHA256 bounds, identical duplicate, expired-key rejection and fresh recovery; no image is saved. Run `work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-protocol.py authorized-artwork --seconds 5 --label UNIQUE-LABEL`. The41-test software suite and two separate physical artwork checks pass after two retained failures. Artwork-phase diagnostic budgets45s/exchange and180s/run do not pass phone/control latency. Per-message framing now expires at10s without valid progress or60s total. Read [current scopes/failures](test-results/2026-10-30-artwork-progress.md); old revoked/unpaired notes below are historical and do not authorize new revocation tests.

Historical30 October, before owner restoration: the owner intentionally revoked this PC's companion access after a temporary AUTHORIZE success. Fresh revoked HELLO/local-approval/state denial passes with the authenticated OS bond retained. Do not run another approval hold or ask to restore this PC unless the user explicitly changes that choice. A full authorized GET_STATE/duplicate-read session and immediate live-disconnect timing were not completed. Final results/failures: test-results/2026-10-30-paired-ble-boundary.md. The longer-wait preparation below records the preceding experiment, not a current instruction to reapprove this PC.

30 October update: the current PC now passes the two-sided native bond check and a protected BLE unapproved-boundary session. Local app approval remains separate; the first45second hold expired without observed approval. `verify-windows-protocol.py await-approval --seconds 5 --approval-wait 180 --label <unique-label>` permits a longer bounded operator wait (default45, allowed30..180). This does not change the host's security/connection deadlines. Verify the identified live row and yield promptly; inspect the same process/report after the operator acts. See test-results/2026-10-30-paired-ble-boundary.md; older unpaired/preparation passages keep their dated scope.

This development tool exercises the DX340 host over a real PC Bluetooth radio. It is not a product remote or a substitute for Android/iPhone acceptance. Tested PC/driver and precise verification scope: test-results/2026-10-29-windows-ble.md. The everyday control path remains native phone Bluetooth, with existing DX340 apps playing the audio.

Resumed discovery update: the host now includes the existing Android Bluetooth name in a separate scan response when it fits. This DX340 is observed as **DX340**, not DX340 Remote. Name is for finding the device only; authenticated bond and identified local approval still decide access. The initial programmatic native request failed without a bond; a present operator is using normal Windows Bluetooth Settings. See test-results/2026-10-29-named-advertising.md for build/over-air/update evidence and remaining limits.

## Bootstrap and unpaired checks

From the repository root, use Python3.11 on this Windows11 PC. If the ignored environment already exists, use it rather than overwriting a global installation:

```powershell
python -m venv work/ble-diagnostic
./work/ble-diagnostic/Scripts/python.exe -m pip install -r scripts/windows-ble-requirements.txt
./work/ble-diagnostic/Scripts/python.exe -m pip check
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-ble.py scan --rounds 5 --seconds 3 --label awake-discovery
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-ble.py unpaired-probe --seconds 3 --label unpaired-attributes
```

The scanner filters the custom service UUID and records fresh watcher events, first-seen times and RSSI without logging addresses. The unpaired probe refuses an already paired target and never removes a bond. It checks uncached service layout and the expected0x05 denials for INFO/CCC/RX/subscription, then disconnects. Reports stay under artifacts/windows-ble/. An unexpected success/error is retained as failure, not counted as authentication proof.

For a screen-off sample, put DX340's screen off normally, record dumpsys power before/after, run a separately labelled scan and restore wake state. Keep USB-powered Dozing, actual asleep/deep idle, connected-state survival and physical phone results separate. Short discovery scans do not prove background command delivery.

## Native authenticated pairing, operator required

Check both native inventories directly rather than asking the operator to infer success from a device row:

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-pairing-state.py --serial d --label current-pairing-state
```

This reads the USB-confirmed DX340 identity and compares the real current PC radio address with Android bonds, then reads Windows pairing/protection. It performs no pairing, scan, GATT, approval or playback operation. Exit0 requires a mutual classic bond and Windows-reported authenticated protection; it still does not establish protected BLE/application access. Its current negative case is verified, positive case remains open. See test-results/2026-10-30-pairing-state-check.md: a stale Windows-only bond was removed and the pre-existing desktop DevicePairingWizard.exe successfully exposed matching native dialogs when the modern Shell picker could not be targeted. The final security buttons remain manual; the agent checks the result afterward. If one dialog closes, discard the old comparison screen and prepare a fresh attempt when the operator is ready.

The operator must be present for Windows and DX340 system consent. Open the companion on DX340 and press Open pairing for60 seconds. Then run:

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/request-windows-pairing.py
```

The script selects exactly one matching service advertisement, requests native encryption with authentication and leaves all native dialogs to the operator. Compare the actual pairing codes on both devices when offered and reject a mismatch or unrelated target. It reports Windows' resulting bond/protection properties under artifacts/windows-ble/native-pairing-result.json. This script is prepared/syntax checked; its successful pairing has not been verified here. The preceding custom request failed without a code callback. No Just Works/encryption-only fallback is implemented.

If a bond already exists, it is retained and inspected. If the result is unknown or times out, inspect both OS bond states before another request. Do not uninstall/reset apps, delete other bonds, edit permissions or weaken host protection to obtain a passing test.

## Read-only protocol checks after pairing

Current30 October: JIMMYAH has owner-restored approval and a fresh saved-grant state/duplicate-read pass; keep that approval and OS bond. Older unpaired/unverified statements below describe earlier preparation. Do not run approval-boundary against this approved identity or run await-disconnect/revocation unless explicitly requested. Current Windows diagnostic suite has30 software tests, including7 queue-mode tests; synthetic peers are not radio evidence.

The explicit `authorized-queue` mode additionally reads the **currently selected, paused** source's queue. It sends only HELLO, AUTHORIZE, GET_STATE and GET_QUEUE. Other modes still reject GET_QUEUE; queue reads require saved authorization and validated source/epoch/offset/revision fields. It never sends SELECT_SOURCE, playback, volume, pairing or approval/revocation commands. Select the intended paused source locally before running it, and restore any temporary control-target change afterward.

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-protocol.py authorized-queue --label selected-source-queue
```

The mode walks returned nextOffset windows, requires a stable revision/total and unique IDs, checks the identical first-page duplicate, deliberate stale revision/missing-required-revision denial and fresh first-page recovery. It requires selected source/epoch/title/artist/paused state to remain unchanged. A200-page/10000-entry diagnostic limit and180-second whole-run deadline refuse incomplete coverage; they do not truncate a queue or change product limits. An empty/single-window queue can pass its available cases but does not establish positive continuation. Reports contain source package/counts/window sizes/bytes/timings, with music titles/IDs/revisions kept in memory. Conservative20-byte diagnostic writes and PC page timings do not establish phone/control latency.

Software checks for both the original session and queue mode:

```powershell
./work/ble-diagnostic/Scripts/python.exe -m unittest discover -s scripts -p 'test_windows*.py' -v
```

The prepared scripts/verify-windows-protocol.py refuses an unpaired/unknown/weaker Windows bond before any explicit GATT connect/characteristic operation. It never requests pairing, approves/revokes a controller, changes source or sends playback/volume commands. Nineteen software conformance/failure checks pass; the actual authenticated exchange is NOT TESTED. A live preflight on29 October stopped with AUTHENTICATED_OS_BOND_REQUIRED, paired=false/protection=NONE, zero protocol frames.

After native pairing is verified, reopen the companion's60second pairing window while this PC has no companion approval. Run:

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-protocol.py approval-boundary --label before-local-approval
```

Expect protected INFO/indication access and HELLO, followed by LOCAL_APPROVAL_REQUIRED for AUTHORIZE and AUTHORIZATION_DENIED for GET_STATE, without metadata. Do not approve during this denial run. Existing approved PCs must not be counted as unapproved; the script will fail rather than remove their approval. Disconnect cleanup runs when the command exits. A successful attribute operation alone is not a passing protocol check.

Disconnect clears the host's pending request. To approve this PC, reopen the60second pairing window and use a fresh held connection:

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-protocol.py await-approval --label local-approval-and-state
```

Review the identified pending request under Controller access on DX340 and tap Approve there. This mode polls AUTHORIZE every two seconds for up to45seconds; it performs no approval itself. After success it reads state and repeats the identical GET_STATE request ID to check the cached read result. It never repeats a playback action. The whole run is bounded and disconnects before another test. If no approval is observed, it fails; do not infer acceptance from a timeout. Then a fresh connection can check the saved approval:

```powershell
./work/ble-diagnostic/Scripts/python.exe scripts/verify-windows-protocol.py authorized-state --label saved-approval-state
```

Reports exclude Bluetooth addresses and music labels; fixed check results/error codes remain under artifacts/windows-ble/. They include explicit failure/cleanup status. OS bond/protection reporting, companion approval and live authorization are distinct; the tool checks all three but has not completed these physical steps here. Native authenticated pairing, revocation during a pending request, same-peer callback ordering, another real controller's retention and the complete phone/security/reliability matrix remain open. Physical phones must complete their own runbook.

Software-only checks can be repeated without a radio or Windows dependencies using Python3.11+:

```powershell
./work/ble-diagnostic/Scripts/python.exe -m unittest discover -s scripts -p test_windows_ble_protocol.py -v
```

See test-results/2026-10-29-windows-protocol-preparation.md for scope and evidence. Bonding/consent must be completed by the present operator; neither tool accepts native dialogs.

Primary references: [Bleak scanner](https://bleak.readthedocs.io/en/stable/api/scanner.html), [Bleak Windows backend](https://bleak.readthedocs.io/en/latest/backends/windows.html), [Windows BLE device/uncached discovery](https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.bluetoothledevice.frombluetoothaddressasync), [Windows pairing/protection levels](https://learn.microsoft.com/en-us/uwp/api/windows.devices.enumeration.deviceinformationpairing.pairasync). Windows objects/service enumeration and a requested protection level are not by themselves proof of authenticated application traffic.
