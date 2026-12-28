$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $bin = '.engine\Godot_v4.5.1-stable_win64'
    & "${bin}_console.exe" --headless --path . --log-file .engine/build.log --script tests/package.gd
    if ($LASTEXITCODE -ne 0) { throw 'Pack failed' }
    Copy-Item -LiteralPath 'assets\LICENSE.txt' -Destination 'build\KayKit-LICENSE.txt' -Force
    Copy-Item -LiteralPath 'assets\MakeHuman-CREDITS.txt', 'assets\Quaternius-CREDITS.txt', 'README.md' -Destination 'build' -Force
    Copy-Item -LiteralPath "${bin}.exe" -Destination 'build\RIFT.exe' -Force
} finally {
    Pop-Location
}
