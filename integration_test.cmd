@echo off
rem CatchNRun integration test: every automated check + the Web export.
rem   integration_test.cmd                                  run everything
rem   integration_test.cmd -Godot "C:\...\Godot_console.exe" first run: remembers the path
rem   integration_test.cmd -Filter stats -SkipWeb           more options: scripts\integration_test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\integration_test.ps1" %*
exit /b %ERRORLEVEL%
