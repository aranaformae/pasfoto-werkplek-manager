# Store only a fixed reason code outside App. Key by path, not editable label.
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
