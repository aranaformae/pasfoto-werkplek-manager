param([ValidateSet('Auto','AutoStartup','Check','Apply','Rollback','Recover','History')][string]$Mode='Auto')
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$app=Join-Path $base 'App';$backups=Join-Path $base 'Backups'
$journal=Join-Path $base 'UpdateJournal.json';$pause=Join-Path $base 'UpdatePause.flag'
$state=Join-Path $base 'UpdateStatus.json';$ready=Join-Path $base 'TrayReady.json'
$blocked=Join-Path $base 'UpdateBlocked.json';$keyfile=Join-Path $base 'UpdatePublicKey.xml';$log=Join-Path $base 'Update.log';$history=Join-Path $base 'UpdateHistory.log'
$null=New-Item -ItemType Directory -Force $base,$backups
Set-Location $base
function Log([string]$message){Add-Content -LiteralPath $log -Value ('[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$message) -Encoding UTF8}
function SaveJson($path,$obj){$tmp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp';$obj|ConvertTo-Json -Depth 20|Set-Content -LiteralPath $tmp -Encoding UTF8;if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($tmp,$path)}}
function Status($kind,$message,$version='',$notes=''){SaveJson $state ([ordered]@{Status=$kind;Message=$message;Version=$version;Notes=$notes;Checked=(Get-Date).ToString('o')});Log $message}
function Notify($message){if($Mode -in 'Check','Apply','Rollback','History'){Add-Type -AssemblyName System.Windows.Forms;[void][Windows.Forms.MessageBox]::Show($message,'Pasfoto Werkplek - Updates')}}
function ParseVersion([string]$v){if($v -notmatch '^v?(\d+)\.(\d+)\.(\d+)(?:-beta\.(\d+))?$'){throw "Ongeldig versienummer: $v"};$beta=$Matches[4];[pscustomobject]@{Core=[version]::new([int]$Matches[1],[int]$Matches[2],[int]$Matches[3]);Rank=if($beta){[int]$beta}else{[int]::MaxValue};Text=$v.TrimStart('v')}}
function VersionOf($dir){$v=(Get-Content -LiteralPath (Join-Path $dir 'version.json') -Raw|ConvertFrom-Json).version;return (ParseVersion $v).Text}
function TryMutex($name,$ms=0){$m=[Threading.Mutex]::new($false,$name);try{$ok=$m.WaitOne($ms)}catch [Threading.AbandonedMutexException]{$ok=$true};if(!$ok){$m.Dispose();return $null};return $m}
function ReleaseMutex($m){if($m){$m.ReleaseMutex();$m.Dispose()}}
function LaunchTray { $hostFile=Join-Path $app 'TaskHost.vbs';Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+$hostFile+'" Tray') }
function PauseTray { Set-Content -LiteralPath $pause -Value $PID -Encoding ASCII; $m=TryMutex 'Local\PasfotoWerkplek-v31-tray' 20000;if(!$m){throw 'Systeemvak kon niet veilig worden gestopt; update uitgesteld.'};ReleaseMutex $m;Start-Sleep -Milliseconds 700 }
function ResumeTray {Remove-Item -LiteralPath $pause -Force -ErrorAction SilentlyContinue;Remove-Item -LiteralPath $ready -Force -ErrorAction SilentlyContinue;LaunchTray}
function WaitTray($version){$until=(Get-Date).AddSeconds(30);do{if(Test-Path -LiteralPath $ready){try{$r=Get-Content -LiteralPath $ready -Raw|ConvertFrom-Json;if($r.Version -eq $version -and (Get-Process -Id $r.Pid -ErrorAction SilentlyContinue)){Start-Sleep -Seconds 2;if(Get-Process -Id $r.Pid -ErrorAction SilentlyContinue){return $true}}}catch{}};Start-Sleep -Milliseconds 500}while((Get-Date) -lt $until);return $false}
function RestorePending {
 if(!(Test-Path -LiteralPath $journal)){Remove-Item -LiteralPath $pause -Force -ErrorAction SilentlyContinue;return}
 $j=Get-Content -LiteralPath $journal -Raw|ConvertFrom-Json
 if($j.BackupId -notmatch '^\d{8}-\d{6}-[a-f0-9]{8}$'){throw 'Ongeldig hersteljournaal; niets gewijzigd.'}
 $old=Join-Path $backups $j.BackupId
 if(Test-Path -LiteralPath $old){
  if($blocked -and $j.NewVersion){SaveJson $blocked @{Version=$j.NewVersion;Reason='Onderbroken update';Time=(Get-Date).ToString('o')}}
  if(Test-Path -LiteralPath $app){$failed=Join-Path $base ('Failed-'+[guid]::NewGuid().ToString('N'));[IO.Directory]::Move($app,$failed)}
  [IO.Directory]::Move($old,$app);Log 'Vorige installatie hersteld.'
 }elseif(!(Test-Path -LiteralPath $app)){throw 'App en backup ontbreken; handmatig herstel nodig.'}
 Remove-Item -LiteralPath $journal -Force;Remove-Item -LiteralPath $pause -Force -ErrorAction SilentlyContinue
}
function IdleSeconds {if(!('PWMIdle' -as [type])){Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class PWMIdle { [StructLayout(LayoutKind.Sequential)] struct Info { public uint cbSize; public uint dwTime; } [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Info i); public static double Seconds(){ Info i=new Info(); i.cbSize=(uint)Marshal.SizeOf(i); if(!GetLastInputInfo(ref i)) return 0; return unchecked((uint)Environment.TickCount-i.dwTime)/1000.0; } }
'@};return [PWMIdle]::Seconds()}
function MaintenanceAllowed($c){if(!$c.UpdateWindowStart -and !$c.UpdateWindowEnd){return $true};$s=[TimeSpan]::ParseExact($c.UpdateWindowStart,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture);$e=[TimeSpan]::ParseExact($c.UpdateWindowEnd,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture);$n=(Get-Date).TimeOfDay;if($s -eq $e){return $false};if($s -lt $e){return ($n -ge $s -and $n -lt $e)};return ($n -ge $s -or $n -lt $e)}
function LoadConfig { $d=Get-Content -LiteralPath (Join-Path $app 'defaults.json') -Raw|ConvertFrom-Json;$c=Get-Content -LiteralPath (Join-Path $app 'config.json') -Raw|ConvertFrom-Json;foreach($p in $d.PSObject.Properties){if(!$c.PSObject.Properties[$p.Name]){$c|Add-Member NoteProperty $p.Name $p.Value}};return $c }
function TestPackage($dir,$version){
 foreach($name in 'LEESMIJ.txt','Installeren.bat','ARSO-Beveiligd.reg','Pasfoto.ps1','Pasfoto.xaml','Tray.ps1','TrayHost.ps1','Beheer.ps1','Instellingen.ps1','TaskHost.vbs','Start.vbs','StartTray.vbs','TrayDiagnose.bat','Updater.ps1','defaults.json','version.json','Installeren.ps1','UpdateHost.vbs','Bootstrap.vbs','UpdateMenu.ps1'){if(!(Test-Path -LiteralPath (Join-Path $dir $name) -PathType Leaf)){throw "Bestand ontbreekt: $name"}}
 if((VersionOf $dir) -ne $version){throw 'Versie van pakket klopt niet.'}
 if((Get-Content (Join-Path $dir 'version.json') -Raw|ConvertFrom-Json).bootstrapProtocol -ne 1){throw 'Nieuwe bootstrap vereist handmatige installatie.'}
 foreach($f in Get-ChildItem -LiteralPath $dir -Filter '*.ps1' -File){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$t,[ref]$e);if($e.Count){throw "PowerShell-syntaxfout: $($f.Name): $($e[0].Message)"}}
 $null=Get-Content -LiteralPath (Join-Path $dir 'defaults.json') -Raw|ConvertFrom-Json
 Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
 [xml]$x=Get-Content -LiteralPath (Join-Path $dir 'Pasfoto.xaml') -Raw;$r=New-Object System.Xml.XmlNodeReader $x;try{$null=[Windows.Markup.XamlReader]::Load($r)}finally{$r.Dispose()}
}
function Download($url,$path){Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $path -TimeoutSec 60 -MaximumRedirection 5 -ErrorAction Stop}
function GetRelease($c,$current){
 $repo=[string]$c.UpdateRepo;if($repo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' -or $repo -match '\.\.') {throw 'Ongeldige GitHub-repository.'}
 $all=Invoke-RestMethod -Uri ('https://api.github.com/repos/'+$repo+'/releases?per_page=100') -Headers @{'User-Agent'='PasfotoWerkplek';Accept='application/vnd.github+json'} -TimeoutSec 20
 $list=@(foreach($r in $all){if($r.draft -or ($c.UpdateChannel -eq 'stable' -and $r.prerelease)){continue};try{$v=ParseVersion $r.tag_name;if($c.UpdateChannel -eq 'stable' -and $v.Rank -ne [int]::MaxValue){continue};if(($v.Core -gt $current.Core) -or ($v.Core -eq $current.Core -and $v.Rank -gt $current.Rank)){[pscustomobject]@{Release=$r;Core=$v.Core;Rank=$v.Rank;Version=$v.Text}}}catch{}})
 return ($list|Sort-Object -Property Core,Rank -Descending|Select-Object -First 1)
}
function StageRelease($c,$release,$dir){
 if(!(Test-Path -LiteralPath $keyfile -PathType Leaf)){throw 'Geen vertrouwde publieke releasesleutel geïnstalleerd.'}
 $tag='v'+$release.Version;if($release.Release.tag_name -cne $tag){throw 'Onverwachte releasetag.'}
 $url='https://github.com/'+$c.UpdateRepo+'/releases/download/'+$tag+'/'
 $zipName='PasfotoWerkplek-'+$release.Version+'.zip'
 foreach($name in @('manifest.json','manifest.sig',$zipName)){if(@($release.Release.assets|Where-Object name -ceq $name).Count -ne 1){throw "Releasebestand ontbreekt: $name"}}
 $mf=Join-Path $dir 'manifest.json';$sig=Join-Path $dir 'manifest.sig';$zip=Join-Path $dir $zipName
 Download ($url+'manifest.json') $mf;Download ($url+'manifest.sig') $sig
 if((Get-Item $mf).Length -gt 65536 -or (Get-Item $sig).Length -gt 8192){throw 'Manifest te groot.'}
 $rsa=[Security.Cryptography.RSACryptoServiceProvider]::new([Security.Cryptography.CspParameters]::new(24));try{$rsa.PersistKeyInCsp=$false;$rsa.FromXmlString((Get-Content -LiteralPath $keyfile -Raw));if($rsa.KeySize -lt 2048 -or !$rsa.PublicOnly -or !$rsa.VerifyData([IO.File]::ReadAllBytes($mf),'SHA256',[IO.File]::ReadAllBytes($sig))){throw 'Digitale handtekening ongeldig.'}}finally{$rsa.Dispose()}
 $m=Get-Content -LiteralPath $mf -Raw|ConvertFrom-Json
 if($m.schema -ne 1 -or $m.repository -cne $c.UpdateRepo -or $m.version -cne $release.Version -or $m.file -cne $zipName -or $m.sha256 -notmatch '^[A-Fa-f0-9]{64}$' -or $m.bytes -le 0 -or $m.bytes -gt 50MB){throw 'Ondertekend manifest ongeldig.'}
 $asset=$release.Release.assets|Where-Object name -ceq $zipName
 if($asset.size -ne $m.bytes){throw 'Downloadgrootte komt niet overeen.'}
 Download ($url+$zipName) $zip
 if((Get-Item $zip).Length -ne $m.bytes -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $m.sha256){throw 'SHA256-controle mislukt.'}
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $out=Join-Path $dir 'NewApp';$null=New-Item -ItemType Directory $out
 $archive=[IO.Compression.ZipFile]::OpenRead($zip);try{$total=0;foreach($entry in $archive.Entries){$total+=$entry.Length;if($total -gt 100MB -or $entry.FullName -notmatch '^[A-Za-z0-9_.-]+$' -or $entry.FullName -in '.','..' -or $entry.FullName -match '^(config\.json|config\.json\.bak|UpdatePublicKey\.xml|release-private.*)$'){throw 'Onveilig of onverwacht ZIP-bestand.'};[IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $out $entry.FullName),$false)}}finally{$archive.Dispose()}
 TestPackage $out $release.Version;return $out
}
function ApplyStage($stage,$version,$c){
 $startLock=$null;$settingsLock=$null;$paused=$false
 try{
  if(!$c.TrayEnabled){throw 'Systeemvak moet actief zijn voor betrouwbare updatecontrole.'}
  $startLock=TryMutex 'Local\PasfotoWerkplek-v31-startup';if(!$startLock){throw 'Opstartprocedure actief; update uitgesteld.'}
  $settingsLock=TryMutex 'Local\PasfotoWerkplek-settings';if(!$settingsLock){throw 'Instellingenvenster geopend; update uitgesteld.'}
  $latest=LoadConfig
  foreach($field in 'UpdateRepo','UpdateChannel','UpdateMode','UpdateIdleMinutes','UpdateWindowStart','UpdateWindowEnd','TrayEnabled'){
   if($latest.$field -cne $c.$field){throw 'Update-instellingen gewijzigd. Controleer opnieuw.'}
  }
  if($Mode -in 'Auto','AutoStartup' -and $c.UpdateMode -eq 'idle' -and ((IdleSeconds) -lt ([int]$c.UpdateIdleMinutes*60) -or !(MaintenanceAllowed $c))){throw 'Werkplek niet meer inactief; update uitgesteld.'}
  $paused=$true;PauseTray
  # Copy the latest local settings after preventing concurrent changes.
  Copy-Item -LiteralPath (Join-Path $app 'config.json') -Destination (Join-Path $stage 'config.json') -Force
  # Preserve an explicitly configured local logo stored under App.
  $localConfig=Get-Content (Join-Path $stage 'config.json') -Raw|ConvertFrom-Json
  if($localConfig.LogoPath -and (Test-Path -LiteralPath $localConfig.LogoPath -PathType Leaf)){
   $lp=[IO.Path]::GetFullPath([string]$localConfig.LogoPath);$prefix=$app.TrimEnd('\')+'\'
   if($lp.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetExtension($lp) -in '.png','.jpg','.jpeg'){
    $destLogo=Join-Path $stage ($lp.Substring($prefix.Length));if((Test-Path -LiteralPath $destLogo) -and $Mode -ne 'Rollback'){throw 'Logo conflicteert met releasebestand.'};$null=New-Item -ItemType Directory -Force (Split-Path -Parent $destLogo);Copy-Item -LiteralPath $lp -Destination $destLogo -Force
   }
  }
  if($Mode -eq 'Rollback'){$saved=Get-Content (Join-Path $stage 'config.json') -Raw|ConvertFrom-Json;if($saved.PSObject.Properties['UpdateMode']){$saved.UpdateMode='manual'}else{$saved|Add-Member NoteProperty UpdateMode 'manual'};SaveJson (Join-Path $stage 'config.json') $saved}
  $oldVersion=VersionOf $app;$id=(Get-Date -Format yyyyMMdd-HHmmss)+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
  SaveJson $journal @{BackupId=$id;OldVersion=$oldVersion;NewVersion=$version}
  [IO.Directory]::Move($app,(Join-Path $backups $id));[IO.Directory]::Move($stage,$app)
  ResumeTray;$paused=$false
  if(!(WaitTray $version)){throw 'Nieuw systeemvak heeft de start niet bevestigd.'}
  Remove-Item -LiteralPath $journal -Force
  Add-Content -LiteralPath $history -Value ('[{0}] {1} -> {2}: OK' -f (Get-Date -Format s),$oldVersion,$version) -Encoding UTF8
  $keep=[Math]::Max(1,[Math]::Min(10,[int]$c.UpdateKeepBackups));Get-ChildItem -LiteralPath $backups -Directory|Where-Object Name -Match '^\d{8}-\d{6}-[a-f0-9]{8}$'|Sort-Object Name -Descending|Select-Object -Skip $keep|Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  Status 'Installed' "Update $version geïnstalleerd; systeemvak gestart." $version
 }catch{
  $message=$_.Exception.Message
  if(Test-Path -LiteralPath $journal){try{SaveJson $blocked @{Version=$version;Reason=$message;Time=(Get-Date).ToString('o')};if(!$paused){PauseTray};RestorePending;ResumeTray;$paused=$false;Add-Content -LiteralPath $history -Value ('[{0}] Rollback: {1}' -f (Get-Date -Format s),$message) -Encoding UTF8}catch{Log "Herstel uitgesteld tot volgende aanmelding: $_";throw}}
  elseif($paused){ResumeTray;$paused=$false}
  throw $message
 }finally{ReleaseMutex $settingsLock;ReleaseMutex $startLock}
}
$lock=TryMutex 'Local\PasfotoWerkplek-updater';if(!$lock){if($Mode -eq 'Recover'){exit 10};Notify 'Updatecontrole is al actief.';exit 0}
$work=$null;$code=0
try{
 if($Mode -eq 'Recover'){RestorePending;return}
 if(Test-Path -LiteralPath $journal){throw 'Onvolledige update; meld opnieuw aan voor herstel.'}
 if($Mode -eq 'History'){if(Test-Path -LiteralPath $history){Start-Process notepad.exe -ArgumentList ('"'+$history+'"')}else{Notify 'Nog geen updategeschiedenis.'};return}
 $c=LoadConfig;$current=ParseVersion (VersionOf $app)
 if($Mode -in 'Auto','AutoStartup' -and $c.UpdateMode -eq 'manual'){return}
 if($Mode -eq 'Rollback'){
  $previous=Get-ChildItem -LiteralPath $backups -Directory|Where-Object { $_.Name -match '^\d{8}-\d{6}-[a-f0-9]{8}$' -and (Test-Path (Join-Path $_.FullName 'version.json')) }|Sort-Object Name -Descending|Select-Object -First 1
  if(!$previous){Notify 'Geen vorige versie beschikbaar.';return}
  $v=VersionOf $previous.FullName;Add-Type -AssemblyName System.Windows.Forms;if([Windows.Forms.MessageBox]::Show("Terug naar $v? Pasfotoprogramma's blijven open.",'Rollback','YesNo','Warning') -ne 'Yes'){return}
  $work=Join-Path $base ('Update-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory $work;$stage=Join-Path $work 'NewApp';Copy-Item -LiteralPath $previous.FullName -Destination $stage -Recurse;TestPackage $stage $v;ApplyStage $stage $v $c;Notify "Hersteld naar $v.";return
 }
 if(!(Test-Path -LiteralPath $keyfile)){Status 'Unconfigured' 'Updates niet geactiveerd: vertrouwde publieke releasesleutel ontbreekt.';Notify 'Installeer eerst de vertrouwde publieke releasesleutel. Er wordt niets gedownload of uitgevoerd.';return}
 [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
 $release=GetRelease $c $current
 if(!$release){Status 'Current' "Geen nieuwere $($c.UpdateChannel)-release gevonden." $current.Text;Notify "Geen nieuwere release gevonden ($($current.Text)).";return}
 $notes=[string]$release.Release.body;Status 'Available' "Versie $($release.Version) beschikbaar." $release.Version $notes
 if($Mode -eq 'Check'){Notify ("Versie $($release.Version) beschikbaar.`r`n`r`n"+$notes.Substring(0,[Math]::Min(2000,$notes.Length)));return}
 if($Mode -in 'Auto','AutoStartup'){
  if(Test-Path -LiteralPath $blocked){try{$failed=Get-Content -LiteralPath $blocked -Raw|ConvertFrom-Json;if($failed.Version -eq $release.Version){Status 'Blocked' "Versie $($release.Version) eerder teruggedraaid; alleen handmatig opnieuw proberen." $release.Version;return}}catch{Log 'Blokkeerbestand niet leesbaar'}}
  if($c.UpdateMode -eq 'notify'){return}
  if($c.UpdateMode -eq 'idle' -and ((IdleSeconds) -lt ([int]$c.UpdateIdleMinutes*60) -or !(MaintenanceAllowed $c))){return}
  if($c.UpdateMode -notin 'idle','startup' -or ($c.UpdateMode -eq 'startup' -and $Mode -ne 'AutoStartup')){return}
 }else{Add-Type -AssemblyName System.Windows.Forms;if([Windows.Forms.MessageBox]::Show("Update $($release.Version) installeren? Pasfotoprogramma's blijven open.",'Update','YesNo','Question') -ne 'Yes'){return}}
 $work=Join-Path $base ('Update-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory $work
 $stage=StageRelease $c $release $work;ApplyStage $stage $release.Version $c;Notify 'Update geïnstalleerd.'
}catch{$msg=$_.Exception.Message;try{Status 'Error' $msg}catch{};Notify $msg;$code=1}finally{if($work -and (Test-Path -LiteralPath $work)){Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue};ReleaseMutex $lock}
exit $code
