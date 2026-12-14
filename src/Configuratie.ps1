# Task Scheduler is the source of truth. These settings are local to the Windows user.
function Get-ManagerTasks {
 $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
 $service=New-Object -ComObject 'Schedule.Service'
 $service.Connect()
 $folder=$service.GetFolder('\')
 $bootstrap=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek\Bootstrap.vbs'
 $exe=Join-Path $env:SystemRoot 'System32\wscript.exe'
 foreach($mode in 'Startup','Unlock','Tray'){
  $task=$folder.GetTask("PasfotoWerkplek-$mode-$sid")
  $actions=$task.Definition.Actions
  $expected='//B //NoLogo "'+$bootstrap+'" '+$mode
  if($actions.Count -ne 1 -or $actions.Item(1).Path -ne $exe -or $actions.Item(1).Arguments -ne $expected){
   throw 'Onverwachte taakopdracht. Controleer de installatie.'
  }
  $task
 }
}
function Set-ManagerAutoStart([bool]$enabled,[scriptblock]$save){
 $tasks=@(Get-ManagerTasks)
 $changed=@()
 try{
  foreach($task in $tasks){
   if($task.Enabled -eq $enabled){continue}
   $changed+=$task
   $task.Enabled=$enabled
  }
  foreach($check in Get-ManagerTasks){
   if($check.Enabled -ne $enabled){throw 'Windows heeft de wijziging niet bevestigd.'}
  }
  & $save
 }catch{
  $failed=$false
  foreach($task in $changed){
   try{$task.Enabled=(!$enabled)}catch{$failed=$true}
  }
  if($failed){throw 'Herstel onvolledig. Controleer de drie Werkplek Manager-taken in Taakplanner.'}
  throw
 }
}

function Get-ManagerVersion([switch]$Technical) {
 $meta=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'version.json') -Raw|ConvertFrom-Json
 if(!$Technical -and $meta.displayVersion){return $meta.displayVersion}
 return $meta.version
}

