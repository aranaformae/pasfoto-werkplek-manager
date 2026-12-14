function MergeConfig($old){
 $defaults=Get-Content (Join-Path $PSScriptRoot 'defaults.json') -Raw | ConvertFrom-Json
 foreach($prop in $defaults.PSObject.Properties){if(!$old.PSObject.Properties[$prop.Name]){$old | Add-Member NoteProperty $prop.Name $prop.Value}}
 foreach($a in $old.Apps){if(!$a.PSObject.Properties['Enabled']){$a|Add-Member NoteProperty Enabled $true};if(!$a.PSObject.Properties['Dependencies']){$a|Add-Member NoteProperty Dependencies @()}}
 return $old
}
function RotateLogs {try {if((Test-Path $log) -and (Get-Item $log).Length -gt 2MB){Move-Item $log (Join-Path $base ('Opstart-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.log')) -Force};Get-ChildItem $base -Filter 'Opstart-*.log' | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$c.LogDays) | Remove-Item -Force}catch{}}
function DependenciesReady($app){foreach($dep in @($app.Dependencies)){if(!$dep){continue};$other=$c.Apps|Where-Object Name -eq $dep|Select-Object -First 1;if(!$other -or @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($other.Path)) -ErrorAction SilentlyContinue|Where-Object SessionId -eq (Get-Process -Id $PID).SessionId).Count -eq 0){return $false}};return $true}
function ReconnectShares {foreach($share in @($c.NetworkShares)){if(!$share){continue};if($share.Drive -match '^[A-Za-z]:$' -and $share.Path -match '^\\\\'){try{if(!(Test-Path ($share.Drive+'\'))){$existing=Get-PSDrive -Name $share.Drive.Substring(0,1) -ErrorAction SilentlyContinue;if(!$existing){New-PSDrive -Name $share.Drive.Substring(0,1) -PSProvider FileSystem -Root $share.Path -Persist -Scope Global -ErrorAction Stop|Out-Null}}}catch{Log "NAS herverbinding mislukt: $($share.Drive)"}}}}
function Get-HealthTip($summary){
 # Windows PowerShell 5.1 NotifyIcon.Text accepts at most 63 characters.
 return ("Software {0} | USB {1}{5}Printer {2} | NAS {3}{5}Schijf {4}" -f $summary.Apps,$summary.USB,$summary.Print,$summary.NAS,$summary.Disk,[Environment]::NewLine)
}
function CheckHealth([switch]$Basic,[hashtable]$Summary=@{}){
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
 $patterns=@($c.CameraPatterns|Where-Object {$_})
 if(!$patterns.Count){'INFO: camera nog niet geconfigureerd'}
 else{
  try{
   $devices=@(Get-PnpDevice -PresentOnly -ErrorAction Stop)
   $Summary.USB='OK'
   foreach($pattern in $patterns){
    if($pattern.StartsWith('id:',[StringComparison]::OrdinalIgnoreCase)){
     $found=$devices|Where-Object {$_.InstanceId -eq $pattern.Substring(3) -and $_.Status -eq 'OK'}
    }else{
     $found=$devices|Where-Object {$_.FriendlyName -like $pattern -and $_.Status -eq 'OK'}
    }
    if(!$found){$Summary.USB='Fout';'WAARSCHUWING: camera/USB ontbreekt: '+$pattern}
    else{'OK: camera/USB aanwezig: '+$pattern}
   }
  }catch{if($Summary.USB -ne 'Fout'){$Summary.USB='?'};'INFO: USB-status niet beschikbaar'}
 }
 foreach($share in @($c.NetworkShares)){
  if(!$share){continue}
  try{
   if(Test-Path -LiteralPath $share.Path -ErrorAction Stop){
    if($Summary.NAS -eq 'Uit'){$Summary.NAS='OK'}
    'OK: NAS bereikbaar: '+$share.Drive
   }else{$Summary.NAS='Fout';'WAARSCHUWING: NAS niet bereikbaar: '+$share.Drive}
  }catch{$Summary.NAS='Fout';'WAARSCHUWING: NAS niet bereikbaar: '+$share.Drive}
 }
 $names=@($c.Printers|Where-Object {$_})
 if($names.Count){
  try{
   $installed=@(Get-CimInstance Win32_Printer -ErrorAction Stop)
   $Summary.Print='OK'
   foreach($name in $names){
    $pr=$installed|Where-Object Name -eq $name|Select-Object -First 1
    if(!$pr -or $pr.WorkOffline -or $pr.PrinterStatus -in 6,7){
     $Summary.Print='Fout';'WAARSCHUWING: printer niet beschikbaar: '+$name
    }elseif($pr.PrinterStatus -eq 2 -or $null -eq $pr.PrinterStatus){
     if($Summary.Print -ne 'Fout'){$Summary.Print='?'}
     'INFO: printerstatus onbekend: '+$name
    }else{'INFO: printer aanwezig: '+$name}
   }
  }catch{if($Summary.Print -ne 'Fout'){$Summary.Print='?'};'INFO: printerstatus niet beschikbaar'}
 }
 if($Basic){return}
 try{$os=Get-CimInstance Win32_OperatingSystem;$cpu=(Get-CimInstance Win32_Processor|Measure-Object LoadPercentage -Average).Average;$ram=100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize);$Summary.Load=($cpu -ge 95 -or $ram -ge 90);$prefix=if($Summary.Load){'WAARSCHUWING'}else{'INFO'};'{0}: CPU {1:N0}% / RAM {2:N0}%' -f $prefix,$cpu,$ram}catch{'INFO: CPU/RAM onbekend'}
 try{foreach($disk in Get-PhysicalDisk -ErrorAction Stop){$prefix=if($disk.HealthStatus -ne 'Healthy'){$Summary.Disk='Fout';'WAARSCHUWING'}else{'INFO'};"${prefix}: SSD/schijf $($disk.FriendlyName) $($disk.HealthStatus)";try{$r=Get-StorageReliabilityCounter -PhysicalDisk $disk -ErrorAction Stop;if($null -ne $r.Temperature){"INFO: schijftemperatuur $($r.Temperature) C"}}catch{}}}catch{'INFO: SSD-gezondheid niet uitleesbaar'}
 $pending=(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired');$Summary.Restart=[bool]$pending;if($pending){'WAARSCHUWING: Windows-herstart vereist'}else{'INFO: geen bekende update-herstart vereist'}
 try{$bl=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop;"INFO: BitLocker $($bl.ProtectionStatus)";$Summary.Encryption=($bl.ProtectionStatus -ne 'On');if($Summary.Encryption){'WAARSCHUWING: BitLocker niet actief'}}catch{'INFO: BitLocker-status onbekend (mogelijk administrator nodig)'}
 try{$ar=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System';"INFO: ARSO beleid Disable=$($ar.DisableAutomaticRestartSignOn) Config=$($ar.AutomaticRestartSignOnConfig)"}catch{'INFO: ARSO beleid onbekend'}
 foreach($app in $c.Apps){if($app.Enabled -eq $false){continue};if($Summary.Apps -eq 'Uit'){$Summary.Apps='OK'};if(Test-Path -LiteralPath $app.Path){$v=(Get-Item -LiteralPath $app.Path).VersionInfo.FileVersion;"INFO: $($app.Name) versie $v"};$procs=@(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($app.Path)) -ErrorAction SilentlyContinue|Where-Object SessionId -eq (Get-Process -Id $PID).SessionId);$Summary.Programs[$app.Name]='Actief';if(!$procs.Count){$Summary.Programs[$app.Name]='Niet actief';$Summary.Apps='Fout';"WAARSCHUWING: $($app.Name) niet actief"}elseif($procs|Where-Object {$_.MainWindowHandle -ne 0 -and !$_.Responding}){$Summary.Programs[$app.Name]='Reageert niet';$Summary.Apps='Fout';"WAARSCHUWING: $($app.Name) reageert niet"}}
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
