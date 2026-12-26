#requires -Version 7.0
<#
Run the shared offline reader and timing tests on Windows without ADB.
Use an existing Flutter SDK and locked dependencies. No installs or device calls.
#>
[CmdletBinding()]
param([string]$FlutterRoot = $env:FLUTTER_ROOT)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
if (!$FlutterRoot) {
    $local = Join-Path $root 'work/flutter'
    if (Test-Path -LiteralPath "$local/bin/flutter.bat") {
        $FlutterRoot = $local
    } else {
        $flutter = Get-Command flutter.bat -CommandType Application -ErrorAction Stop
        $FlutterRoot = Split-Path -Parent (Split-Path -Parent $flutter.Source)
    }
}
$sdk = (Resolve-Path -LiteralPath $FlutterRoot).Path
$version = & "$sdk/bin/flutter.bat" --version --machine | ConvertFrom-Json
if ($LASTEXITCODE -or $version.frameworkVersion -ne '3.41.4' -or
    $version.frameworkRevision -ne 'ff37bef603469fb030f2b72995ab929ccfc227f0') {
    throw 'Use the pinned Flutter 3.41.4 SDK.'
}
$dart = Join-Path $sdk 'bin/cache/dart-sdk/bin/dart.exe'
# Do not send the anchored regular expression through cmd.exe or flutter.bat.
# A stripped caret turns the negative lookahead into an unanchored match.
$runner = @("--packages=$sdk/packages/flutter_tools/.dart_tool/package_config.json",
            "$sdk/bin/cache/flutter_tools.snapshot", 'test', '--no-pub',
            '--concurrency=1', '--reporter', 'expanded', '--name')
$originalRoot = $env:FLUTTER_ROOT
Push-Location -LiteralPath "$root/phone"
try {
    $env:FLUTTER_ROOT = $sdk
    & "$sdk/bin/flutter.bat" pub get --offline --enforce-lockfile
    if ($LASTEXITCODE) { throw 'Locked Flutter dependencies unavailable offline.' }
    & "$sdk/bin/flutter.bat" analyze --no-pub
    if ($LASTEXITCODE) { throw 'Phone analysis failed.' }
    $files = @('test/lyric_reader_test.dart', 'test/lyrics_test.dart',
               'test/lyrics_controls_test.dart', 'test/playback_progress_test.dart')
    & $dart @runner '^(?!.*[Vv]olume).*' @files
    if ($LASTEXITCODE) { throw 'Reader and playback checks failed.' }
    $captures = 'iPhone capture replaces|iPhone app switch retires|iPhone saved choice|capture keeps one offline file'
    & $dart @runner $captures 'test/presentation_capture_test.dart'
    if ($LASTEXITCODE) { throw 'iPhone reader fixture checks failed.' }
} finally {
    Pop-Location
    $env:FLUTTER_ROOT = $originalRoot
}
