# Runs the WP-19 grid pathfinding checks (NavGrid).
# This script starts Godot. Run it yourself when you want the test.
#
#   powershell -File scripts/test/nav_grid_test.ps1 -Godot "C:\Path\To\Godot.exe"

param(
    [Parameter(Mandatory = $true)]
    [string] $Godot
)

$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Scene = "res://tests/navigation/nav_grid_test.tscn"

if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Error "Godot executable not found: $Godot"
}

$argList = "--headless --path `"$ProjectRoot`" $Scene"
$proc = Start-Process -FilePath $Godot -ArgumentList $argList -PassThru -Wait -NoNewWindow
if ($proc.ExitCode -ne 0) {
    Write-Output "FAIL: nav grid exited with code $($proc.ExitCode)"
    exit $proc.ExitCode
}

Write-Output "PASS: nav grid"
exit 0
