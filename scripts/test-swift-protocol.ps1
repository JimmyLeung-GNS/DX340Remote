#requires -Version 7.0
<#
Run the platform-independent protocol tests on a Windows x64 Swift toolchain.
No package downloads, SwiftPM manifest edits, Apple accounts or iOS builds.
#>
[CmdletBinding()]
param(
    [string]$SwiftCompiler = 'swiftc.exe',
    [string]$PlatformDeveloper,
    [string]$Runtime,
    [string]$ZlibRoot,
    [switch]$LyricsOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (-not $IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Use Swift for Windows x64 here. On macOS run swift test --package-path apple.'
}

$root = Split-Path -Parent $PSScriptRoot
$swift = (Get-Command $SwiftCompiler -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
# Use the toolchain's own frontend when its dependency scanner cannot
# load the installed runtime from this process-local path.
$flags = @()
if ($Runtime) { $flags += '-nonlib-dependency-scanner' }
$version = & $swift @flags --version
if ($LASTEXITCODE -ne 0 -or ($version -join ' ') -notmatch 'Swift version (\d+[.]\d+[.]\d+)') {
    throw 'Cannot identify this Swift compiler. Check its runtime and PATH.'
}
$release = $Matches[1]
$version | Write-Output
if (-not $PlatformDeveloper) {
    if ($env:SDKROOT -and (Test-Path -LiteralPath (Join-Path $env:SDKROOT 'usr/lib/swift/windows'))) {
        $PlatformDeveloper = Split-Path -Parent (Split-Path -Parent $env:SDKROOT)
    } else {
        $developer = (Get-Item -LiteralPath $swift).Directory.Parent.Parent.Parent.Parent
        $PlatformDeveloper = Join-Path $developer.FullName "Platforms/$release/Windows.platform/Developer"
    }
}
$platform = (Resolve-Path -LiteralPath $PlatformDeveloper).Path
$sdk = (Resolve-Path -LiteralPath (Join-Path $platform 'SDKs/Windows.sdk')).Path
$xctest = (Resolve-Path -LiteralPath (Join-Path $platform "Library/XCTest-$release/usr")).Path
$testing = (Resolve-Path -LiteralPath (Join-Path $platform "Library/Testing-$release/usr/bin64")).Path
$module = Join-Path $xctest 'lib/swift/windows'
$library = Join-Path $module 'x86_64'
$paths = @((Split-Path -Parent $swift), (Join-Path $xctest 'bin64'), $testing)
if ($Runtime) { $paths += (Resolve-Path -LiteralPath $Runtime).Path }

# Work in a unique directory so a failed compiler invocation can never run
# an earlier test executable. The child environment is local to this script.
$run = Join-Path $root ("artifacts/swift-windows/" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null
Write-Output "Swift protocol test directory $run"
$before = @{}
foreach ($key in @('PATH','SDKROOT','SWIFT_MODULECACHE_PATH','CLANG_MODULE_CACHE_PATH')) {
    $before[$key] = [Environment]::GetEnvironmentVariable($key)
}
try {
    $env:Path = ($paths + $env:Path) -join ';'
    $env:SDKROOT = $sdk
    $env:SWIFT_MODULECACHE_PATH = Join-Path $run 'swift-cache'
    $env:CLANG_MODULE_CACHE_PATH = Join-Path $run 'clang-cache'
    # Optional local x64 zlib development install. Apple builds use the SDK
    # module directly. Do not download binaries or change the machine PATH.
    if ($ZlibRoot) {
        $header = (Resolve-Path -LiteralPath (Join-Path $ZlibRoot 'include/zlib.h')).Path.Replace('\','/')
        $importLib = (Resolve-Path -LiteralPath (Join-Path $ZlibRoot 'lib/zlib.lib')).Path
        $binary = (Resolve-Path -LiteralPath (Join-Path $ZlibRoot 'bin/zlib.dll')).Path
        $env:Path = (Split-Path -Parent $binary) + ';' + $env:Path
        $zModule = New-Item -ItemType Directory -Path (Join-Path $run 'zlib')
        ('module zlib [system] { header "' + $header + '" link "zlib" export * }') |
            Set-Content -LiteralPath (Join-Path $zModule.FullName 'module.modulemap') -Encoding utf8NoBOM
        $flags += @('-I', $zModule.FullName, '-L', (Split-Path -Parent $importLib), '-l', 'zlib')
    }

    # Parse the bridge and native clients for syntax only. This cannot check
    # the Apple SDK imports, SwiftUI types or Bluetooth behavior.
    $dirs = 'apple/BLEClient','apple/DXRemote','apple/DXRemoteWatch','apple/DXWatchLauncher','apple/ProtocolModels','apple/Tests','phone/ios/Runner','phone/ios/RunnerTests','phone/ios/LyricsLive'
    $files = @(foreach ($dir in $dirs) {
        Get-ChildItem -LiteralPath (Join-Path $root $dir) -Filter '*.swift' -File -Recurse
    })
    foreach ($file in $files) {
        & $swift -frontend -parse $file.FullName
        if ($LASTEXITCODE -ne 0) { throw "Syntax error in $($file.Name)" }
    }
    Write-Output "Parsed $($files.Count) Swift files (syntax only)."
    $models = @('Framing','LyricTimeline','WatchControls','WatchLyrics')
    $sources = $models | ForEach-Object { Join-Path $root "apple/ProtocolModels/$_.swift" }
    $tests = $models | ForEach-Object { Join-Path $root "apple/Tests/$($_)Tests.swift" }
    $total = 0
    $entries = foreach ($file in $tests) {
        $class = [IO.Path]::GetFileNameWithoutExtension($file)
        $suite = [IO.File]::ReadAllText($file)
        $methods = [regex]::Matches($suite, '(?m)^[ \t]*func (test\w+)\(\)\s*(?:throws\s*)?\{')
        if (-not $methods.Count -or $methods.Count -ne [regex]::Matches($suite, '\bfunc\s+test\w+').Count) {
            throw "Update XCTest discovery for the current $class method signatures."
        }
        if ($LyricsOnly -and $class -eq 'WatchControlsTests') { continue }
        $beforeSuite = $total
        'testCase(['
        foreach ($method in $methods) {
            $name = $method.Groups[1].Value
            if ($class -eq 'WatchLyricsTests' -and $name -eq 'testWatchCorrectionIsBoundToTheRecordingAndScheduleWithoutSavingWords') {
                # The timing preference fingerprint uses CryptoKit on Apple systems.
                continue
            }
            if ($LyricsOnly -and $class -eq 'FramingTests' -and
                $name -notmatch '^test(MusicLyricCompression|MangoTime|PlaybackAge|OnlyACleanError|ExpiredFragments|LargeReply|PageAndControl|OtherMessages|TotalLifetime|FullLimit|SharedFixtures)') {
                continue
            }
            if ($name -like 'testMusicLyricCompression*' -and !$ZlibRoot) {
                Write-Host 'Skipping the zlib fixture. Supply -ZlibRoot for compressed lyric verification.'
                continue
            }
            $total++
            '("' + $name + '", ' + $class + '.' + $name + '),'
        }
        if ($total -eq $beforeSuite) { throw "No Windows tests selected for $class." }
        ']),'
    }
    $main = Join-Path $run 'main.swift'
    [IO.File]::WriteAllLines($main, [string[]](@('import XCTest','XCTMain([') + $entries + '])'))
    $flags += @('-swift-version','5')
    & $swift @flags -parse-as-library -enable-testing -module-name DXProtocol -emit-library -emit-module -emit-module-path (Join-Path $run 'DXProtocol.swiftmodule') -o (Join-Path $run 'DXProtocol.dll') @sources
    if ($LASTEXITCODE -ne 0) { throw 'Swift protocol compilation failed.' }
    $runner = Join-Path $run 'FramingTests.exe'
    & $swift @flags -I $run -I $module -L $library -lXCTest -L $run -lDXProtocol -o $runner @tests $main
    if ($LASTEXITCODE -ne 0) { throw 'XCTest build failed.' }
    $log = Join-Path $run 'FramingTests.log'
    & $runner 2>&1 | Tee-Object -FilePath $log
    if ($LASTEXITCODE -ne 0) { throw "XCTest failed with exit code $LASTEXITCODE. Check the matching runtime and the test log." }
    if (-not (Select-String -LiteralPath $log -SimpleMatch "Executed $total tests, with 0 failures" -Quiet)) {
        throw 'The XCTest summary did not confirm the complete set of discovered protocol tests.'
    }
    Write-Output "Passed $total protocol tests. Apple artwork, Watch preference storage, SDKs and physical BLE require separate verification."
} finally {
    foreach ($key in $before.Keys) {
        # PowerShell coerces $null to the empty string for a string parameter.
        [Environment]::SetEnvironmentVariable($key, ($before[$key] ?? [NullString]::Value))
    }
}
