# No device calls. Keep label comparisons separate from selection identity.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'apple-queue-evidence.ps1')

function Assert-QueueRejected([scriptblock]$Action, [string]$Expected) {
    try { & $Action | Out-Null }
    catch {
        if ($_.Exception.Message -notlike "*$Expected*") { throw }
        return
    }
    throw "Missing error for $Expected"
}

$rows = @(@{title='Earlier'}, @{title='BLOOD on FIRE'}, @{title='Blood On Fire'})
if (Test-AppleQueueTitleAbsent 'Blood on Fire' $rows 3) { throw 'Case variant counted as absent' }
if (Test-AppleQueueTitleAbsent ('  ' + [char]0xff22 + 'lood' + [char]0x3000 + 'on   FIRE ') $rows 3) { throw 'Width and spacing differ' }
if (!(Test-AppleQueueTitleAbsent 'Blood on Fire (Live)' $rows 3)) { throw 'Do not collapse different editions' }
if (!(Test-AppleQueueTitleAbsent 'Ai o Mitsukete' $rows 3)) { throw 'Distinct title expected' }
Assert-QueueRejected { Test-AppleQueueTitleAbsent 'Title' $rows 4 } 'complete'
Assert-QueueRejected { Test-AppleQueueTitleAbsent 'Title' @() 0 } 'complete'
Assert-QueueRejected { Test-AppleQueueTitleAbsent 'Title' @(@{title='Title'},@{}) 2 } 'missing'
Assert-QueueRejected { Test-AppleQueueTitleAbsent 'Title' @(@{title='Untitled'}) 1 } 'placeholder'
Assert-QueueRejected { Test-AppleQueueTitleAbsent ' ' $rows 3 } 'missing'

$report = @{
    operation='CHECK_APPLE_QUEUE_BASELINE'
    phase='FINISHED'
    requestedSource='com.apple.android.music'
    state=@{ source='com.apple.android.music' }
    data=@{
        kind='complete-public-Apple-queue-read-no-playback'
        candidateTitle='Blood on Fire'
        count=3
        queue=$rows
        candidateInQueue=$false
    }
}
$result = Get-AppleQueueBaselineResult $report 'Blood on Fire'
if ($result.count -ne 3 -or $result.titleAbsentFromCompleteQueueBefore) { throw 'Do not trust the raw flag' }
Assert-QueueRejected { Get-AppleQueueBaselineResult $report 'Wrong song' } 'receipt'
$report.state.source = 'com.ibasso.music'
Assert-QueueRejected { Get-AppleQueueBaselineResult $report 'Blood on Fire' } 'receipt'
$report.data.queueSource = $report.requestedSource
$fromMango = $report | ConvertTo-Json -Depth 8 | ConvertFrom-Json
$result = Get-AppleQueueBaselineResult $fromMango 'Blood on Fire'
if ($result.count -ne 3 -or $result.titleAbsentFromCompleteQueueBefore) { throw 'Wrong queue during cross-source read' }
$fromMango.requestedSource = @($report.requestedSource)
Assert-QueueRejected { Get-AppleQueueBaselineResult $fromMango 'Blood on Fire' } 'receipt'
$fromMango.requestedSource = 'com.ibasso.music'
Assert-QueueRejected { Get-AppleQueueBaselineResult $fromMango 'Blood on Fire' } 'receipt'
$report.state.source = $report.requestedSource
foreach ($wrong in @($null, 'com.ibasso.music', @($report.requestedSource), 'COM.APPLE.ANDROID.MUSIC')) {
    $report.data.queueSource = $wrong
    Assert-QueueRejected { Get-AppleQueueBaselineResult $report 'Blood on Fire' } 'receipt'
}
$report.data.queueSource = $report.requestedSource
$report.phase = 'STARTED'
Assert-QueueRejected { Get-AppleQueueBaselineResult $report 'Blood on Fire' } 'receipt'
$report.phase = 'FINISHED'
$report.error = 'EXPIRED_ITEM'
Assert-QueueRejected { Get-AppleQueueBaselineResult $report 'Blood on Fire' } 'receipt'

$first = '{"revision":"R1","offset":0,"items":[{"title":"First"}],"nextOffset":1,"total":2}' | ConvertFrom-Json
$last = '{"revision":"R1","offset":1,"items":[{"title":"Last"}],"nextOffset":null,"total":2}' | ConvertFrom-Json
Assert-AppleQueuePage $first 0 $null $null
Assert-AppleQueuePage $last 1 'R1' 2
Assert-QueueRejected { Assert-AppleQueuePage $last 1 'r1' 2 } 'changed'
Assert-QueueRejected { Assert-AppleQueuePage $last 1 'R1' 3 } 'changed'
Assert-QueueRejected { Assert-AppleQueuePage $last 0 $null $null } 'changed'
$last.nextOffset = 2
Assert-QueueRejected { Assert-AppleQueuePage $last 1 'R1' 2 } 'continuation'
foreach ($bad in @($null, 0, 2, '1', 1.0)) {
    $first.nextOffset = $bad
    Assert-QueueRejected { Assert-AppleQueuePage $first 0 $null $null } 'continuation'
}
$first.items = @()
Assert-QueueRejected { Assert-AppleQueuePage $first 0 $null $null } 'changed'
'Apple queue label and pagination checks passed'
