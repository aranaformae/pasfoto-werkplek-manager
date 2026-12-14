# Disposable hosted runner only. Both releases come from the public repository.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
if(Test-Path $base){throw 'Existing installation'}
$root=Split-Path $PSScriptRoot -Parent
$version=(Get-Content "$root\src\version.json" -Raw|ConvertFrom-Json).version
$previous='3.2.0-beta.10'
$zip=Join-Path $env:RUNNER_TEMP 'previous.zip'
$src=Join-Path $env:RUNNER_TEMP 'previous'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/aranaformae/pasfoto-werkplek-manager/releases/download/v$previous/PasfotoWerkplek-$previous.zip" -OutFile $zip -TimeoutSec 60
if((Get-FileHash $zip).Hash -ne '86c9c1934bd8a7c3079ce6664e1e4e2b8ae4a8b8f72bc84610bfe55732b0e0ed'){throw 'Previous release mismatch'}
Expand-Archive -LiteralPath $zip -DestinationPath $src
Copy-Item "$root\release-public-key.xml" "$src\UpdatePublicKey.xml"
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $app -Force
$c=Get-Content "$src\defaults.json" -Raw|ConvertFrom-Json
$c.UpdateMode='startup'
$c.UpdateChannel=if($version -match '-beta[.]'){'beta'}else{'stable'}
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
$hash=(Get-FileHash "$app\config.json").Hash
try{
 & "$src\Installeren.ps1"
 $until=(Get-Date).AddSeconds(150)
 $old=$null
 do{
  Start-Sleep -Milliseconds 500
  try{$tray=Get-Content "$base\TrayReady.json" -Raw|ConvertFrom-Json}catch{continue}
  if($tray.Version -eq $previous){$old=$tray.Pid}
  if(Test-Path "$base\UpdateHistory.log"){
   $history=Get-Content "$base\UpdateHistory.log" -Raw
   if($history.Contains("$previous -> ${version}: OK") -and $tray.Version -eq $version){break}
  }
 }while((Get-Date) -lt $until)
 if(!$old -or $old -eq $tray.Pid -or $tray.Version -ne $version -or !$history -or !$history.Contains("$previous -> ${version}: OK")){throw 'Automatic update failed'}
 $null=Get-Process -Id $tray.Pid
 $backup=Get-ChildItem "$base\Backups" -Directory|Select-Object -First 1
 if(!$backup -or (Get-Content "$($backup.FullName)\version.json" -Raw|ConvertFrom-Json).version -ne $previous){throw 'Wrong backup'}
 if((Get-Content "$app\version.json" -Raw|ConvertFrom-Json).version -ne $version -or (Get-FileHash "$app\config.json").Hash -ne $hash -or (Test-Path "$base\UpdateJournal.json")){throw 'Version/config/journal failed'}
 Write-Host "Automatic update $previous -> $version OK. Tray PID $old -> $($tray.Pid). Backup and config verified."
}finally{
 Set-Content "$base\UpdatePause.flag" $PID
 Get-Content "$base\Update.log" -ErrorAction SilentlyContinue
}
