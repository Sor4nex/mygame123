[CmdletBinding()]
param(
    [ValidateRange(1, 65535)]
    [int]$Port = 24630,
    [switch]$Waves,
    [switch]$Endless
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $project '.engine\Godot_v4.5.1-stable_win64_console.exe'
$run = Join-Path $project ('.engine\coop-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null
$processes = @()
$extra = if ($Waves) { "--waves" } elseif ($Endless) { "--endless" } else { "" }

try {
    foreach ($role in @('host', 'client')) {
        $log = Join-Path $run "$role.log"
        $arguments = "--headless --path `"$project`" --log-file `"$log`" --script tests/coop_test.gd -- --$role --port=$Port --sync=`"$run`" $extra"
        $processes += Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $project -WindowStyle Hidden -PassThru
    }

    $deadline = [DateTime]::UtcNow.AddSeconds(35)
    foreach ($process in $processes) {
        $remaining = [Math]::Max(0, ($deadline - [DateTime]::UtcNow).TotalMilliseconds)
        if (-not $process.WaitForExit([int]$remaining)) {
            throw "Co-op test timed out. Logs in $run"
        }
    }

    foreach ($role in @('host', 'client')) {
        $log = Join-Path $run "$role.log"
        Write-Output "[$role] $log"
        Get-Content -LiteralPath $log
    }
    if ($processes.Where({ $_.ExitCode -ne 0 }).Count -gt 0) {
        throw 'Co-op integration test failed.'
    }
} finally {
    foreach ($process in $processes) {
        if (-not $process.HasExited) {
            Stop-Process -Id $process.Id
        }
        $process.Dispose()
    }
}
