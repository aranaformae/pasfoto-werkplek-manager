function MergeConfig($old){
 $defaults=Get-Content (Join-Path $PSScriptRoot 'defaults.json') -Raw | ConvertFrom-Json
 # Retain the previous fallbacks for older photo installations with incomplete settings.
 if('digiCamControl' -in @($old.Apps.Name)){$defaults.CameraApp='digiCamControl';$defaults.DonationEnabled=$true}
 if('ID Photos Pro 8' -in @($old.Apps.Name)){$defaults.FocusApp='ID Photos Pro 8'}
 foreach($prop in $defaults.PSObject.Properties){if(!$old.PSObject.Properties[$prop.Name]){$old | Add-Member NoteProperty $prop.Name $prop.Value}}
 foreach($a in $old.Apps){if(!$a.PSObject.Properties['Enabled']){$a|Add-Member NoteProperty Enabled $true};if(!$a.PSObject.Properties['Dependencies']){$a|Add-Member NoteProperty Dependencies @()}}
 return $old
}
function RotateLogs {try {if((Test-Path $log) -and (Get-Item $log).Length -gt 2MB){Move-Item $log (Join-Path $base ('Opstart-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.log')) -Force};Get-ChildItem $base -Filter 'Opstart-*.log' | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$c.LogDays) | Remove-Item -Force}catch{}}
function DependenciesReady($app){foreach($dep in @($app.Dependencies)){if(!$dep){continue};$other=$c.Apps|Where-Object Name -eq $dep|Select-Object -First 1;if(!$other -or @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($other.Path)) -ErrorAction SilentlyContinue|Where-Object SessionId -eq (Get-Process -Id $PID).SessionId).Count -eq 0){return $false}};return $true}
. (Join-Path $PSScriptRoot 'Netwerk.ps1')
. (Join-Path $PSScriptRoot 'Startdiagnose.ps1')
function Get-HealthTip($summary){
 # Windows PowerShell 5.1 NotifyIcon.Text accepts at most 63 characters.
 return ("Software {0} | USB {1}{5}Printer {2} | NAS {3}{5}Schijf {4}" -f $summary.Apps,$summary.USB,$summary.Print,$summary.NAS,$summary.Disk,[Environment]::NewLine)
}
. (Join-Path $PSScriptRoot 'Hardware.ps1')
. (Join-Path $PSScriptRoot 'Historie.ps1')
. (Join-Path $PSScriptRoot 'Achtergrond.ps1')
function CheckHealth([switch]$Basic,[hashtable]$Summary=@{},[switch]$WithoutNetwork){
 $Summary.Programs=@{}
 $Summary.Space=@()
 $Summary.Critical=$false
 $Summary.Apps='Uit'
 $Summary.USB='Uit'
 $Summary.Print='Uit'
 $Summary.NAS='Uit'
 $Summary.Disk='?'
 foreach($d in [IO.DriveInfo]::GetDrives()){
  if($d.DriveType -ne 'Fixed' -or !$d.IsReady){continue}
  $gb=$d.AvailableFreeSpace/1GB
  $pct=100*$d.AvailableFreeSpace/$d.TotalSize
  $Summary.Space+=('{0} {1:N1} GB vrij' -f $d.Name,$gb)
  if($gb -lt $c.CriticalGB){$Summary.Critical=$true}
  $prefix=if($gb -lt $c.LowGB -or $pct -lt $c.LowPercent){$Summary.Disk='Fout';'WAARSCHUWING'}else{'OK'}
  if($Summary.Disk -eq '?'){$Summary.Disk='OK'}
  '{0}: {1} {2:N1} GB vrij ({3:N0}%)' -f $prefix,$d.Name,$gb,$pct
 }
 $Summary.Devices=@(Get-DeviceRows $c -Basic:$Basic)
 if(!@($Summary.Devices|Where-Object Kind -eq 'USB').Count){'INFO: camera nog niet geconfigureerd'}
 foreach($device in $Summary.Devices){
  $kind=if($device.Kind -eq 'Queue'){'Print'}else{$device.Kind}
  if($device.Level -gt 0){$Summary[$kind]='Fout'}
  elseif($device.Level -lt 0 -and $Summary[$kind] -ne 'Fout'){$Summary[$kind]='?'}
  elseif($Summary[$kind] -eq 'Uit'){$Summary[$kind]='OK'}
  $prefix=if($device.Level -gt 0){'WAARSCHUWING'}elseif($device.Level -lt 0){'INFO'}else{'OK'}
  $identity=if($kind -eq 'USB'){' · '+$c.CameraPatterns[$device.Number-1]}else{''}
  "${prefix}: $($device.Label) · $($device.Value)$identity"
 }
 if(!$WithoutNetwork){Get-ShareHealth $Summary}
 if($Basic){return}
 $Summary.Protection=@(Get-ProtectionRows)
 foreach($row in $Summary.Protection){
  $prefix=if($row.Level -gt 0){'WAARSCHUWING'}else{'INFO'}
  "${prefix}: $($row.Label) · $($row.Value)"
 }
 try{$os=Get-CimInstance Win32_OperatingSystem;$cpu=(Get-CimInstance Win32_Processor|Measure-Object LoadPercentage -Average).Average;$ram=100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize);$Summary.Load=($cpu -ge 95 -or $ram -ge 90);$prefix=if($Summary.Load){'WAARSCHUWING'}else{'INFO'};'{0}: CPU {1:N0}% / RAM {2:N0}%' -f $prefix,$cpu,$ram}catch{'INFO: CPU/RAM onbekend'}
 try{foreach($disk in Get-PhysicalDisk -ErrorAction Stop){$prefix=if($disk.HealthStatus -ne 'Healthy'){$Summary.Disk='Fout';'WAARSCHUWING'}else{'INFO'};"${prefix}: SSD/schijf $($disk.FriendlyName) $($disk.HealthStatus)";try{$r=Get-StorageReliabilityCounter -PhysicalDisk $disk -ErrorAction Stop;if($null -ne $r.Temperature){"INFO: schijftemperatuur $($r.Temperature) C"}}catch{}}}catch{'INFO: SSD-gezondheid niet uitleesbaar'}
 $pending=(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired');$Summary.Restart=[bool]$pending;if($pending){'WAARSCHUWING: Windows-herstart vereist'}else{'INFO: geen bekende update-herstart vereist'}
 try{$bl=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop;"INFO: BitLocker $($bl.ProtectionStatus)";$Summary.Encryption=($bl.ProtectionStatus -ne 'On');if($Summary.Encryption){'WAARSCHUWING: BitLocker niet actief'}}catch{'INFO: BitLocker-status onbekend (mogelijk administrator nodig)'}
 try{$ar=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System';"INFO: ARSO beleid Disable=$($ar.DisableAutomaticRestartSignOn) Config=$($ar.AutomaticRestartSignOnConfig)"}catch{'INFO: ARSO beleid onbekend'}
 foreach($app in $c.Apps){
  if(!$app.Enabled){continue}
  if($Summary.Apps -eq 'Uit'){$Summary.Apps='OK'}
  $file=Get-Item -LiteralPath $app.Path -ErrorAction SilentlyContinue
  if($file){"INFO: $($app.Name) versie $($file.VersionInfo.FileVersion)"}
  $procs=@(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($app.Path)) -ErrorAction SilentlyContinue|Where-Object SessionId -eq (Get-Process -Id $PID).SessionId)
  $state='Actief'
  if(!$procs.Count){
   $reason=Read-LaunchCode $app.Path
   $state=if(!$file){Get-LaunchText Missing}elseif($reason -and $reason -ne 'Missing'){Get-LaunchText $reason}elseif(!(DependenciesReady $app)){'Wacht op een ander programma'}else{'Niet actief'}
  }else{
   if(Read-LaunchCode $app.Path){Set-LaunchCode $app.Path $null}
   if($procs|Where-Object {$_.MainWindowHandle -ne 0 -and !$_.Responding}){$state='Reageert niet'}
  }
  $Summary.Programs[$app.Name]=$state
  if($state -ne 'Actief'){$Summary.Apps='Fout';"WAARSCHUWING: $($app.Name) · $state"}
 }
}

