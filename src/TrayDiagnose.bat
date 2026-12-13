@echo off
title Pasfoto Werkplek - systeemvakdiagnose
echo Start test. Sluit een reeds actieve Werkplek Manager eerst via het systeemvak.
echo Als de test slaagt blijft dit venster open tot u de manager afsluit.
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0TrayHost.ps1"
echo.
echo Logbestand: %LOCALAPPDATA%\PasfotoWerkplek\Opstart.log
if exist "%LOCALAPPDATA%\PasfotoWerkplek\Opstart.log" powershell.exe -NoProfile -Command "Get-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek\Opstart.log') -Tail 25"
pause
