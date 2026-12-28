$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $bin = '.engine\Godot_v4.5.1-stable_win64'
    & "${bin}_console.exe" --headless --path . --log-file .engine/lab-build.log --script lab/pack.gd
    if ($LASTEXITCODE -ne 0) { throw 'Pack failed' }
    Copy-Item -LiteralPath "${bin}.exe" -Destination 'build\SwordLab\SwordLab.exe' -Force
    Copy-Item -LiteralPath 'assets\Quaternius-CREDITS.txt', 'lab\README.md', 'build\GODOT-LICENSE.txt' -Destination 'build\SwordLab' -Force
    & "${bin}_console.exe" --headless --path . --main-pack build/SwordLab/SwordLab.pck --log-file .engine/lab-test.log --quit-after 10 -- --check
    if ($LASTEXITCODE -ne 0 -or (Select-String -Path .engine/lab-test.log -Pattern '^\s*(SCRIPT )?ERROR:')) { throw 'Check failed' }
    tar -a -cf build/RIFT-SwordLab-Windows.zip -C build/SwordLab SwordLab.exe SwordLab.pck README.md GODOT-LICENSE.txt Quaternius-CREDITS.txt
    if ($LASTEXITCODE -ne 0) { throw 'Archive failed' }
} finally {
    Pop-Location
}
