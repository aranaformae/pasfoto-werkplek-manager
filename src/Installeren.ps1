$ErrorActionPreference='Stop'
# Validate all scripts before modifying the installed application or scheduled tasks.
foreach($source in Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' -File){
 $tokens=$null;$errors=$null
 $null=[System.Management.Automation.Language.Parser]::ParseFile($source.FullName,[ref]$tokens,[ref]$errors)
 if($errors.Count){throw (($errors|ForEach-Object {'{0}:{1}: {2}' -f $source.Name,$_.Extent.StartLineNumber,$_.Message}) -join ' | ')}
}
Write-Host 'PowerShell-syntaxiscontrole geslaagd.' -ForegroundColor Green
$user=[System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$dest=Join-Path $base 'App'
if(Test-Path (Join-Path $base 'UpdateJournal.json')){throw 'Een eerdere update is nog niet hersteld. Meld opnieuw aan voordat u installeert.'}
foreach($name in 'Local\PasfotoWerkplek-v31-startup','Local\PasfotoWerkplek-v31-tray','Local\PasfotoWerkplek-settings','Local\PasfotoWerkplek-updater'){try{$m=[Threading.Mutex]::OpenExisting($name)}catch [Threading.WaitHandleCannotBeOpenedException]{continue};try{try{$ok=$m.WaitOne(0)}catch [Threading.AbandonedMutexException]{$ok=$true};if(!$ok){throw 'Sluit de Werkplek Manager en wacht tot de opstartprocedure klaar is voordat u installeert.'};$m.ReleaseMutex()}finally{$m.Dispose()}}
$keySource=Join-Path $PSScriptRoot 'UpdatePublicKey.xml';$keyDest=Join-Path $base 'UpdatePublicKey.xml'
if((Test-Path $keySource) -and (Get-FileHash -LiteralPath $keySource -Algorithm SHA256).Hash -ne 'dff5b64676381c574550a8044a82c1826aaacd435db7b8c145a5d4bbc1600b5a'){throw 'Onbekende publieke sleutel in installatiebron.'}
if((Test-Path $keySource) -and (Test-Path $keyDest) -and ((Get-FileHash $keySource).Hash -ne (Get-FileHash $keyDest).Hash)){throw 'De publieke sleutel verschilt van de eerder vertrouwde sleutel. Wijzig deze niet automatisch.'}
if((Test-Path $dest) -and !(Test-Path (Join-Path $dest 'version.json'))){$legacy=Join-Path $base ('Legacy-v3.1-'+(Get-Date -Format yyyyMMdd-HHmmss));Copy-Item -LiteralPath $dest -Destination $legacy -Recurse;Write-Host "Vorige installatie geback-upt naar $legacy"}
New-Item -ItemType Directory -Force -Path $dest|Out-Null
foreach($f in 'NetUse.ps1','Netwerkdiagnose.ps1','Logboek.ps1','Opstartprogramma.ps1','Planning.ps1','Startdiagnose.ps1','Achtergrond.ps1','Netwerk.ps1','Probe.ps1','Historie.ps1','Hardware.ps1','Configuratie.ps1','Dashboard.ps1','Mapcontrole.ps1','Mapregels.ps1','ManagerUI.ps1','Pasfoto.ps1','Pasfoto.xaml','Start.vbs','defaults.json','Beheer.ps1','Tray.ps1','TrayHost.ps1','Instellingen.ps1','StartTray.vbs','TrayDiagnose.bat','TaskHost.vbs','Updater.ps1','UpdateMenu.ps1','UpdateHost.vbs','Bootstrap.vbs','version.json','Installeren.ps1','Installeren.bat','ARSO-Beveiligd.reg','LEESMIJ.txt'){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $dest -Force}
if(!(Test-Path (Join-Path $dest 'config.json'))){Copy-Item (Join-Path $dest 'defaults.json') (Join-Path $dest 'config.json')}
Copy-Item (Join-Path $PSScriptRoot 'UpdateHost.vbs') (Join-Path $base 'UpdateHost.vbs') -Force
Copy-Item (Join-Path $PSScriptRoot 'Bootstrap.vbs') (Join-Path $base 'Bootstrap.vbs') -Force
Copy-Item (Join-Path $PSScriptRoot 'Updater.ps1') (Join-Path $base 'UpdateWorker.ps1') -Force
if((Test-Path $keySource) -and !(Test-Path $keyDest)){Copy-Item $keySource $keyDest}
$wscript=Join-Path $env:SystemRoot 'System32\wscript.exe'
$sid=[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$service=New-Object -ComObject 'Schedule.Service';$service.Connect();$folder=$service.GetFolder('\')
$existing=@{}
foreach($registered in $folder.GetTasks(1)){
 $existing[$registered.Name]=[bool]$registered.Enabled
}
foreach($mode in 'Startup','Unlock','Tray'){
 $taskName="PasfotoWerkplek-$mode-$sid"
 $task=$service.NewTask(0);$task.RegistrationInfo.Description="Werkplek Manager - $mode"
 $task.Principal.UserId=$sid;$task.Principal.LogonType=3;$task.Principal.RunLevel=0
 $task.Settings.Enabled=(!$existing.ContainsKey($taskName) -or $existing[$taskName]);$task.Settings.StartWhenAvailable=$true;$task.Settings.DisallowStartIfOnBatteries=$false;$task.Settings.StopIfGoingOnBatteries=$false;$task.Settings.ExecutionTimeLimit='PT0S';$task.Settings.MultipleInstances=2
 if($mode -in 'Startup','Tray'){$tr=$task.Triggers.Create(9);$tr.UserId=$sid;if($mode -eq 'Tray'){$tr.Delay='PT10S'}}
 if($mode -in 'Unlock','Tray'){$tr=$task.Triggers.Create(11);$tr.UserId=$sid;$tr.StateChange=8}
 if($mode -eq 'Tray'){$task.Settings.RestartCount=3;$task.Settings.RestartInterval='PT1M'}
 $act=$task.Actions.Create(0);$act.Path=$wscript;$act.Arguments='//B //NoLogo "'+(Join-Path $base 'Bootstrap.vbs')+'" '+$mode;$act.WorkingDirectory=$base
 $null=$folder.RegisterTaskDefinition("PasfotoWerkplek-$mode-$sid",$task,6,$sid,$null,3,$null)
}
$startup=[Environment]::GetFolderPath('Startup');Write-Host "Verwijder de oude PasfotoOpstarten-snelkoppeling uit: $startup" -ForegroundColor Yellow
Write-Host "Geinstalleerd voor $user. ARSO is afzonderlijk in te stellen."

if(!$folder.GetTask("PasfotoWerkplek-Tray-$sid").Enabled){Write-Host 'Automatische systeemvaktaak blijft uit. Gebruik StartTray.vbs in de App-map.';return}
try{$null=$folder.GetTask("PasfotoWerkplek-Tray-$sid").Run($null);Write-Host 'Systeemvaktaak gestart.'}catch{Write-Warning ('Systeemvak niet direct gestart: '+$_.Exception.Message);Write-Host 'Gebruik StartTray.vbs in de App-map.'}