function MergeConfig($old){
 $defaults=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'defaults.json') -Raw | ConvertFrom-Json
 # Retain the previous fallbacks for older photo installations with incomplete settings.
 if('digiCamControl' -in @($old.Apps.Name)){$defaults.CameraApp='digiCamControl';$defaults.DonationEnabled=$true}
 if('ID Photos Pro 8' -in @($old.Apps.Name)){$defaults.FocusApp='ID Photos Pro 8'}
 foreach($prop in $defaults.PSObject.Properties){if(!$old.PSObject.Properties[$prop.Name]){$old | Add-Member NoteProperty $prop.Name $prop.Value}}
 foreach($a in $old.Apps){if(!$a.PSObject.Properties['Enabled']){$a|Add-Member NoteProperty Enabled $true};if(!$a.PSObject.Properties['Dependencies']){$a|Add-Member NoteProperty Dependencies @()}}
 return $old
}
function Read-WorkConfig([string]$file){
 $obj=Get-Content -LiteralPath $file -Encoding UTF8 -Raw -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
 if($obj -isnot [pscustomobject] -or $obj.Apps -isnot [array]){throw 'Configuratie mist de programmalijst.'}
 $obj=MergeConfig $obj
 $seen=@()
 foreach($item in $obj.Apps){
  if($item.Name -isnot [string] -or !$item.Name -or $item.Name -in $seen -or $item.Path -isnot [string] -or $item.Path -notmatch '^(?:[a-z]:\\|\\\\)' -or $item.Enabled -isnot [bool]){throw 'Ongeldige programmalijst.'}
  $seen+=$item.Name
 }
 foreach($key in 'InitialWait','MaxAppWait','RetryCount','CloseSeconds','UnlockWait','MinStable','LowGB','CriticalGB','LowPercent','MonitorSeconds','LogDays','UpdateIntervalHours','UpdateIdleMinutes','UpdateKeepBackups'){
  if($obj.$key -is [array] -or $obj.$key -notmatch '^\d{1,5}$' -or [int]$obj.$key -gt 10000){throw "Ongeldige waarde voor $key."}
  # Numeric strings in legacy JSON must not trigger lexicographical comparisons.
  $obj.$key=[int]$obj.$key
 }
 if($obj.LowPercent -gt 100 -or $obj.CriticalGB -gt $obj.LowGB -or $obj.MaxAppWait -lt 1 -or $obj.MinStable -gt $obj.MaxAppWait){throw 'Ongeldige schijfgrenzen of wachttijden.'}
 foreach($key in 'RepairShares','DonationEnabled','AutoRecoverMissing','TrayEnabled','IncludeSmartAppControl','UpdateNotify'){
  if($obj.$key -isnot [bool]){throw "Ongeldige waarde voor $key."}
 }
 foreach($pair in 'Quiet','UpdateWindow'){
  $s=$obj.PSObject.Properties[$pair+'Start'].Value
  $e=$obj.PSObject.Properties[$pair+'End'].Value
  $valid='^([01]\d|2[0-3]):[0-5]\d$'
  if(($s -or $e) -and ($s -notmatch $valid -or $e -notmatch $valid -or $s -eq $e)){throw 'Ongeldige tijden.'}
 }
 if($obj.UpdateChannel -notin 'stable','beta' -or $obj.UpdateMode -notin 'idle','startup','notify','manual' -or $obj.UpdateRepo -notmatch '^[\w.-]+/[\w.-]+$' -or $obj.UpdateRepo -match '\.\.'){throw 'Ongeldige update-instellingen.'}
 return $obj
}
function Get-ConfigArchive {
 $folder=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek\Configuraties'
 if(Test-Path -LiteralPath $folder){
  Get-ChildItem -LiteralPath $folder -File -Filter 'PWM-*.json'|Where-Object {$_.Name -match '^PWM-\d{21}-[a-f0-9]{32}\.json$'}|Sort-Object Name -Descending
 }
}
function Save-WorkConfig($file,$value,[switch]$ConfirmedRecovery){
 $folder=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek\Configuraties'
 $null=[IO.Directory]::CreateDirectory($folder)
 $id=[guid]::NewGuid().ToString('N')
 $tmp=$file+'.'+$id+'.tmp'
 try{
  $value|ConvertTo-Json -Depth 20|Set-Content -LiteralPath $tmp -Encoding UTF8
  $null=Read-WorkConfig $tmp
  if([IO.File]::Exists($file)){
   $prefix='PWM-'
   try{$null=Read-WorkConfig $file}catch{
    if(!$ConfirmedRecovery){throw 'Herstel de beschadigde configuratie eerst.'}
    $prefix='Beschadigd-'
   }
   # Settings writers share the settings mutex. Windows can return identical timestamps.
   $stamp=[datetime]::UtcNow
   $latest=Get-ConfigArchive|Select-Object -First 1
   if($latest){
    $previous=[datetime]::ParseExact($latest.Name.Substring(4,21),'yyyyMMddHHmmssfffffff',[Globalization.CultureInfo]::InvariantCulture)
    if($stamp.Ticks -le $previous.Ticks){$stamp=$previous.AddTicks(1)}
   }
   $backup=Join-Path $folder ($prefix+$stamp.ToString('yyyyMMddHHmmssfffffff',[Globalization.CultureInfo]::InvariantCulture)+'-'+$id+'.json')
   [IO.File]::Copy($file,$backup,$false)
   [IO.File]::Replace($tmp,$file,[System.Management.Automation.Language.NullString]::Value)
  }elseif($ConfirmedRecovery){[IO.File]::Move($tmp,$file)}
  else{throw 'De huidige configuratie ontbreekt.'}
  foreach($old in @(Get-ConfigArchive|Select-Object -Skip 10)){[IO.File]::Delete($old.FullName)}
 }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}
