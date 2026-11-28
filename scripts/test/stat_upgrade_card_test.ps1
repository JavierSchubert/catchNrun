# Runs the WP-22 StatUpgradeCard checks (card text, footer, both panels instance it).
# This script starts Godot. Run it yourself when you want the test.
#
#   powershell -File scripts/test/stat_upgrade_card_test.ps1 -Godot "C:\Path\To\Godot.exe"

param(
    [Parameter(Mandatory = $true)]
    [string] $Godot
)

$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Scene = "res://tests/hud/stat_upgrade_card_test.tscn"

if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Error "Godot executable not found: $Godot"
}

$argList = "--headless --path `"$ProjectRoot`" $Scene"
$proc = Start-Process -FilePath $Godot -ArgumentList $argList -PassThru -Wait -NoNewWindow
if ($proc.ExitCode -ne 0) {
    Write-Output "FAIL: stat upgrade card exited with code $($proc.ExitCode)"
    exit $proc.ExitCode
}

Write-Output "PASS: stat upgrade card"
exit 0