# Stored outside App, shared by tray, startup, unlock and the cleanup worker.
function Get-Maintenance {
 $path=Join-Path $base 'Onderhoud.json'
 if(!(Test-Path -LiteralPath $path)){return}
 try{
  $pauseData=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
  if($pauseData.Boot){
   if(!$script:bootStamp){$script:bootStamp=(Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToUniversalTime().Ticks}
   if($script:bootStamp -eq [long]$pauseData.Boot){return 'tot Windows opnieuw start'}
  }elseif($pauseData.Until){
   $end=[datetime]::new([long]$pauseData.Until,[DateTimeKind]::Utc)
   if($end -gt [datetime]::UtcNow){return ('tot '+$end.ToLocalTime().ToString('HH:mm'))}
  }else{throw 'Ongeldige pauze'}
 }catch{return 'onbekende eindtijd, hervat handmatig'}
}
function Set-Maintenance([ValidateSet('15','60','Boot','Resume')][string]$Choice){
 $path=Join-Path $base 'Onderhoud.json'
 if($Choice -eq 'Resume'){
  if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -ErrorAction Stop}
  return
 }
 $data=if($Choice -eq 'Boot'){
  @{Boot=(Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToUniversalTime().Ticks}
 }else{@{Until=[datetime]::UtcNow.AddMinutes([int]$Choice).Ticks}}
 $tmp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 $data|ConvertTo-Json|Set-Content -LiteralPath $tmp -Encoding UTF8
 if([IO.File]::Exists($path)){[IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)}
 else{[IO.File]::Move($tmp,$path)}
}
function Test-QuietTime($settings,[datetime]$now){
 if(!$settings.QuietStart -or !$settings.QuietEnd){return $false}
 $start=[timespan]::ParseExact($settings.QuietStart,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture)
 $end=[timespan]::ParseExact($settings.QuietEnd,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture)
 if($start -gt $end){return ($now.TimeOfDay -ge $start -or $now.TimeOfDay -lt $end)}
 return ($now.TimeOfDay -ge $start -and $now.TimeOfDay -lt $end)
}
