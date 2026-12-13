# Runs only on a fresh hosted machine. Synthetic previous version, real public assets.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
if(Test-Path $base){throw 'Existing installation'}
$root=Split-Path $PSScriptRoot -Parent
$src=Join-Path $root 'src'
$version=(Get-Content "$src\version.json" -Raw|ConvertFrom-Json).version
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $app -Force
$c=Get-Content "$src\defaults.json" -Raw|ConvertFrom-Json
$c.UpdateMode='manual'
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
Copy-Item "$root\release-public-key.xml" "$src\UpdatePublicKey.xml"
& "$src\Installeren.ps1"
Start-Sleep -Seconds 8
$old=(Get-Content "$base\TrayReady.json" -Raw|ConvertFrom-Json).Pid
'{"version":"3.2.0-beta.1","bootstrapProtocol":1}'|Set-Content "$app\version.json"
$c.UpdateMode='startup'
$c.UpdateChannel='beta'
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
$hash=(Get-FileHash "$app\config.json").Hash
try{
 & cscript.exe //NoLogo "$base\UpdateHost.vbs" AutoStartup
 if($LASTEXITCODE){throw 'Worker failed'}
 $status=Get-Content "$base\UpdateStatus.json" -Raw|ConvertFrom-Json
 $tray=Get-Content "$base\TrayReady.json" -Raw|ConvertFrom-Json
 if($status.Status -ne 'Installed' -or $status.Version -ne $version -or $tray.Version -ne $version -or $old -eq $tray.Pid){throw 'Live update failed'}
 $null=Get-Process -Id $tray.Pid
 if((Get-FileHash "$app\config.json").Hash -ne $hash -or (Test-Path "$base\UpdateJournal.json") -or !(Get-ChildItem "$base\Backups" -Directory)){throw 'Backup/config failed'}
 Write-Host "Published release $version installed from synthetic baseline, live PID $($tray.Pid)"
}finally{
 Set-Content "$base\UpdatePause.flag" $PID
 Get-Content "$base\Update.log" -ErrorAction SilentlyContinue
}
