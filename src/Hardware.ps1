# Windows PnP and print spooler status. Never fetch job content, owner or document title.
function New-DeviceRow($kind,$number,$identity,$label,$code,$text,[int]$level){
 [pscustomobject]@{Key="$kind/$number/$identity";Kind=$kind;Number=$number;Label=$label;Code=$code;Value=$text;Level=$level}
}
function Get-CameraState($devices,$pattern,$number,[bool]$available){
 $label="Camera / USB $number"
 if(!$available){return New-DeviceRow USB $number $pattern $label Unknown 'Controle niet beschikbaar' (-1)}
 try{
  $present=if($pattern.StartsWith('id:',[StringComparison]::OrdinalIgnoreCase)){
   $devices|Where-Object {$_.InstanceId -eq $pattern.Substring(3)}
  }else{$devices|Where-Object {$_.FriendlyName -like $pattern}}
  if(!$present){return New-DeviceRow USB $number $pattern $label Missing 'Niet aangesloten of niet gedetecteerd' 1}
  foreach($d in $present){
   if($d.Status -eq 'OK' -and !$d.ConfigManagerErrorCode -and $d.Problem -ne 'CM_PROB_DISABLED'){return New-DeviceRow USB $number $pattern $label Ready 'Aangesloten' 0}
  }
  $device=@($present)[0]
  $errorCode=[int]$device.ConfigManagerErrorCode
  if($errorCode -eq 22 -or $device.Problem -eq 'CM_PROB_DISABLED'){
   return New-DeviceRow USB $number $pattern $label Disabled 'Uitgeschakeld in Windows' 1
  }
  if($errorCode -eq 45){return New-DeviceRow USB $number $pattern $label Missing 'Losgekoppeld' 1}
  if($errorCode -or $device.Status -in 'Error','Degraded'){
   $detail=if($errorCode){" · code $errorCode"}else{''}
   return New-DeviceRow USB $number $pattern $label Fault ("Apparaat- of stuurprogrammafout"+$detail) 2
  }
 }catch{return New-DeviceRow USB $number $pattern $label Unknown 'Controle mislukt' (-1)}
 New-DeviceRow USB $number $pattern $label Unknown 'Status onbekend' (-1)
}
function Get-PrinterState($printer,$name,$number,[bool]$available){
 $label="Printer $number · $name"
 if(!$available){return New-DeviceRow Print $number $name $label Unknown 'Controle niet beschikbaar' (-1)}
 if(!$printer){return New-DeviceRow Print $number $name $label Missing 'Niet geïnstalleerd of niet gevonden' 1}
 $state=[int]$printer.PrinterStatus
 $extended=[int]$printer.ExtendedPrinterStatus
 $errorState=[int]$printer.ExtendedDetectedErrorState
 if($errorState -le 2){
  $common=[int]$printer.DetectedErrorState
  if($common -eq 9){return New-DeviceRow Print $number $name $label Offline 'Offline' 1}
  if($common -in 10,11){$common--}
  if($common -gt 2 -or !$errorState){$errorState=$common}
 }
 $errors=@{
  3=@('PaperLow','Papier bijna op',1)
  4=@('PaperOut','Papier op',2)
  5=@('InkLow','Inkt of toner bijna op',1)
  6=@('InkOut','Inkt of toner op',2)
  7=@('Open','Klep open',1)
  8=@('Jam','Papier vastgelopen',2)
  9=@('Service','Onderhoud vereist',1)
  10=@('Bin','Uitvoerlade vol',1)
  11=@('Paper','Papierprobleem',2)
  12=@('Fault','Afdrukken mislukt',2)
  13=@('Attention','Ingrijpen vereist',1)
  14=@('Fault','Printergeheugen vol',2)
  15=@('Offline','Printserver onbekend',1)
 }
 if($printer.WorkOffline -or $state -eq 7 -or $extended -eq 7){
  return New-DeviceRow Print $number $name $label Offline 'Offline' 1
 }
 if($errors.ContainsKey($errorState)){
  $detail=$errors[$errorState]
  return New-DeviceRow Print $number $name $label $detail[0] $detail[1] $detail[2]
 }
 if($extended -eq 8){return New-DeviceRow Print $number $name $label Paused 'Gepauzeerd' 1}
 if($extended -in 11,16){return New-DeviceRow Print $number $name $label Offline 'Niet beschikbaar' 1}
 if($extended -eq 18){return New-DeviceRow Print $number $name $label Paper 'Handmatige papierinvoer nodig' 1}
 if($state -eq 6 -or $extended -in 6,9 -or $printer.Status -in 'Error','Degraded' -or $errorState -eq 1){
  return New-DeviceRow Print $number $name $label Fault 'Printerstoring' 2
 }
 if($extended -in 10,12,13,14,15,17){
  $activity=@{10='Bezet';12='In afwachting';13='Verwerken';14='Initialiseren';15='Energiebesparing';17='Gegevensoverdracht'}
  return New-DeviceRow Print $number $name $label Ready $activity[$extended] 0
 }
 if($state -notin 3,4,5 -and $extended -notin 3,4,5){
  return New-DeviceRow Print $number $name $label Unknown 'Status onbekend' (-1)
 }
 $text=if($state -eq 4 -or $extended -eq 4){'Bezig met afdrukken'}elseif($state -eq 5 -or $extended -eq 5){'Opwarmen'}else{'Gereed'}
 if(!$errorState){$text+=' · voorraadstatus onbekend'}
 New-DeviceRow Print $number $name $label Ready $text 0
}
function Get-QueueState($jobs,$name,$number,[bool]$available,$previous,$current,[datetime]$now){
 $label="Wachtrij $number"
 if(!$available){return New-DeviceRow Queue $number $name $label Unknown 'Wachtrij niet uitleesbaar' (-1)}
 $count=0
 $blocked=$false
 $stalled=$false
 $advancing=$false
 $paused=$false
 foreach($job in $jobs){
  if(($job.Name -replace ',\s*\d+$','') -ne $name){continue}
  $flags=[int]$job.StatusMask
  if($flags -band (4+128+256)){continue}
  $count++
  if($flags -band (2+32+64+512+1024)){$blocked=$true;continue}
  if($flags -band 1){$paused=$true;continue}
  # Compare observations, not the age of a waiting job behind an active one.
  $key="$name|$($job.JobId)|$($job.TimeSubmitted)"
  $progress="$($job.PagesPrinted)|$flags"
  $old=$previous[$key]
  $since=if($old -and $old.Progress -eq $progress){$old.Since}else{$now}
  $current[$key]=@{Since=$since;Progress=$progress}
  if(($now-$since).TotalMinutes -ge 5){$stalled=$true}elseif($flags -band 16){$advancing=$true}
 }
 if($blocked){return New-DeviceRow Queue $number $name $label Blocked 'Afdrukopdracht geblokkeerd of mislukt' 2}
 if($paused){return New-DeviceRow Queue $number $name $label Paused 'Afdrukopdracht gepauzeerd' 1}
 if($stalled -and !$advancing){
  return New-DeviceRow Queue $number $name $label Stalled 'Mogelijk vastgelopen · 5 min. zonder gemelde voortgang' 1
 }
 $text=if($count){"Actieve opdrachten · $count"}else{'Leeg'}
 New-DeviceRow Queue $number $name $label Ready $text 0
}
function Get-DeviceRows($settings,[switch]$Basic){
 $patterns=@($settings.CameraPatterns|Where-Object {$_})
 if($patterns.Count){
  $available=$true
  try{$devices=@(Get-PnpDevice -PresentOnly -ErrorAction Stop)}catch{$available=$false;$devices=@()}
  for($i=0;$i -lt $patterns.Count;$i++){
   Get-CameraState $devices $patterns[$i] ($i+1) $available
  }
 }
 $names=@($settings.Printers|Where-Object {$_})
 $current=@{}
 if(!$script:printProgress){$script:printProgress=@{}}
 if($names.Count){
  $available=$true
  try{$installed=@(Get-CimInstance Win32_Printer -ErrorAction Stop)}catch{$installed=@();$available=$false}
  $canRead=$false
  $jobs=@()
  if(!$Basic -and $available){
   try{
    $jobs=@(Get-CimInstance Win32_PrintJob -Property Name,JobId,TimeSubmitted,PagesPrinted,StatusMask -ErrorAction Stop)
    $canRead=$true
   }catch{$canRead=$false}
  }
  for($i=0;$i -lt $names.Count;$i++){
   $name=$names[$i]
   $printer=$installed|Where-Object Name -eq $name|Select-Object -First 1
   Get-PrinterState $printer $name ($i+1) $available
   if(!$Basic -and $printer){Get-QueueState $jobs $name ($i+1) $canRead $script:printProgress $current ([datetime]::UtcNow)}
  }
 }
 if(!$Basic){$script:printProgress=$current}
}

