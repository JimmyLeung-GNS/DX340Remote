<#
.SYNOPSIS
    Check whether this Windows PC can receive Bluetooth audio from a paired player.
.DESCRIPTION
    Run with Windows PowerShell 5.1 on Windows 10 2004 or later. Discovery
    alone never opens a receiver. With -Open, playback may be heard on this PC.
    This script does not pair, start music, change levels, or send BLE commands.
    Test with Remote separately. Leave both devices' volume settings alone.
.EXAMPLE
    powershell.exe -NoProfile -File scripts/test-windows-audio-route.ps1
.EXAMPLE
    powershell.exe -NoProfile -File scripts/test-windows-audio-route.ps1 -Open -Seconds 45
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string] $PlayerName = 'DX340',
    [switch] $Open,
    [ValidateRange(10, 240)][int] $Seconds = 60,
    [string] $StopFile
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Run with powershell.exe (Windows PowerShell 5.1).'
}
if ($StopFile -and (Test-Path -LiteralPath $StopFile)) {
    throw 'Choose an unused stop-file path before starting the test.'
}
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$receiverType = [Windows.Media.Audio.AudioPlaybackConnection, Windows.Media.Audio, ContentType=WindowsRuntime]
$infoType = [Windows.Devices.Enumeration.DeviceInformation, Windows.Devices.Enumeration, ContentType=WindowsRuntime]
$listType = [Windows.Devices.Enumeration.DeviceInformationCollection, Windows.Devices.Enumeration, ContentType=WindowsRuntime]
$deviceType = [Windows.Devices.Bluetooth.BluetoothDevice, Windows.Devices.Bluetooth, ContentType=WindowsRuntime]
$taskMethod = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetGenericArguments().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1

function Wait-BluetoothOperation($Operation, [type] $ResultType) {
    $task = $taskMethod.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    if (!$task.Wait(20000)) { throw 'Bluetooth operation timed out.' }
    return ,$task.GetAwaiter().GetResult()
}

function Write-AudioRouteEvent([string] $Event) {
    Write-Output ('{0:o} {1}' -f [datetimeoffset]::UtcNow, $Event)
}

# The audio interface's Pairing flag can be false even on a bonded device.
# Require one unambiguous name on each side and the actual paired device's
# address in the interface ID. Unsupported formats fail closed.
$interfaces = Wait-BluetoothOperation ($infoType::FindAllAsync($receiverType::GetDeviceSelector())) $listType
$sources = @($interfaces | Where-Object { $_.Name -eq $PlayerName })
if ($sources.Count -ne 1) { throw 'Expected exactly one matching Bluetooth audio source.' }
$classic = Wait-BluetoothOperation ($infoType::FindAllAsync($deviceType::GetDeviceSelector())) $listType
$matchesByName = @($classic | Where-Object { $_.Name -eq $PlayerName })
if ($matchesByName.Count -ne 1) { throw 'Expected exactly one matching Bluetooth device.' }
$device = Wait-BluetoothOperation ($deviceType::FromIdAsync($matchesByName[0].Id)) $deviceType
if (!$device) { throw 'Bluetooth device unavailable.' }
try {
    $address = $device.BluetoothAddress.ToString('X12')
    if (!$device.DeviceInformation.Pairing.IsPaired -or $device.BluetoothAddress -eq 0 -or
        ($sources[0].Id -replace '[^a-f0-9]', '') -notmatch $address) {
        throw 'The audio source could not be matched to an existing Bluetooth pairing.'
    }
} finally {
    $device.Dispose()
}
Write-AudioRouteEvent 'Verified paired audio source'
if (!$Open) { return }

$receiver = $receiverType::TryCreateFromId($sources[0].Id)
if (!$receiver) { throw 'Windows cannot create a Bluetooth receiver for this player.' }
try {
    $receiver.Start()
    $resultType = [Windows.Media.Audio.AudioPlaybackConnectionOpenResult, Windows.Media.Audio, ContentType=WindowsRuntime]
    $result = Wait-BluetoothOperation ($receiver.OpenAsync()) $resultType
    Write-AudioRouteEvent ('Open ' + $result.Status)
    if ($result.Status.ToString() -ne 'Success') { throw 'Audio connection failed.' }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $previous = ''
    $opened = $false
    while ($watch.Elapsed.TotalSeconds -lt $Seconds) {
        $state = $receiver.State.ToString()
        if ($state -ne $previous) {
            Write-AudioRouteEvent ('State ' + $state)
            $previous = $state
        }
        if ($state -eq 'Opened') { $opened = $true }
        if ($opened -and $state -eq 'Closed') { break }
        if ($StopFile -and (Test-Path -LiteralPath $StopFile -PathType Leaf)) { break }
        Start-Sleep -Milliseconds 250
    }
    if (!$opened) { throw 'Windows never reported an opened audio route.' }
} finally {
    $receiver.Dispose()
    Write-AudioRouteEvent 'Disposed'
}
