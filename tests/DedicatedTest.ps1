[CmdletBinding()]
param(
    [ValidateRange(1, 65535)]
    [int]$Port = 24750,
    [string]$LegacyPack = '',
    [switch]$Endless
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $project '.engine\Godot_v4.5.1-stable_win64_console.exe'
$run = Join-Path $project ('.engine\dedicated-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null
if ($LegacyPack) { $LegacyPack = (Resolve-Path -LiteralPath $LegacyPack).Path }
$processes = @()
try {
    foreach ($role in @('server', 'first', 'second')) {
        $serverExtra = if ($Endless) { '--endless' } else { '--500' }
        $mode = if ($role -eq 'server') { "-- --dedicated $serverExtra --port=$Port" } else {
            "--script `"$PSScriptRoot/dedicated_client.gd`" -- --$role --port=$Port"
        }
        $packOption = if ($role -eq 'second' -and $LegacyPack) { "--main-pack `"$LegacyPack`"" } else { '' }
        $arguments = "--headless --max-fps 90 --path `"$project`" $packOption --log-file `"$run/$role.log`" $mode"
        $processes += Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $project -WindowStyle Hidden -PassThru
        Start-Sleep -Milliseconds 450
    }
    foreach ($client in $processes[1..2]) {
        if (-not $client.WaitForExit(16000)) { throw "Dedicated test timeout. Logs in $run" }
    }
    foreach ($role in @('server', 'first', 'second')) {
        Get-Content -LiteralPath (Join-Path $run "$role.log")
    }
    if ($processes[1..2].Where({ $_.ExitCode -ne 0 }).Count -gt 0) {
        throw "Dedicated test failed. Logs in $run"
    }
} finally {
    foreach ($process in $processes) {
        if (-not $process.HasExited) { Stop-Process -InputObject $process }
        $process.Dispose()
    }
}