function Show-ConfigArchive([string]$file,[scriptblock]$Inspect){
 $defaults=Read-WorkConfig (Join-Path $PSScriptRoot 'defaults.json')
 $valid=$true
 try{$null=Read-WorkConfig $file}catch{$valid=$false}
 $body=@'
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Name="State" Style="{StaticResource Section}"/>
 <TextBlock Text="Kies een vorige versie of importeer een vertrouwd JSON-bestand. Controleer de programmapaden vóór herstel. Een import kan bepalen welke programma’s automatisch starten."/>
 <ComboBox Name="Copies" Margin="0,10"/>
 <TextBlock Text="Programma’s en updatebron" Style="{StaticResource Section}"/>
 <TextBox Name="Summary" IsReadOnly="True" TextWrapping="Wrap" MinHeight="130" MaxHeight="230" VerticalScrollBarVisibility="Auto"/>
 <TextBlock Style="{StaticResource Hint}" Text="De export bevat lokale instellingen, waaronder netwerkpaden. Bewaar dit bestand privé. Logo, sleutels, mapregels en logboeken worden niet meegenomen."/>
</StackPanel></Border>
'@
 $buttons='<Button Name="Export" Content="Huidige exporteren"/><Button Name="Import" Content="Importeren…"/><Button IsCancel="True" Content="Annuleren"/><Button Name="Restore" Content="Herstellen" Style="{StaticResource Primary}"/>'
 $panel=New-ManagerWindow $defaults 'Configuratieherstel' $body $buttons 815 670
 $panel.FindName('State').Text=if($valid){'Vorige instellingen'}else{'Configuratie ontbreekt of is beschadigd. Kies zelf een herstelpunt.'}
 $panel.FindName('Export').IsEnabled=$valid
 $combo=$panel.FindName('Copies')
 $selection=@{Value=$null}
 function Select-ConfigCopy($source){
  $selection.Value=$null
  $panel.FindName('Restore').IsEnabled=$false
  $panel.FindName('Summary').Text=''
  try{
   $chosen=Read-WorkConfig $source
   $lines=@("$($chosen.UpdateRepo) · $($chosen.UpdateChannel) · $($chosen.UpdateMode)")
   foreach($program in $chosen.Apps){
    if($program.Path -notmatch '\.exe$' -or $program.Path -match '[\x00-\x1f]'){throw 'Ongeldig programmapad.'}
    $lines+="$(if($program.Enabled){'Aan'}else{'Uit'}) · $($program.Name) · $($program.Path)"
   }
   $auto=if($chosen.AutoRecoverMissing){'Aan'}else{'Uit'}
   $lines+="Ontbrekende programma's automatisch starten · $auto"
   $panel.FindName('Summary').Text=$lines -join [Environment]::NewLine
   $selection.Value=$chosen
   $panel.FindName('Restore').IsEnabled=$true
   $panel.FindName('Feedback').Visibility='Collapsed'
  }catch{Show-ManagerError $panel 'Deze configuratie kan niet worden gebruikt.'}
 }
 foreach($copy in @(Get-ConfigArchive)){
  $item=[Windows.Controls.ComboBoxItem]::new()
  $number=$combo.Items.Count+1
  $item.Content="Back-up $number   ·   "+$copy.CreationTime.ToString('dd-MM-yyyy HH:mm:ss')
  $item.Tag=$copy.FullName
  [void]$combo.Items.Add($item)
 }
 $standard=[Windows.Controls.ComboBoxItem]::new()
 $standard.Content='Standaardinstellingen'
 $standard.Tag=Join-Path $PSScriptRoot 'defaults.json'
 [void]$combo.Items.Add($standard)
 $combo.Add_SelectionChanged({if($combo.SelectedItem){Select-ConfigCopy $combo.SelectedItem.Tag}})
 $combo.SelectedIndex=0
 $panel.FindName('Import').Add_Click({
  $open=[Microsoft.Win32.OpenFileDialog]::new()
  $open.Filter='Configuratie (*.json)|*.json'
  if($open.ShowDialog($panel)){
   $item=[Windows.Controls.ComboBoxItem]::new()
   $item.Content='Import   ·   '+$open.SafeFileName
   $item.Tag=$open.FileName
   [void]$combo.Items.Add($item)
   $combo.SelectedItem=$item
  }
 })
 $panel.FindName('Export').Add_Click({
  $save=[Microsoft.Win32.SaveFileDialog]::new()
  $save.FileName='PWM-instellingen.json'
  $save.Filter='Configuratie (*.json)|*.json'
  if($save.ShowDialog($panel)){
   try{[IO.File]::Copy($file,$save.FileName,$false);$panel.FindName('State').Text='Opgeslagen instellingen geëxporteerd.'}
   catch{Show-ManagerError $panel 'Export mislukt. Kies een nieuwe bestandsnaam.'}
  }
 })
 $panel.FindName('Restore').Add_Click({
  if(!$selection.Value){return}
  if([Windows.MessageBox]::Show($panel,'Deze instellingen overnemen? Niet-opgeslagen wijzigingen vervallen. Programma''s kunnen hierna automatisch starten.','Configuratie herstellen','YesNo','Warning','No') -ne 'Yes'){return}
  try{
   Save-WorkConfig $file $selection.Value -ConfirmedRecovery
   $panel.Tag=$true
   $panel.Close()
  }catch{Show-ManagerError $panel 'Herstellen mislukt. Controleer de lokale bestanden.'}
 })
 if($Inspect){& $Inspect $panel}else{[void]$panel.ShowDialog()}
 return [bool]$panel.Tag
}
