# CatchNRun integration test: every automated check, then the Web export.
#
#   integration_test.cmd                         (repo root; terminal or double-click)
#   integration_test.cmd -Godot "C:\Path\To\Godot_v4.x_console.exe"   (first run only)
#
# The Godot path is remembered in godot_path.local (gitignored) after the first run.
#
# Steps (each one is reported PASS / FAIL / SKIP in the summary):
#   1. import    Godot imports the project (catches broken resources and parse errors).
#   2. python    Offline checks in tools/test/*.py.                        (-SkipPython)
#   3. headless  Every automated scene tests/**/*_test.tscn, simulated with --fixed-fps 60
#                (as fast as the CPU allows instead of real time).        (-Filter <text>)
#                Interactive scenes are named *_playground.tscn and never run here.
#   4. smoke     scripts/test/smoke_test.ps1: host + 3 bots over WebSocket. (-SkipSmoke)
#   5. web       Export the "Web" preset to build/web and check it is complete and
#                servable over HTTP. -Browser also boots it in headless Edge/Chrome
#                (needs: pip install playwright).                         (-SkipWeb)
#
# -Quick is the feature-development loop: only the scenes the change touches
# (tools/test/select_tests.py: uncommitted changes, or since -Base <ref>), the smoke test only
# when network code changed, no web export. Run the full suite (no -Quick) before a merge.
#
# build/test-reports/integration_summary.txt lists every result; build/test-reports/logs/
# keeps a log only for steps that FAILED (passing logs are deleted). Exit code 0 = all passed.

param(
    [string] $Godot = $env:GODOT,
    [switch] $SkipPython,
    [switch] $SkipSmoke,
    [switch] $SkipWeb,
    [switch] $Browser,
    [switch] $ExportDebug,
    [string] $Filter = "",
    [switch] $Quick,
    [string] $Base = "HEAD",
    [int] $TestTimeout = 180
)

$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ReportDir = Join-Path $ProjectRoot "build\test-reports"
$LogDir = Join-Path $ReportDir "logs"
$WebDir = Join-Path $ProjectRoot "build\web"
# Start every run clean: logs only ever describe the latest run.
if (Test-Path -LiteralPath $LogDir) { Remove-Item -LiteralPath $LogDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

$script:Results = New-Object System.Collections.Generic.List[object]
$RunStart = Get-Date

# Records a result. A log is only worth keeping when something failed, so the log of a
# passing / skipped step is deleted: build/test-reports/logs/ then lists just the failures.
function Add-Result {
    param([string] $Step, [string] $Name, [string] $Status, [double] $Seconds, [string] $Detail = "",
        [string] $Log = "")
    if ($Log -and $Status -ne "FAIL" -and (Test-Path -LiteralPath $Log)) {
        Remove-Item -LiteralPath $Log -Force
    }
    $script:Results.Add([pscustomobject]@{
        Step = $Step; Name = $Name; Status = $Status; Seconds = [math]::Round($Seconds, 1); Detail = $Detail
    })
    $color = "Green"
    if ($Status -eq "FAIL") { $color = "Red" } elseif ($Status -eq "SKIP") { $color = "Yellow" }
    $line = "  [{0}] {1,-5} {2}" -f $Step, $Status, $Name
    if ($Detail) { $line += "  - $Detail" }
    Write-Host $line -ForegroundColor $color
}

function Write-Section([string] $Title) {
    Write-Host ""
    Write-Host "== $Title" -ForegroundColor Cyan
}

# Double-clicking integration_test.cmd opens a window that would close before the result
# can be read: wait for Enter only when Explorer started us (explorer -> cmd -> powershell).
function Exit-Run([int] $Code) {
    try {
        $me = Get-CimInstance Win32_Process -Filter "ProcessId = $PID"
        $cmd = Get-CimInstance Win32_Process -Filter "ProcessId = $($me.ParentProcessId)"
        $top = Get-CimInstance Win32_Process -Filter "ProcessId = $($cmd.ParentProcessId)"
        if ($cmd.Name -eq "cmd.exe" -and $null -ne $top -and $top.Name -eq "explorer.exe") {
            Read-Host "Press Enter to close" | Out-Null
        }
    } catch {}
    exit $Code
}

# Per-machine Godot path, remembered after the first successful -Godot (gitignored).
$GodotPathFile = Join-Path $ProjectRoot "godot_path.local"

# Order: -Godot, $env:GODOT, godot_path.local, PATH. A path given explicitly is saved to
# godot_path.local so every later run works with no arguments at all.
function Resolve-Godot {
    param([string] $Hint)
    if ($Hint) {
        if (-not (Test-Path -LiteralPath $Hint)) { throw "Godot executable not found: $Hint" }
        $resolved = (Resolve-Path -LiteralPath $Hint).Path
        [IO.File]::WriteAllText($GodotPathFile, $resolved)
        return $resolved
    }
    if (Test-Path -LiteralPath $GodotPathFile) {
        $saved = ([IO.File]::ReadAllText($GodotPathFile)).Trim()
        if ($saved -and (Test-Path -LiteralPath $saved)) { return $saved }
        Write-Host "  godot_path.local points to a missing file: $saved" -ForegroundColor Yellow
    }
    foreach ($name in @("godot4", "godot", "Godot_v4*_console*")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd) { return $cmd.Source }
    }
    throw ("Godot not found. Run once with -Godot <path to the Godot *console* exe>; " +
        "it is remembered in godot_path.local.")
}

