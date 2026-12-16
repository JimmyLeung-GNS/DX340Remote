$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'android-display-state.ps1')
$panel='DisplayDeviceInfo{"Built-in Screen": uniqueId="local:fixture", state-placeholder, type INTERNAL, FLAG_ALLOWED_TO_BE_DEFAULT_DISPLAY}'
$off=$panel.Replace('state-placeholder','state OFF, committedState OFF')
$on=$panel.Replace('state-placeholder','state ON, committedState ON')
$doze=$panel.Replace('state-placeholder','state DOZE, committedState DOZE')
$external=$off.Replace('type INTERNAL','type EXTERNAL')
$cases=@(
    @($off,'OFF'),@($on,'ON'),@($doze,'DOZE'),@($external,'Unknown'),
    @("mDisplayState=OFF`n$on",'ON'),@("$external`n$on",'ON'),
    @("$off`n$on",'Unknown'),@('mDisplayState=OFF','Unknown'),
    @($panel,'Unknown'),@($off.Replace('FLAG_ALLOWED_TO_BE_DEFAULT_DISPLAY','FLAG_DEFAULT_DISPLAY'),'OFF'),
    @($off.Replace('FLAG_ALLOWED_TO_BE_DEFAULT_DISPLAY','FLAG_NOT_DEFAULT_DISPLAY'),'Unknown')
)
foreach($case in $cases){
    $actual=Get-InternalDefaultDisplayState $case[0]
    if($actual-cne$case[1]){throw "Expected $($case[1]), got $actual"}
}
Write-Output "$($cases.Count) display evidence parser cases passed"

$asleep = @(
    'POWER MANAGER (dumpsys power)',
    'Power Manager State:',
    '  mWakefulness=Dozing',
    '  mLastWakeTime=200 (1000 ms ago)',
    '  mLastSleepTime=900 (300 ms ago)',
    '',
    'Battery saver state:',
    '  mLastSleepTime=1',
    'mWakefulness=1'
) -join "`n"
$marker = Get-AndroidSleepMarker $asleep
if ($marker -cne '200/900') { throw 'Did not read both timestamps from the main power section' }
$stable = $asleep.Replace('Dozing','Asleep').Replace('1000 ms','1300 ms')
if ((Get-AndroidSleepMarker $stable) -cne $marker) { throw 'Relative ages must not change the sleep marker' }
$woke = $asleep.Replace('Time=200','Time=1010').Replace('Time=900','Time=1180')
if ((Get-AndroidSleepMarker $woke) -cne '1010/1180') { throw 'Missed a wake and return to sleep between two OFF samples' }
foreach ($sample in @(
    $asleep.Replace('Dozing','Awake'), $asleep.Replace('Time=900','Time=180'),
    $asleep.Replace('Time=900','Time=unknown'), $asleep.Replace('WakeTime','WakeTimestamp'),
    $asleep.Replace('Manager State:','Manager State:/'),
    $asleep.Replace('  mLastWakeTime=',"  mLastWakeTime=199`n  mLastWakeTime="),
    "$asleep`nPower Manager State:", "Power Manager State:`n  mWakefulness=Asleep`n`nOther:`n  mLastWakeTime=10`n  mLastSleepTime=11"
)) {
    if ($null -ne (Get-AndroidSleepMarker $sample)) { throw 'Ambiguous or awake power sample was accepted' }
}
Write-Output 'Sleep timestamps distinguish an intervening wake and reject missing or ambiguous samples'

$apple = 'com.apple.android.music'
$mango = 'com.ibasso.music'
$media = "      package=$apple`n      state=PlaybackState {state=2, position=30}`n      package=$mango`n      state=PlaybackState {state=3, position=0}"
if ((Get-AndroidPlaybackState $media $apple) -ne 2 -or (Get-AndroidPlaybackState $media $mango) -ne 3) {
    throw 'Observed the wrong player'
}
foreach ($sample in @(
    $media.Replace('state=2, position=30}',"state=null`npackage=`nstate=PlaybackState {state=2}"),
    $media.Replace('state=2,','state=unknown,'), $media.Replace("package=$apple","package=$apple.other"),
    $media.Replace("package=$mango","package=$apple"), "$media`npackage=$apple",
    $media.Replace("package=$mango","state=PlaybackState {state=2}`npackage=$mango")
)) {
    if ($null -ne (Get-AndroidPlaybackState $sample $apple)) { throw 'Missing or ambiguous source state was accepted' }
}
Write-Output "Each source must have its own unambiguous playback state"