function Get-DeviceChoices($kind){
 switch($kind){
  'Camera' {
   $devices=@(Get-PnpDevice -PresentOnly -ErrorAction Stop|Where-Object {
    $_.InstanceId -like 'USB\*' -or $_.Class -in 'Camera','Image','USB','USBDevice'
   })
   foreach($device in $devices){
    $label=[string]$device.FriendlyName
    # Prefer the same FriendlyName matching used by existing installations.
    $value=[Management.Automation.WildcardPattern]::Escape($label)
    $info="$($device.Class) · $($device.Status)"
    if(!$label -or @($devices|Where-Object FriendlyName -eq $label).Count -gt 1){
     if(!$device.InstanceId){continue}
     if(!$label){$label='USB-apparaat'}
     $value='id:'+$device.InstanceId
     $info+=" · $($device.InstanceId)"
    }
    [pscustomobject]@{Label=$label;Info=$info;Value=$value}
   }
  }
  'Printers' {
   foreach($printer in (Get-CimInstance Win32_Printer -ErrorAction Stop)){
    if(!$printer.Name){continue}
    $description=if($printer.WorkOffline){'Offline'}elseif($printer.Default){'Standaardprinter'}else{'Geïnstalleerd'}
    [pscustomobject]@{Label=$printer.Name;Info=$description;Value=$printer.Name}
   }
  }
  'Shares' {
   $paths=@{}
   foreach($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction Stop)){
    if($drive.Name -notmatch '^[A-Za-z]$'){continue}
    $remote=if($drive.DisplayRoot){$drive.DisplayRoot}else{$drive.Root}
    if($remote -like '\\*'){$paths[$drive.Name+':']=$remote}
   }
   try{
    foreach($disk in (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=4' -ErrorAction Stop)){
     if($disk.DeviceID -match '^[A-Za-z]:$' -and $disk.ProviderName -like '\\*'){$paths[$disk.DeviceID]=$disk.ProviderName}
    }
   }catch{if(!$paths.Count){throw}}
   foreach($drive in $paths.Keys){
    $remote=$paths[$drive]
    [pscustomobject]@{Label="$drive  $remote";Info='Gekoppeld netwerkstation';Value="$drive|$remote"}
   }
  }
 }
}