# Runs Godot with a timeout; output goes to build/test-reports/logs/<LogName>.log.
function Invoke-Godot {
    param([string] $Arguments, [string] $LogName, [int] $TimeoutSec)
    $out = Join-Path $LogDir "$LogName.log"
    $err = Join-Path $LogDir "$LogName.err.log"
    $argList = "--headless --path `"$ProjectRoot`" $Arguments"
    $proc = Start-Process -FilePath $script:GodotExe -ArgumentList $argList -PassThru -NoNewWindow `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $proc.Handle # cache the handle so ExitCode is readable after exit
    $timedOut = -not $proc.WaitForExit($TimeoutSec * 1000)
    if ($timedOut) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        $proc.WaitForExit(5000) | Out-Null
    }
    # Godot writes errors to stderr; fold them into the one log file per run.
    $text = ""
    foreach ($path in @($out, $err)) {
        if (Test-Path -LiteralPath $path) { $text += [IO.File]::ReadAllText($path) + "`n" }
    }
    [IO.File]::WriteAllText($out, $text)
    if (Test-Path -LiteralPath $err) { Remove-Item -LiteralPath $err -Force }
    $code = -1
    if (-not $timedOut) { $code = $proc.ExitCode }
    return [pscustomobject]@{ ExitCode = $code; TimedOut = $timedOut; Output = $text; Log = $out }
}

function Find-Python {
    foreach ($name in @("python", "py", "python3")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd) { return $cmd.Source }
    }
    return $null
}

function Test-PortFree([int] $Port) {
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
    try { $listener.Start(); $listener.Stop(); return $true } catch { return $false }
}

# Lines worth showing when a Godot test fails: its own " - " failure list and script errors.
function Get-FailureLines([string] $Output) {
    $lines = $Output -split "`r?`n" | Where-Object {
        $_ -cmatch "^ - " -or $_ -cmatch "SCRIPT ERROR" -or $_ -cmatch "Parse Error" -or $_ -cmatch "^FAIL"
    }
    return ($lines | Select-Object -First 8) -join " | "
}

$script:GodotExe = Resolve-Godot $Godot
Write-Host "CatchNRun integration test" -ForegroundColor Cyan
Write-Host "  project: $ProjectRoot"
Write-Host "  godot:   $script:GodotExe"
Write-Host "  logs:    $LogDir"

# 1. Import ---------------------------------------------------------------------------
Write-Section "1/5 import"
$t = Get-Date
$import = Invoke-Godot -Arguments "--import" -LogName "import" -TimeoutSec 600
$importErrors = ($import.Output -split "`r?`n" | Where-Object { $_ -match "SCRIPT ERROR|Parse Error|Failed to load" })
if ($import.TimedOut) {
    Add-Result "import" "project import" "FAIL" ((Get-Date) - $t).TotalSeconds "timed out"
} elseif ($importErrors.Count -gt 0) {
    Add-Result "import" "project import" "FAIL" ((Get-Date) - $t).TotalSeconds (($importErrors | Select-Object -First 3) -join " | ")
} else {
    Add-Result "import" "project import" "PASS" ((Get-Date) - $t).TotalSeconds -Log $import.Log
}

# 2. Python offline checks ------------------------------------------------------------
Write-Section "2/5 python (tools/test)"
$python = Find-Python
if ($SkipPython) {
    Add-Result "python" "tools/test/*.py" "SKIP" 0 "-SkipPython"
} elseif ($null -eq $python) {
    Add-Result "python" "tools/test/*.py" "SKIP" 0 "python not found on PATH"
} else {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $ProjectRoot "tools\test") -Filter "test_*.py" | Sort-Object Name) {
        if ($Filter -and $file.Name -notlike "*$Filter*") { continue }
        $t = Get-Date
        $prev = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $out = & $python $file.FullName 2>&1 | Out-String
        $code = $LASTEXITCODE
        $ErrorActionPreference = $prev
        $pyLog = Join-Path $LogDir "python_$($file.BaseName).log"
        [IO.File]::WriteAllText($pyLog, $out)
        if ($code -eq 0) {
            Add-Result "python" $file.Name "PASS" ((Get-Date) - $t).TotalSeconds -Log $pyLog
        } else {
            $fails = ($out -split "`r?`n" | Where-Object { $_ -match "^(FAIL|ERROR)" } | Select-Object -First 4) -join " | "
            Add-Result "python" $file.Name "FAIL" ((Get-Date) - $t).TotalSeconds $fails
        }
    }
}

