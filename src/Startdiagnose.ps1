# Store only a fixed reason code outside App. Key by path, not editable label.
function Get-WorkProcess([string]$path,[switch]$VerifiedOnly,[switch]$RequireAccess){
 if(!$path){return}
 $expected=[IO.Path]::GetFullPath($path)
 $name=[IO.Path]::GetFileNameWithoutExtension($expected)
 $sessionId=[Diagnostics.Process]::GetCurrentProcess().SessionId
 # Literal process names, including square brackets. Never control an unverified window.
 foreach($candidate in [Diagnostics.Process]::GetProcessesByName($name)){
  try{if($candidate.SessionId -ne $sessionId){continue}}catch{continue}
  try{$actual=$candidate.MainModule.FileName}catch{$actual=$null}
  if(!$actual){
   if($RequireAccess){throw 'Programmapad niet te controleren. Herstart het programma handmatig.'}
   # Avoid a duplicate launch when Windows restricts access to an elevated process.
   if(!$VerifiedOnly){$candidate}
  }elseif([string]::Equals($actual,$expected,[StringComparison]::OrdinalIgnoreCase)){$candidate}
 }
}
# Never infer a trusted Windows shell from a name alone. Only deferral may use a name.
function Get-DesktopRole($process,[int]$session){
 if(!$process -or $process.SessionId -ne $session){return 'Unavailable'}
 if($process.ProcessName -in 'LockApp','LogonUI'){return 'Locked'}
 switch($process.ProcessName){
  'explorer' {$role='Explorer';$relative='explorer.exe'}
  'ShellExperienceHost' {$role='ShellExperienceHost';$relative='SystemApps\ShellExperienceHost_cw5n1h2txyewy\ShellExperienceHost.exe'}
  default {return 'Other'}
 }
 $expected=Join-Path ([Environment]::GetFolderPath('Windows')) $relative
 if([string]::Equals($process.MainModule.FileName,$expected,[StringComparison]::OrdinalIgnoreCase)){return $role}
 return 'Unavailable'
}
# Require the same main window at every sample, including after a splash screen closes.
function Test-StableForeground([IntPtr]$expected,[scriptblock]$sample,[int]$intervals=10){
 if($expected -eq [IntPtr]::Zero){return $false}
 for($i=0;$i -le $intervals;$i++){
  if($i){Start-Sleep -Milliseconds 200}
  if((& $sample) -ne $expected){return $false}
 }
 return $true
}
function Get-LaunchFile([string]$path){
 $sha=[Security.Cryptography.SHA256]::Create()
 try{$id=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($path.ToUpperInvariant()))).Replace('-','')}
 finally{$sha.Dispose()}
 return Join-Path $env:LOCALAPPDATA "PasfotoWerkplek\Startstatus\$id.txt"
}
function Get-LaunchCode($exception){
 for($e=$exception;$e;$e=$e.InnerException){
  if($e.NativeErrorCode -in 4551,1260 -or $e.Message -match 'geblokkeerd door een beleid voor toepassingsbeheer|beleid voor toepassingsbeheer.*geblokkeerd|application control policy has blocked|blocked by (an )?application control policy|blocked by group policy'){return 'Policy'}
  if($e.NativeErrorCode -in 225,226){return 'Security'}
  if($e.NativeErrorCode -eq 577){return 'Signature'}
  if($e.NativeErrorCode -eq 5 -or $e -is [UnauthorizedAccessException]){return 'Denied'}
  if($e.NativeErrorCode -in 2,3){return 'Missing'}
 }
 return 'Failed'
}
function Get-LaunchText($code){
 switch($code){
  'Policy' {'Geblokkeerd door Windows-toepassingsbeleid'}
  'Security' {'Geblokkeerd door Windows-beveiliging'}
  'Signature' {'Windows kan de digitale handtekening niet verifiëren'}
  'Denied' {'Toegang geweigerd. Controleer de rechten'}
  'Missing' {'Programmabestand ontbreekt of is niet bereikbaar'}
  'Failed' {'Start mislukt. Controleer het programma en het ingestelde pad'}
  default {'Niet actief'}
 }
}
function Read-LaunchCode($path){
 $file=Get-LaunchFile $path
 if([IO.File]::Exists($file)){try{return [IO.File]::ReadAllText($file)}catch{Write-Verbose 'Startstatus niet leesbaar'}}
}
function Set-LaunchCode($path,$code){
 $file=Get-LaunchFile $path
 try{
  if(!$code){if([IO.File]::Exists($file)){[IO.File]::Delete($file)};return}
  [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
  [IO.File]::WriteAllText($file,$code)
 }catch{Log 'Startstatus kon niet worden opgeslagen.'}
}
function Test-LaunchBlocked($path){
 return (Read-LaunchCode $path) -in 'Policy','Security','Signature'
}
function Start-WorkProgram($path,[switch]$Manual){
 if(!$Manual -and (Test-LaunchBlocked $path)){throw (Get-LaunchText (Read-LaunchCode $path))}
 try{
  Start-Process -FilePath $path -WorkingDirectory (Split-Path -Parent $path) -ErrorAction Stop
 }catch{
  $reason=Get-LaunchCode $_.Exception
  Set-LaunchCode $path $reason
  throw (Get-LaunchText $reason)
 }
 Set-LaunchCode $path $null
}

# Only read local status. No policy changes, file submissions or Defender settings.
function Get-ProtectionRows([bool]$IncludeSmartAppControl=$true) {
 try{$status=Get-MpComputerStatus -ErrorAction Stop -WarningAction SilentlyContinue}
 catch{$status=$null}
 $level=-1
 $text='Status niet beschikbaar'
 if($status.AMRunningMode -match 'Passive'){
  $text='Passieve modus'
 }elseif($status.AntivirusEnabled -eq $false){
  $level=1;$text='Antivirus uitgeschakeld'
 }elseif($status.RealTimeProtectionEnabled -eq $false){
  $level=1;$text='Realtimebeveiliging uitgeschakeld'
 }elseif($status.AntivirusEnabled -and $status.RealTimeProtectionEnabled){
  $level=0;$text='Realtimebeveiliging actief'
 }
 [pscustomobject]@{Key='Defender';Label='Microsoft Defender';Value=$text;Level=$level}
 $level=-1
 $text=switch([string]$status.SmartAppControlState){
  'On' {$level=0;'Ingeschakeld'}
  'Off' {$level=1;'Uitgeschakeld'}
  'Eval' {'Evaluatiemodus'}
  'Evaluation' {'Evaluatiemodus'}
  default {'Status niet beschikbaar'}
 }
 if(!$IncludeSmartAppControl){
  $level=-1
  $text+=' · telt niet mee'
 }
 [pscustomobject]@{Key='SmartAppControl';Label='Smart App Control';Value=$text;Level=$level;InformationOnly=(!$IncludeSmartAppControl)}
}
