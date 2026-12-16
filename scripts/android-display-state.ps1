function Get-InternalDefaultDisplayState([string]$Snapshot) {
    # Inspect actual device records, not a requested/logical display or an external panel.
    $devices = @($Snapshot -split "`n" | Where-Object {
        $_ -match 'DisplayDeviceInfo\{' -and $_ -match '\btype INTERNAL\b' -and
        $_ -match '\bFLAG_(?:ALLOWED_TO_BE_)?DEFAULT_DISPLAY\b'
    })
    if ($devices.Count -ne 1) { return 'Unknown' }
    $state = [regex]::Match($devices[0], ', state (\w+),')
    if (!$state.Success) { return 'Unknown' }
    return $state.Groups[1].Value
}

function Get-AndroidSleepMarker([string]$Power) {
    # A resume followed by another sleep can fall between panel samples.
    # Ignore names repeated in vendor diagnostics outside the main section.
    $sections = [regex]::Matches($Power, '(?m)^Power Manager State:\r?$')
    if ($sections.Count -ne 1) { return $null }
    $main = ($Power.Substring($sections[0].Index + $sections[0].Length) -split '(?m)^\S', 2)[0]
    $wake = [regex]::Matches($main, '(?m)^  mLastWakeTime=([0-9]+)(?: \([^\r\n]*\))?\r?$')
    $sleep = [regex]::Matches($main, '(?m)^  mLastSleepTime=([0-9]+)(?: \([^\r\n]*\))?\r?$')
    $state = [regex]::Matches($main, '(?m)^  mWakefulness=([^\s]+)\r?$')
    if ($wake.Count -ne 1 -or $sleep.Count -ne 1 -or $state.Count -ne 1) { return $null }
    if ($state[0].Groups[1].Value -cnotin @('Asleep','Dozing')) { return $null }
    $lastWake = $wake[0].Groups[1].Value
    $lastSleep = $sleep[0].Groups[1].Value
    if ([long]$lastSleep -le [long]$lastWake) { return $null }
    return "$lastWake/$lastSleep"
}

function Get-AndroidPlaybackState([string]$Snapshot, [string]$Package) {
    # Never take a missing session's playback state from the next player.
    $states = @()
    $current = $null
    $sessions = 0
    foreach ($line in ($Snapshot -split "\r?\n")) {
        if ($line -cmatch '^\s*package=(\S*)\s*$') {
            $current = $Matches[1]
            if ($current -ceq $Package) { $sessions++ }
        } elseif ($current -ceq $Package -and $line -cmatch '^\s*state=PlaybackState \{state=(\d+)[,}]') {
            $states += [int]$Matches[1]
        }
    }
    if ($sessions -eq 1 -and $states.Count -eq 1) { return $states[0] }
    return $null
}
