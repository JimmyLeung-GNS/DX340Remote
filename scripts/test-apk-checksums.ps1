$ErrorActionPreference = 'Stop'
$update = Join-Path $PSScriptRoot 'update-apk-checksums.ps1'
$scratch = Join-Path (Split-Path $PSScriptRoot -Parent) ('work/apk-check-' + [Guid]::NewGuid().ToString('N'))
$root = (New-Item -ItemType Directory -Path $scratch).FullName
$phone = Join-Path $root 'dx340-phone.apk'
$player = Join-Path $root 'dx340-companion.apk'
$foreign = Join-Path $root 'previous-device.apk'
$manifest = Join-Path $root 'SHA256SUMS.txt'
function Assert-PackageList([string[]]$Names) {
    $expected = foreach ($name in $Names) {
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $root $name)).Hash
        "$($hash.ToLowerInvariant())  $name"
    }
    $actual = [IO.File]::ReadAllLines($manifest)
    if (($expected -join "`n") -cne ($actual -join "`n")) { throw 'Unexpected package names, order or digest' }
    if ([IO.File]::ReadAllBytes($manifest)[0] -eq 0xef) { throw 'Unexpected UTF-8 BOM' }
}
try {
    [IO.File]::WriteAllText($foreign, 'exclude')
    [IO.File]::WriteAllText($phone, 'one')
    & $update -Directory $root
    Assert-PackageList @('dx340-phone.apk')
    [IO.File]::WriteAllText($player, 'two')
    & $update -Directory $root
    Assert-PackageList @('dx340-companion.apk', 'dx340-phone.apk')
    [IO.File]::WriteAllText($phone, 'three')
    & $update -Directory $root
    Assert-PackageList @('dx340-companion.apk', 'dx340-phone.apk')
    $before = [IO.File]::ReadAllText($manifest)
    Remove-Item -LiteralPath $player, $phone
    try {
        & $update -Directory $root
        throw 'Empty inventory accepted'
    } catch {
        if ($_.Exception.Message -notlike 'No DX340 APKs found.*') { throw }
    }
    if ([IO.File]::ReadAllText($manifest) -cne $before) { throw 'Empty scan changed the previous inventory' }
    Write-Output 'Phone, native, phone refresh and empty-scan checksum checks passed.'
} finally {
    foreach ($file in @($phone, $player, $foreign, $manifest)) {
        if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
    }
    [IO.Directory]::Delete($root)
}
