# Evidence only. Never use a normalized title to choose a player action.
function ConvertTo-AppleQueueLabel([string]$Title) {
    if ([string]::IsNullOrWhiteSpace($Title)) { throw 'Queue title is missing' }
    $label = $Title.Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+', ' '
    if ($label -eq 'Untitled') { throw 'A placeholder cannot establish queue membership' }
    return $label
}

# Compare labels conservatively. One matching title, even on another album,
# prevents a claim that this title was absent. Unlabelled rows are unknown.
function Test-AppleQueueTitleAbsent {
    param([string]$Title, [object[]]$Items, [int]$Total)
    if ($Total -lt 1 -or $Total -gt 10000 -or $Items.Count -ne $Total) {
        throw 'Expected a complete, nonempty queue'
    }
    $label = ConvertTo-AppleQueueLabel $Title
    $absent = $true
    foreach ($item in $Items) {
        if ($item.title -isnot [string]) { throw 'Queue title is missing' }
        $existing = ConvertTo-AppleQueueLabel $item.title
        if ([string]::Equals($existing, $label, [StringComparison]::OrdinalIgnoreCase)) {
            $absent = $false
        }
    }
    return $absent
}

# The public queue and the live control target can belong to different apps.
function Test-AppleQueueSource {
    param($Report)
    $apple = 'com.apple.android.music'
    $selected = $Report.state.source
    if ($Report.requestedSource -isnot [string] -or $Report.requestedSource -cne $apple -or
        $selected -isnot [string] -or
        $selected -cnotin @($apple, 'com.ibasso.music')) { return $false }
    # Older reports have no queueSource and always selected Apple first.
    # An explicit null, conflicting or malformed package is never a legacy receipt.
    $data = $Report.data
    if ($null -eq $data) { return $false }
    $hasPackage = if ($data -is [System.Collections.IDictionary]) {
        $data.Contains('queueSource')
    } else { $null -ne $data.PSObject.Properties['queueSource'] }
    if (!$hasPackage) { return $selected -ceq $apple }
    return $data.queueSource -is [string] -and $data.queueSource -ceq $apple
}

# The debug probe's candidateInQueue field is an exact string comparison.
# Recompute from the full public list before using it as acceptance evidence.
function Get-AppleQueueBaselineResult {
    param($Report, [string]$ExpectedTitle)
    $data = $Report.data
    if ($Report.operation -cne 'CHECK_APPLE_QUEUE_BASELINE' -or $Report.phase -cne 'FINISHED' -or
        $Report.error -or $Report.interruption -or !(Test-AppleQueueSource $Report) -or
        $data.kind -cne 'complete-public-Apple-queue-read-no-playback' -or
        $data.candidateTitle -isnot [string] -or $data.candidateTitle -cne $ExpectedTitle -or
        $data.queue -isnot [array] -or ($data.count -isnot [int] -and $data.count -isnot [long])) {
        throw 'Wrong or incomplete Apple queue receipt'
    }
    $absent = Test-AppleQueueTitleAbsent -Title $ExpectedTitle -Items $data.queue -Total $data.count
    [pscustomobject]@{ count = $data.count; titleAbsentFromCompleteQueueBefore = $absent }
}

# Require a single unchanged revision and contiguous pages, even if skipping
# or duplicating a page would happen to give the same combined item count.
function Assert-AppleQueuePage {
    param($Page, [int]$Offset, [string]$Revision, $Total)
    if ($Page.items -isnot [array] -or $Page.items.Count -lt 1 -or $Page.items.Count -gt 50 -or
        ($Page.offset -isnot [int] -and $Page.offset -isnot [long]) -or
        ($Page.total -isnot [int] -and $Page.total -isnot [long]) -or
        $Page.offset -ne $Offset -or $Page.total -lt 1 -or $Page.total -gt 10000 -or
        $Page.revision -isnot [string] -or $Page.revision -cnotmatch '\A[A-Za-z0-9:_-]+\z' -or
        ($Offset -gt 0 -and ($Page.revision -cne $Revision -or $Page.total -ne $Total))) {
        throw 'Queue changed or incomplete'
    }
    $end = $Offset + $Page.items.Count
    if ($end -gt $Page.total -or
        ($end -eq $Page.total -and $null -ne $Page.nextOffset) -or
        ($end -lt $Page.total -and
            (($Page.nextOffset -isnot [int] -and $Page.nextOffset -isnot [long]) -or $Page.nextOffset -ne $end))) {
        throw 'Invalid queue continuation'
    }
}
