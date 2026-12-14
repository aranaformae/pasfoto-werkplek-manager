param([ValidateSet('Tray','Settings','Updates','Folders','Cleanup')][string]$Mode='Tray')
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$log=Join-Path $base 'Opstart.log'
function HostLog([string]$Message){
 try{New-Item -ItemType Directory -Path $base -Force|Out-Null;Add-Content -LiteralPath $log -Value ('[{0}] [{1}Host] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Mode,$Message)}catch{Write-Warning $_.Exception.Message}
}
try{
 . (Join-Path $PSScriptRoot 'Configuratie.ps1')
 if($Mode -ne 'Cleanup'){HostLog "Start v$(Get-ManagerVersion -Technical); PID=$PID; sessie=$((Get-Process -Id $PID).SessionId)"}
 $target=if($Mode -eq 'Tray'){'Tray.ps1'}elseif($Mode -eq 'Updates'){'UpdateMenu.ps1'}elseif($Mode -in 'Folders','Cleanup'){'Mapcontrole.ps1'}else{'Instellingen.ps1'}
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
  HostLog 'Mapcontrole mislukt. Controleer de lokale mapregels.'
  if($Mode -eq 'Folders'){Add-Type -AssemblyName System.Windows.Forms;[void][Windows.Forms.MessageBox]::Show('Controleer de lokale mapregels.','Mapcontrole')}
  exit 1
 }
 $message='{0} | {1}' -f $_.Exception.Message,$_.ScriptStackTrace
 HostLog "FATAAL: $message"
 [Console]::Error.WriteLine($message)
 if($Mode -ne 'Tray'){try{Add-Type -AssemblyName System.Windows.Forms;[void][System.Windows.Forms.MessageBox]::Show($message,'Werkplek Manager - Instellingen')}catch{}}
 exit 1
}
