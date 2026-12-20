# The Flutter and native builds update the same local package directory.
# Regenerate the inventory after either build, including phone-only updates.
param([string]$Directory = (Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts'))
$ErrorActionPreference = 'Stop'
$root = (Get-Item -LiteralPath $Directory).FullName
$lines = @(Get-ChildItem -LiteralPath $root -File -Filter 'dx340-*.apk' |
    Sort-Object Name | ForEach-Object {
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLowerInvariant()
        "$hash  $($_.Name)"
    })
if (!$lines.Count) { throw 'No DX340 APKs found. Kept any existing checksum inventory.' }
$target = Join-Path $root 'SHA256SUMS.txt'
$temp = Join-Path $root ('.apk-checksums-' + [Guid]::NewGuid().ToString('N'))
$backup = $temp + '.bak'
try {
    [IO.File]::WriteAllLines($temp, [string[]]$lines, [Text.UTF8Encoding]::new($false))
    if ([IO.File]::Exists($target)) {
        [IO.File]::Replace($temp, $target, $backup)
        Remove-Item -LiteralPath $backup
    } else {
        [IO.File]::Move($temp, $target)
    }
} finally {
    if ([IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp }
}
