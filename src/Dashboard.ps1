function New-StatusRow($key,$label,$value,[int]$level){
 [pscustomobject]@{Key=$key;Label=$label;Value=$value;Level=$level}
}
function Get-DashboardRows($settings,$health,$folder,$update){
 foreach($a in $settings.Apps){
  if(!$a.Enabled){continue}
  $state=$health.Programs[$a.Name]
  $level=if(!$state){-1}elseif($state -eq 'Actief'){0}else{1}
  if(!$state){$state='Onbekend'}
  New-StatusRow ('App/'+$a.Name) $a.Name $state $level
 }
 $labels=[ordered]@{USB='Camera en USB';Print='Printers';NAS='Netwerkstations';Disk='Schijfruimte'}
 foreach($key in $labels.Keys){
  if($key -in 'USB','Print'){
   $devices=@($health.Devices|Where-Object {$_.Kind -eq $key -or ($key -eq 'Print' -and $_.Kind -eq 'Queue')})
   if($devices.Count){$devices;continue}
  }
  $level=-1
  $value=switch($health[$key]){
   'OK' {$level=0;'In orde'}
   'Fout' {$level=1;'Controle nodig'}
   'Uit' {'Niet ingesteld'}
   default {'Onbekend'}
  }
  if($key -eq 'NAS' -and $health.Stations){$value=$health.Stations -join [Environment]::NewLine}
  if($key -eq 'Disk'){
   if($health.Critical){$level=2;$value='Kritiek'}
   if($health.Space){$value+='   ·   '+($health.Space -join ', ')}
  }
  New-StatusRow $key $labels[$key] $value $level
 }
 $level=-1
 $value='Geen controle bekend'
 if($folder){
  if($folder.Active -gt 0){
   $level=0
   $value="$($folder.Removed) verwijderd   ·   $($folder.Time)"
   if($folder.Paused){$level=-1;$value="Onderbroken · $value"}
   if($folder.Blocked){$level=1;$value="Limiet overschreden · $($folder.Blocked) map(pen) overgeslagen · $value"}
   if($folder.Errors){$level=1;$value="$($folder.Errors) fouten   ·   $value"}
  }else{$value='Geen actieve regels'}
 }
 New-StatusRow 'Folders' 'Mapcontrole' $value $level
 $level=-1
 $value=switch($update.Status){
  'Available' {$level=0;"Beschikbaar   ·   $($update.Version)"}
  'Current' {$level=0;"Actueel   ·   $($update.Version)"}
  'Installed' {$level=0;"Geïnstalleerd   ·   $($update.Version)"}
  'Blocked' {$level=1;'Automatische update geblokkeerd'}
  'Unconfigured' {'Niet ingesteld'}
  'Error' {$level=1;'Controle of installatie mislukt'}
  default {'Nog niet gecontroleerd'}
 }
 New-StatusRow 'Updates' 'Software-updates' $value $level
 foreach($security in $health.Protection){$security}
 foreach($key in 'Load','Restart','Encryption'){
  $label=@{Load='CPU of geheugen';Restart='Windows';Encryption='BitLocker'}[$key]
  $issue=@{Load='Hoge belasting';Restart='Herstart vereist';Encryption='Niet actief'}[$key]
  if($health[$key]){New-StatusRow $key $label $issue 1}
  elseif($null -ne $health[$key]){New-StatusRow $key $label 'In orde' 0}
 }
}
function Read-LocalStatus($name){
 try{
  $path=Join-Path $base $name
  if(Test-Path -LiteralPath $path){Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json}
 }catch{Log 'Lokale status niet leesbaar.'}
}
# Compare stable keys and severity, never changing measurements or timestamps.
function Get-StatusChanges($memory,$rows,[datetime]$now,[bool]$quiet){
 $active=@{}
 foreach($row in $rows){
  if($row.InformationOnly){continue}
  $key=$row.Key
  $active[$key]=$true
  if(!$memory.ContainsKey($key)){$memory[$key]=@{Sent=0;Since=$null}}
  $record=$memory[$key]
  if($row.Level -lt 0){$record.Since=$null;continue}
  if($key -eq 'NAS' -and $row.Level -gt 0){
   if(!$record.Since){$record.Since=$now;continue}
   if(($now-$record.Since).TotalSeconds -lt 30){continue}
  }else{$record.Since=$null}
  if($quiet -or ($row.Level -eq $record.Sent -and (!$row.Level -or $row.Code -eq $record.Code))){continue}
  $previousCode=$record.Code
  $record.Code=$row.Code
  $record.Sent=$row.Level
  $msg=if($row.Level -eq 0){'Hersteld · '+$row.Label}else{$row.Label+' · '+$row.Value}
  [pscustomobject]@{Level=$row.Level;Message=$msg;Key=$key;Previous=$previousCode}
 }
 foreach($key in @($memory.Keys)){if(!$active.ContainsKey($key)){$memory.Remove($key)}}
}
function Set-DashboardRows($window,$rows){
 $window.FindName('Checks').Children.Clear()
 $count=@($rows|Where-Object {$_.Level -gt 0}).Count
 $window.FindName('Overview').Text=if($count -eq 1){'1 onderdeel vraagt aandacht'}elseif($count){"$count onderdelen vragen aandacht"}else{'Geen waarschuwingen'}
 $window.FindName('Stamp').Text='Controle om '+(Get-Date -Format 'HH:mm')
 foreach($row in $rows){
  if($row.Key -in 'Restart','Encryption','Load' -and $row.Level -eq 0){continue}
  $line=[Windows.Controls.DockPanel]::new()
  $line.Margin='0,2'
  $line.Background=switch($row.Level){2{'#FFEBEB'} 1{'#FFF4E4'} default{'#F7F7F7'}}
  $color=switch($row.Level){2{'#B51923'} 1{'#9B4A00'} 0{'#197141'} default{'#626262'}}
  foreach($field in 'Label','Value'){
   $cell=[Windows.Controls.TextBlock]::new()
   $cell.Text=$row.$field
   $cell.Margin='12,7'
   $cell.TextWrapping='Wrap'
   if($field -eq 'Label'){$cell.Width=245;$cell.FontWeight='SemiBold'}
   else{$cell.Foreground=$color;$cell.Text='●  '+$cell.Text}
   [void]$line.Children.Add($cell)
  }
  [void]$window.FindName('Checks').Children.Add($line)
 }
}
function Show-Dashboard($settings,$rows,$paused,[scriptblock]$Inspect,[switch]$Live,[switch]$Connect){
 $body=@'
<Border Style="{StaticResource Card}">
 <StackPanel>
  <DockPanel><TextBlock Name="Stamp" DockPanel.Dock="Right" Style="{StaticResource Hint}"/>
   <TextBlock Name="Overview" Style="{StaticResource Section}"/></DockPanel>
  <TextBlock Name="PauseInfo" Foreground="#A04A00" Margin="0,0,0,8"/>
  <ProgressBar Name="Activity" Height="4" Foreground="#DA232C" Background="#EEEEEE" Visibility="Collapsed"/>
  <TextBlock Name="ActionText" Foreground="#525252" Margin="0,5,0,8"/>
  <StackPanel Name="Checks"/>
 </StackPanel>
</Border>
'@
 $buttons=@'
<Button Name="Details" Content="Diagnose"/>
<Button Name="Missing" Content="Ontbrekende apps starten"/>
<Button Name="Connect" Content="Stations koppelen"/>
<Button Name="Maintenance" Content="Onderhoud"/>
<Button Name="Refresh" MinWidth="117" Content="Vernieuwen" Style="{StaticResource Primary}"/>
'@
 $window=New-ManagerWindow $settings 'Werkplekdashboard' $body $buttons 870 820
 Set-DashboardRows $window $rows
 if($paused){$window.FindName('PauseInfo').Text="Onderhoud actief $paused. Automatische acties zijn gepauzeerd."}
 else{$window.FindName('PauseInfo').Visibility='Collapsed'}
 if($Live){
  $script:livePanel=$window
  $window.FindName('Refresh').Add_Click({Scan})
  $window.FindName('Details').Add_Click({Show-ManagerReport $c 'Werkplekstatus' $script:last})
  $window.FindName('Connect').Add_Click({Scan -Connect})
  $window.FindName('Missing').Add_Click({
   $window.FindName('ActionText').Text="Ontbrekende programma's starten…"
   $window.FindName('Missing').IsEnabled=$false
   $window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Render)
   try{StartMissing -Manual}finally{Scan}
  })
  $window.FindName('Maintenance').Add_Click({
   Show-Maintenance
   $currentPause=Get-Maintenance
   $window.FindName('PauseInfo').Visibility=if($currentPause){'Visible'}else{'Collapsed'}
   $window.FindName('PauseInfo').Text="Onderhoud actief $currentPause. Automatische acties zijn gepauzeerd."
   if(!$currentPause){Scan}
  })
  try{
   Scan -Connect:$Connect
   Paint-Dashboard
   if($Inspect){& $Inspect $window}else{[void]$window.ShowDialog()}
  }finally{$script:livePanel=$null}
  return
 }
 foreach($id in 'Details','Missing','Connect','Maintenance','Refresh'){
  $window.FindName($id).Add_Click({param($source,$eventArgs) $window.Tag=$source.Name;$window.Close()})
 }
 if($Inspect){& $Inspect $window}else{[void]$window.ShowDialog()}
 return $window.Tag
}
function Show-Maintenance([scriptblock]$Inspect){
 $body=@'
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Name="Current" Style="{StaticResource Section}"/>
 <TextBlock Text="Pauzeert automatische controles, meldingen, programmaherstel, opstarten, vensteracties, netwerkherstel, mapcontrole en nieuwe automatische updates."/>
 <TextBlock Style="{StaticResource Hint}" Text="Handmatige acties blijven mogelijk. Lopende bewerkingen kunnen nog afronden. Na hervatten kunnen oude bestanden weer definitief verwijderd worden."/>
 <WrapPanel Margin="0,16,0,0"><Button Name="Short" Tag="15" Content="15 minuten"/><Button Name="Hour" Tag="60" Content="1 uur"/><Button Name="Boot" Tag="Boot" Content="Tot Windows opnieuw start"/></WrapPanel>
</StackPanel></Border>
'@
 $win=New-ManagerWindow $c 'Onderhoudsmodus' $body '<Button Content="Sluiten" IsCancel="True"/><Button Name="Resume" Content="Nu hervatten" Tag="Resume" Style="{StaticResource Primary}"/>' 715 510
 $paused=Get-Maintenance
 $win.FindName('Current').Text=if($paused){"Gepauzeerd $paused"}else{'Automatische acties zijn actief'}
 $win.FindName('Resume').IsEnabled=[bool]$paused
 foreach($name in 'Short','Hour','Boot','Resume'){
  $win.FindName($name).Add_Click({
   param($source,$eventArgs)
   try{
    Set-Maintenance $source.Tag
    if($source.Tag -eq 'Resume'){Write-WorkEvent Maintenance Resumed 3}else{Write-WorkEvent Maintenance Paused 0}
    $script:lastCheck=[datetime]::MinValue
    $script:nextCleanup=Get-Date
    $tray.Text=if((Get-Maintenance)){'Onderhoud · '+(Get-Maintenance)}else{'Hervat · controle volgt'}
    $win.Close()
   }catch{Show-ManagerError $win 'Wijzigen van de onderhoudsmodus is mislukt.'}
  })
 }
 if($Inspect){& $Inspect $win}else{[void]$win.ShowDialog()}
}
