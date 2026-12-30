param([switch]$Showcase)

$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $bin = '.engine\Godot_v4.5.1-stable_win64'
    $target = 'build'
    if ($Showcase) { $target = 'build\Showcase' }
    $packArgs = @('--headless', '--path', '.', '--log-file', '.engine/build.log', '--script', 'tests/package.gd')
    if ($Showcase) { $packArgs += @('--', '--showcase-pack') }
    & "${bin}_console.exe" @packArgs
    if ($LASTEXITCODE -ne 0) { throw 'Pack failed' }
    Copy-Item -LiteralPath 'assets\LICENSE.txt' -Destination "$target\KayKit-LICENSE.txt" -Force
    if ($Showcase) {
        Copy-Item -LiteralPath 'assets\MakeHuman-CREDITS.txt', 'assets\Quaternius-CREDITS.txt', 'SHOWCASE.md' -Destination $target -Force
    } else {
        Copy-Item -LiteralPath 'assets\MakeHuman-CREDITS.txt', 'assets\Quaternius-CREDITS.txt', 'README.md' -Destination $target -Force
    }
    Copy-Item -LiteralPath "${bin}.exe" -Destination "$target\RIFT.exe" -Force
    if ($Showcase) {
        Set-Content -LiteralPath "$target\PLAY.cmd" -Value @('@echo off', 'cd /d "%~dp0"', 'start "" "RIFT.exe" -- --showcase') -Encoding ASCII
    }
} finally {
    Pop-Location
}
