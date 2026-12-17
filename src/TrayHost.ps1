param([ValidateSet('Tray','Settings','Updates','Network','Folders','Cleanup')][string]$Mode='Tray')
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$log=Join-Path $base 'Opstart.log'
. (Join-Path $PSScriptRoot 'Logboek.ps1')
function HostLog($message,$severity='INFO'){Write-WorkLog ($Mode+'Host') $message $severity}
try{
 [void][IO.Directory]::CreateDirectory($base)
 . (Join-Path $PSScriptRoot 'Configuratie.ps1')
 if($Mode -ne 'Cleanup'){HostLog "Start v$(Get-ManagerVersion -Technical); PID=$PID; sessie=$((Get-Process -Id $PID).SessionId)"}
 $target=if($Mode -eq 'Tray'){'Tray.ps1'}elseif($Mode -eq 'Network'){'NetUse.ps1'}elseif($Mode -eq 'Updates'){'UpdateMenu.ps1'}elseif($Mode -in 'Folders','Cleanup'){'Mapcontrole.ps1'}else{'Instellingen.ps1'}
 $settingsLock=$null
 if($Mode -ne 'Tray'){ $settingsLock=[Threading.Mutex]::new($false,'Local\PasfotoWerkplek-settings');try{$settingsOwned=$settingsLock.WaitOne(0)}catch [Threading.AbandonedMutexException]{$settingsOwned=$true};if(!$settingsOwned){$settingsLock.Dispose();exit 0} }
 foreach($name in @($target,'Beheer.ps1')){
  $file=Join-Path $PSScriptRoot $name
  $tokens=$null;$errors=$null
  $null=[System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
  if($errors.Count){throw (($errors|ForEach-Object {'{0}:{1}: {2}' -f $name,$_.Extent.StartLineNumber,$_.Message}) -join ' | ')}
 }
 try{
  if($Mode -eq 'Cleanup'){& (Join-Path $PSScriptRoot $target) -Automatic}
  else{& (Join-Path $PSScriptRoot $target)}
 }finally{if($settingsLock){$settingsLock.ReleaseMutex();$settingsLock.Dispose()}}
 if($Mode -ne 'Cleanup'){HostLog 'Normaal beeindigd.'}
 exit 0
}catch{
 if($Mode -in 'Cleanup','Folders'){
  HostLog 'Mapcontrole mislukt. Controleer de instellingen en mapregels.' 'FOUT'
  if($Mode -eq 'Folders'){Add-Type -AssemblyName System.Windows.Forms;[void][Windows.Forms.MessageBox]::Show('Controleer de lokale mapregels.','Mapcontrole')}
  exit 1
 }
 $location=$_.InvocationInfo
 $scriptFile=[IO.Path]::GetFileName([string]$location.ScriptName)
 $message='Onderdeel kon niet starten. Controleer de instellingen of voer TrayDiagnose.bat uit.'
 if($scriptFile -match '^[A-Za-z]+[.]ps1$'){$message+=" ($scriptFile, regel $($location.ScriptLineNumber))"}
 HostLog "FATAAL: $message" 'FOUT'
 [Console]::Error.WriteLine($message)
 if($Mode -ne 'Tray'){try{Add-Type -AssemblyName System.Windows.Forms;[void][System.Windows.Forms.MessageBox]::Show($message,'Werkplek Manager - Instellingen')}catch{HostLog 'Foutvenster niet beschikbaar. Controleer Opstart.log.' 'FOUT'}}
 exit 1
}