# 3. Headless Godot test scenes -------------------------------------------------------
Write-Section "3/5 headless Godot tests (tests/**/*_test.tscn)"
$scenes = Get-ChildItem -LiteralPath (Join-Path $ProjectRoot "tests") -Recurse -Filter "*_test.tscn" | Sort-Object FullName
$quickPick = $null
if ($Quick) {
    if ($null -eq $python) { throw "-Quick needs python on PATH (tools/test/select_tests.py)" }
    $json = & $python (Join-Path $ProjectRoot "tools\test\select_tests.py") --json --base $Base
    if ($LASTEXITCODE -ne 0) { throw "select_tests.py failed (is -Base '$Base' a valid git ref?)" }
    $quickPick = $json | ConvertFrom-Json
    Write-Host ("  -Quick: {0} changed file(s) since {1} -> {2} test scene(s), smoke {3}" -f `
        @($quickPick.changed).Count, $Base, @($quickPick.scenes).Count, $(if ($quickPick.smoke) { "needed" } else { "not needed" }))
    foreach ($rel in @($quickPick.uncovered)) { Write-Host "  no test refers to $rel - consider adding one" -ForegroundColor Yellow }
}
foreach ($scene in $scenes) {
    $rel = $scene.FullName.Substring($ProjectRoot.Length + 1).Replace("\", "/")
    if ($Filter -and $rel -notlike "*$Filter*") { continue }
    if ($null -ne $quickPick -and @($quickPick.scenes) -notcontains $rel) { continue }
    $testScript = [IO.Path]::ChangeExtension($scene.FullName, ".gd")
    # Automated tests end with get_tree().quit(<code>); interactive sandboxes only quit on Esc.
    if (-not (Test-Path -LiteralPath $testScript) -or
            -not (Select-String -LiteralPath $testScript -Pattern "get_tree\(\)\.quit\([^)]" -Quiet)) {
        Add-Result "headless" $rel "SKIP" 0 "interactive sandbox"
        continue
    }
    $t = Get-Date
    $logName = "godot_" + ($rel -replace "[/\\.]", "_")
    # --fixed-fps: every frame advances 1/60 s of game time, without waiting for the wall clock.
    $run = Invoke-Godot -Arguments "--fixed-fps 60 res://$rel" -LogName $logName -TimeoutSec $TestTimeout
    $seconds = ((Get-Date) - $t).TotalSeconds
    if ($run.TimedOut) {
        Add-Result "headless" $rel "FAIL" $seconds "timed out after $TestTimeout s"
    } elseif ($run.ExitCode -eq 0) {
        Add-Result "headless" $rel "PASS" $seconds -Log $run.Log
    } else {
        Add-Result "headless" $rel "FAIL" $seconds (Get-FailureLines $run.Output)
    }
}

# 4. Multiplayer smoke test -----------------------------------------------------------
Write-Section "4/5 multiplayer smoke test"
if ($SkipSmoke -or $Filter -or ($null -ne $quickPick -and -not $quickPick.smoke)) {
    $why = "-SkipSmoke"
    if ($Filter) { $why = "-Filter set" }
    if ($null -ne $quickPick -and -not $quickPick.smoke) { $why = "-Quick: no network code changed" }
    Add-Result "smoke" "host + 3 bots" "SKIP" 0 $why
} elseif (-not (Test-PortFree 9082)) {
    Add-Result "smoke" "host + 3 bots" "FAIL" 0 "port 9082 is busy - stop the running game server first"
} else {
    $t = Get-Date
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "test\smoke_test.ps1") -Godot $script:GodotExe 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    [IO.File]::WriteAllText((Join-Path $LogDir "smoke.log"), $out)
    $last = ($out.Trim() -split "`r?`n" | Select-Object -Last 6) -join " | "
    if ($code -eq 0) {
        Add-Result "smoke" "host + 3 bots" "PASS" ((Get-Date) - $t).TotalSeconds -Log (Join-Path $LogDir "smoke.log")
        # The per-bot reports only matter for diagnosing a failed run.
        Remove-Item -LiteralPath (Join-Path $ReportDir "multiplayer") -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Add-Result "smoke" "host + 3 bots" "FAIL" ((Get-Date) - $t).TotalSeconds $last
    }
}

# 5. Web export -----------------------------------------------------------------------
Write-Section "5/5 web export"
if ($SkipWeb -or $Filter -or $Quick) {
    $why = "-SkipWeb"
    if ($Filter) { $why = "-Filter set" }
    if ($Quick) { $why = "-Quick (export once at the end: python tools/build.py --game catchNrun)" }
    Add-Result "web" "export Web preset" "SKIP" 0 $why
} else {
    if (Test-Path -LiteralPath $WebDir) { Remove-Item -LiteralPath $WebDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $WebDir | Out-Null
    $mode = "--export-release"
    if ($ExportDebug) { $mode = "--export-debug" }
    $t = Get-Date
    $export = Invoke-Godot -Arguments "$mode `"Web`" `"$WebDir\index.html`"" -LogName "web_export" -TimeoutSec 900
    $seconds = ((Get-Date) - $t).TotalSeconds
    $exportErrors = ($export.Output -split "`r?`n" | Where-Object { $_ -match "^ERROR|SCRIPT ERROR|Parse Error" } |
        Where-Object { $_ -notmatch "resources still in use at exit" })
    $html = Join-Path $WebDir "index.html"
    if ($export.TimedOut) {
        Add-Result "web" "export Web preset" "FAIL" $seconds "timed out"
    } elseif ($export.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $html)) {
        $detail = "exit code $($export.ExitCode); " + (($exportErrors | Select-Object -First 3) -join " | ")
        Add-Result "web" "export Web preset" "FAIL" $seconds $detail
    } elseif ($exportErrors.Count -gt 0) {
        Add-Result "web" "export Web preset" "FAIL" $seconds (($exportErrors | Select-Object -First 3) -join " | ")
    } else {
        $size = (Get-ChildItem -LiteralPath $WebDir | Measure-Object -Property Length -Sum).Sum
        Add-Result "web" "export Web preset" "PASS" $seconds ("{0:N1} MB in build/web" -f ($size / 1MB)) -Log $export.Log
    }

    if (Test-Path -LiteralPath $html) {
        if ($null -eq $python) {
            Add-Result "web" "serve + boot check" "SKIP" 0 "python not found on PATH"
        } else {
            $checkArgs = @((Join-Path $PSScriptRoot "test\web_export_check.py"), $WebDir)
            $label = "serve check"
            if ($Browser) {
                $checkArgs += @("--browser", "--screenshot", (Join-Path $ReportDir "web_boot.png"))
                $label = "serve + browser boot check"
            }
            $t = Get-Date
            $prev = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            $out = & $python @checkArgs 2>&1 | Out-String
            $code = $LASTEXITCODE
            $ErrorActionPreference = $prev
            [IO.File]::WriteAllText((Join-Path $LogDir "web_check.log"), $out)
            if ($code -eq 0) {
                Add-Result "web" $label "PASS" ((Get-Date) - $t).TotalSeconds -Log (Join-Path $LogDir "web_check.log")
            } else {
                $fails = ($out -split "`r?`n" | Where-Object { $_ -match "^FAIL  " } | Select-Object -First 4) -join " | "
                Add-Result "web" $label "FAIL" ((Get-Date) - $t).TotalSeconds $fails
            }
        }
    }
}

# Summary -----------------------------------------------------------------------------
$passed = @($script:Results | Where-Object { $_.Status -eq "PASS" }).Count
$failed = @($script:Results | Where-Object { $_.Status -eq "FAIL" })
$skipped = @($script:Results | Where-Object { $_.Status -eq "SKIP" }).Count
$total = [math]::Round(((Get-Date) - $RunStart).TotalSeconds)
$summaryPath = Join-Path $ReportDir "integration_summary.txt"
$script:Results | Format-Table -AutoSize -Wrap Step, Status, Seconds, Name, Detail | Out-String -Width 220 |
    Set-Content -LiteralPath $summaryPath -Encoding utf8

Write-Host ""
Write-Host "== summary ($total s): $passed passed, $($failed.Count) failed, $skipped skipped" -ForegroundColor Cyan
if ($failed.Count -gt 0) {
    foreach ($f in $failed) { Write-Host "  FAIL [$($f.Step)] $($f.Name)  - $($f.Detail)" -ForegroundColor Red }
    Write-Host "Logs: $LogDir"
    Write-Host "Summary: $summaryPath"
    Exit-Run 1
}
Write-Host "PASS: integration test" -ForegroundColor Green
Write-Host "Web build: $WebDir"
Exit-Run 0
