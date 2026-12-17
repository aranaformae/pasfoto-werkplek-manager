param([scriptblock]$Preview)
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
New-Item -ItemType Directory -Path $base -Force | Out-Null
$log=Join-Path $base 'Opstart.log'
$config=Join-Path $PSScriptRoot 'config.json'
. (Join-Path $PSScriptRoot 'Logboek.ps1')
function Log($s,$severity='INFO'){Write-WorkLog 'Tray' $s $severity}
$mutex=$null;$owned=$false;$tray=$null;$menu=$null;$context=$null;$timer=$null
try{
 Log "Systeemvak start; PID=$PID; sessie=$((Get-Process -Id $PID).SessionId)"
 $mutex=[Threading.Mutex]::new($false,'Local\PasfotoWerkplek-v31-tray')
 try{$owned=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$owned=$true}
 if(!$owned){Log 'Systeemvakmanager is al actief.';return}
 if(Test-Path (Join-Path $base 'UpdatePause.flag')){Log 'Update bezig; systeemvak wacht.';return}
 Add-Type -AssemblyName System.Windows.Forms,System.Drawing
 . (Join-Path $PSScriptRoot 'Beheer.ps1')
function LoadConfig{
 try{$script:c=Read-WorkConfig $config;$script:invalidConfig=$false}
 catch{
  if(!$script:invalidConfig){Log 'Configuratie beschadigd. Kies Instellingen voor herstel.' 'FOUT'}
  $script:invalidConfig=$true
  throw 'Configuratie beschadigd. Kies Instellingen voor herstel.'
 }
}
try{LoadConfig}catch{
 # Keep the settings entry reachable, with all automatic actions blocked.
 $script:c=Read-WorkConfig (Join-Path $PSScriptRoot 'defaults.json')
}
if(-not $c.TrayEnabled){Log 'Systeemvak uitgeschakeld in config.json.';return}
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
$context=New-Object Windows.Forms.ApplicationContext
$tray=New-Object Windows.Forms.NotifyIcon;$tray.Text='Werkplek Manager · Eerste controle volgt';$tray.Icon=[Drawing.SystemIcons]::Information;$tray.Visible=$false
if($script:invalidConfig){$tray.Text='Configuratie beschadigd · Open Instellingen';$tray.Icon=[Drawing.SystemIcons]::Warning}
$menu=New-Object Windows.Forms.ContextMenuStrip;$tray.ContextMenuStrip=$menu
$script:last=@();$script:alerts=@{};$script:dashboard=@();$script:busy=$false;$script:lastCheck=Get-Date
. (Join-Path $PSScriptRoot 'Dashboard.ps1')
. (Join-Path $PSScriptRoot 'Planning.ps1')
Set-ManagerMenu $menu $c
$healthyIcon=[ManagerMenuRenderer]::CreateHealthyIcon()
function Get-TrayIcon($rows,$failed,$paused){
 $rows=@($rows|Where-Object {!$_.InformationOnly})
 if($script:missedLogEntries -or $failed -or ($rows|Where-Object {$_.Level -gt 0})){return [Drawing.SystemIcons]::Warning}
 if($paused -or !$rows.Count){return [Drawing.SystemIcons]::Information}
 foreach($row in $rows){
  if($row.Level -lt 0 -and $row.Key -notin 'Updates','Folders' -and $row.Value -ne 'Niet ingesteld'){
   return [Drawing.SystemIcons]::Information
  }
 }
 return $healthyIcon
}
function AddTrayItem([int]$icon,[string]$text,[scriptblock]$action){
 $it=$menu.Items.Add($text)
 $it.Tag=[string][char]$icon
 $it.AutoSize=$false
 $it.Size=[Drawing.Size]::new(342,33)
 $it.Margin=[Windows.Forms.Padding]::new(0,0,12,0)
 if($icon -in 0xe713,0xe8b7,0xe895,0xe721,0xe896,0xe74e,0xe768,0xe7a7,0xe7c4,0xe839){
  $it.Add_Click({
   $label=$this.Text.TrimEnd('.')
   if(!$Preview){$tray.ShowBalloonTip(1500,'Werkplek Manager',"$label…",[Windows.Forms.ToolTipIcon]::Info)}
  })
 }
 $it.Add_Click($action)
}
$script:localSlot=@{}
$script:networkSlot=@{}
$script:livePanel=$null
$script:lastResult=$null
$script:notice=''
$script:scanTimer=[Windows.Forms.Timer]::new()
$script:scanTimer.Interval=150
$script:scanTimer.Add_Tick({Receive-Scan})
function Update-Dashboard {
 if(!$script:livePanel){return}
 $panel=$script:livePanel
 $panel.FindName('Refresh').IsEnabled=!$script:busy
 $panel.FindName('Refresh').Content=if($script:busy){'Bezig…'}else{'Vernieuwen'}
 $panel.FindName('Connect').IsEnabled=!$script:busy
 $panel.FindName('Missing').IsEnabled=(!$script:busy -and [bool]@($c.Apps|Where-Object Enabled).Count)
 $panel.FindName('Details').IsEnabled=[bool]$script:last.Count
 $panel.FindName('Activity').Visibility=if($script:busy){'Visible'}else{'Collapsed'}
 $panel.FindName('Activity').IsIndeterminate=$script:busy
 $panel.FindName('ActionText').Text=$script:notice
 $panel.FindName('ActionText').Foreground=if($script:failed){'#A04A00'}else{'#525252'}
 $panel.FindName('Stamp').Text=if($script:lastResult){'Meting van '+$script:lastResult.ToString('HH:mm:ss')}else{'Eerste meting'}
 if($script:busy){$panel.FindName('Overview').Text=if($script:partial){'Lokale meting beschikbaar'}elseif($script:lastResult){'Vorige meting'}else{'Status ophalen…'}}
 elseif($script:failed){$panel.FindName('Overview').Text='Controle onvolledig'}
}
function Show-ScanFailure {
 $script:pendingConnect=$null
 $script:scanTimer.Stop()
 Close-Probe $script:localSlot
 Close-Probe $script:networkSlot
 $script:busy=$false
 $script:failed=$true
 $script:lastCheck=Get-Date
 $script:notice='Controle mislukt. Controleer de instellingen en probeer opnieuw.'
 $tray.Text='Controle mislukt · Open het dashboard'
 $tray.Icon=[Drawing.SystemIcons]::Warning
 if(!$script:dashboard.Count){$script:dashboard=@(New-StatusRow 'Scan' 'Controle' 'Geen resultaat' (-1))}
 Update-Dashboard
 if($script:pendingExport){
  $script:pendingExport=$false
  [void][Windows.Forms.MessageBox]::Show($script:notice)
 }
 Log $script:notice 'FOUT'
}
function Scan([switch]$Connect,[switch]$Auto) {
 if($script:busy){
  if(!$Auto){$script:autoScan=$false}
  # Only an explicit user action can reset the network helper's authentication backoff.
  if($Connect -and !$Auto){$script:pendingConnect='Manual'}
  elseif($Connect -and !$script:pendingConnect){$script:pendingConnect='Automatic'}
  return
 }
 $script:busy=$true
 $script:partial=$false
 $script:autoScan=[bool]$Auto
 $script:failed=$false
 $script:notice=if($Connect){'Netwerkstations verbinden en controleren…'}else{'Programma''s, apparaten en opslag controleren…'}
 try{
  Update-Dashboard
  LoadConfig
  $script:scanStamp=[IO.File]::GetLastWriteTimeUtc($config)
  $script:localResult=$null
  $script:networkResult=$null
  Start-Probe $script:localSlot Health 25
  if(@(Get-NetworkEntries $c | Where-Object {!$_.ManualOnly}).Count){
   $op=if($Connect -and !$Auto){'Connect'}elseif($Auto -and ($Connect -or $c.RepairShares)){'RepairNetwork'}else{'Network'}
   Start-Probe $script:networkSlot $op 10
  }else{$script:networkResult=@{Summary=@{NAS='Uit'};Lines=@()}}
  $script:scanTimer.Start()
 }catch{Show-ScanFailure}
}
function Receive-Scan {
 if(!$script:busy -or $script:receiving){return}
 $script:receiving=$true
 try{
  if(!$script:localResult){$script:localResult=Receive-Probe $script:localSlot}
  if(!$script:networkResult){$script:networkResult=Receive-Probe $script:networkSlot}
  if(!$script:localResult){return}
  if(!$script:networkResult){
   if(!$script:partial){
    $script:partial=$true
    $script:notice='Lokale controle klaar. Wachten op netwerkstations…'
    if($script:livePanel -and !$script:localResult.Failure){
     $partialHealth=$script:localResult.Summary
     $partialHealth.NAS='?'
     $partialRows=@(Get-DashboardRows $c $partialHealth (Read-LocalStatus 'Mapcontrole-status.json') (Read-LocalStatus 'UpdateStatus.json'))
     Set-DashboardRows $script:livePanel $partialRows
    }
    Update-Dashboard
   }
   return
  }
  $script:scanTimer.Stop()
  $script:partial=$false
  if([IO.File]::GetLastWriteTimeUtc($config) -ne $script:scanStamp){
   $script:busy=$false
   Scan -Auto:$script:autoScan
   return
  }
  $paused=Get-Maintenance
  if(!$paused){RotateLogs}
  $problems=@()
  $summary=$script:localResult.Summary
  $script:last=@($script:localResult.Lines|Where-Object {$_})
  if($script:localResult.Failure){
   $summary=@{USB='?';Print='?';Disk='?';Apps='?';Programs=@{}}
   $problems+="Lokale controle · $($script:localResult.Failure)"
  }
  if($script:networkResult.Failure){
   $summary.NAS='?'
   $problems+="NAS · $($script:networkResult.Failure)"
  }else{
   $summary.NAS=$script:networkResult.Summary.NAS
   $summary.Stations=$script:networkResult.Summary.Stations
   $script:last+=@($script:networkResult.Lines)
  }
  $script:failed=[bool]$problems.Count
  foreach($issue in $problems){$script:last+="WAARSCHUWING: $issue";Log $issue 'WAARSCHUWING'}
  $script:notice=if($script:failed){($problems -join '   ·   ')+'. Probeer opnieuw.'}else{'Controle afgerond.'}
  if(!$script:failed -and $summary.NAS -eq 'Fout'){
   $script:notice='Controle afgerond. Controleer de melding bij Netwerkstations.'
  }
  $folderState=Read-LocalStatus 'Mapcontrole-status.json'
  $updateState=Read-LocalStatus 'UpdateStatus.json'
  $script:dashboard=@(Get-DashboardRows $c $summary $folderState $updateState)
  if($script:missedLogEntries){
   Log 'Schrijfcontrole van het logboek.'
   if($script:missedLogEntries){$script:dashboard+=New-StatusRow 'Log' 'Logboek' 'Sluit de loglezer en controleer de schrijfrechten' 1}
  }
  $tray.Text=if($paused){"Onderhoud · $paused"}else{Get-HealthTip $summary}
  $now=Get-Date
  if(!$paused){
   try{Save-ObservedChanges $script:dashboard $updateState $now}catch{Log 'Werkplekhistorie niet beschikbaar.'}
   $quiet=Test-QuietTime $c $now
   $changes=@(Get-StatusChanges $script:alerts $script:dashboard $now $quiet|Sort-Object Level -Descending)
   if($changes.Count){
    $title=@('Hersteld','Waarschuwing','Kritiek')[$changes[0].Level]
    $icon=@('Info','Warning','Error')[$changes[0].Level]
    $message=$changes.Message -join [Environment]::NewLine
    $severity=if($changes[0].Level){'WAARSCHUWING'}else{'INFO'}
    Log $message $severity
    if($message.Length -gt 230){$message=$message.Substring(0,225)+'…'}
    $tray.ShowBalloonTip(5000,('Werkplek Manager · '+$title),$message,[Windows.Forms.ToolTipIcon]$icon)
   }
  }
  $tray.Icon=Get-TrayIcon $script:dashboard $script:failed $paused
  $script:lastCheck=$now
  $script:lastResult=$now
  $script:busy=$false
  if($script:livePanel){Set-DashboardRows $script:livePanel $script:dashboard}
  Update-Dashboard
  if($script:pendingExport){
   $script:pendingExport=$false
   Export-Report
  }
  if($script:pendingConnect){
   $automatic=$script:pendingConnect -eq 'Automatic'
   $script:pendingConnect=$null
   if(!$automatic -or !(Get-Maintenance)){Scan -Connect -Auto:$automatic}
  }
 }catch{Show-ScanFailure}finally{$script:receiving=$false}
}
function ShowStatus([switch]$Connect) {
 if($script:livePanel){[void]$script:livePanel.Activate();return}
 if($script:invalidConfig){try{LoadConfig}catch{[void][Windows.MessageBox]::Show('Open Instellingen om de configuratie te herstellen.');return}}
 Show-Dashboard $c $script:dashboard (Get-Maintenance) -Live -Connect:$Connect
}
function CheckDonation {
 if($c.DonationEnabled){
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Donation')
 }
}
function StartMissing([switch]$Manual) {
 try{LoadConfig}catch{return}
 $cameraStarted=$false
 foreach($app in $c.Apps){
  if(!$app.Enabled -or !(DependenciesReady $app)){continue}
  if(!$Manual -and (Test-LaunchBlocked $app.Path)){continue}
  $p=@(Get-WorkProcess $app.Path)
  if(!$p.Count -and (Test-Path -LiteralPath $app.Path -PathType Leaf)){
   try{
    Start-WorkProgram $app.Path -Manual:$Manual
    if($app.Name -eq $c.CameraApp){$cameraStarted=$true}
    Log "Herstel: $($app.Name)"
   }catch{Log "Herstel $($app.Name) mislukt. Controleer de startdiagnose." 'WAARSCHUWING'}
  }
 }
 if($Manual -or $cameraStarted){CheckDonation}
}
function RestartApp {
 try{LoadConfig}catch{return}
 if(!$c.Apps.Count){[void][Windows.MessageBox]::Show("Voeg eerst een programma toe via Instellingen > Programma's.");return}
 $form=New-ManagerWindow $c 'Programma herstellen' '<Border Style="{StaticResource Card}"><StackPanel><TextBlock Text="Kies een programma en sla openstaande bestanden op."/><ComboBox Name="Program"/></StackPanel></Border>' '<Button Content="Annuleren" IsCancel="True"/><Button Name="Restart" Content="Herstarten" Style="{StaticResource Primary}"/>' 680 400
 $list=$form.FindName('Program')
 $programs=@($c.Apps)
 foreach($a in $programs){[void]$list.Items.Add($a.Name)}
 if($list.Items.Count){$list.SelectedIndex=0}
 $b=$form.FindName('Restart')
 $b.Add_Click({
  if($list.SelectedIndex -lt 0){return}
  $selected=$programs[$list.SelectedIndex]
  if([Windows.Forms.MessageBox]::Show('Sla eerst alle openstaande bestanden op. Programma afsluiten en opnieuw starten?','Bevestigen','YesNo','Warning') -ne 'Yes'){return}
  try{
   LoadConfig
   $a=$c.Apps|Where-Object Name -eq $selected.Name|Select-Object -First 1
   if(!$a -or $a.Path -ne $selected.Path){throw 'Programma gewijzigd. Open dit venster opnieuw.'}
   if(!(DependenciesReady $a)){throw 'Afhankelijkheid ontbreekt'}
   if(!(Test-Path -LiteralPath $a.Path -PathType Leaf)){throw (Get-LaunchText Missing)}
   $procs=@(Get-WorkProcess $a.Path -RequireAccess)
   foreach($p in $procs){[void]$p.CloseMainWindow()}
   foreach($p in $procs){
    if(!$p.WaitForExit(5000)){throw 'Programma nog open. Sluit het handmatig. Er wordt niets geforceerd.'}
   }
   Start-WorkProgram $a.Path -Manual
   if($a.Name -eq $c.CameraApp){CheckDonation}
   $form.Close()
  }catch{Show-ManagerError $form $_.Exception.Message}
 })
 [void]$form.ShowDialog()
}
AddTrayItem 0xe9d9 'Werkplekdashboard / diagnose' {ShowStatus}
function Show-StartupReport($report,[scriptblock]$Inspect){
 $lines=@('Nog geen opstartcontrole beschikbaar.')
 if($report){
  $lines=@("Opgestart op $($report.Time)")
  if(!$report.Complete){$lines+='WAARSCHUWING  Opstartprocedure nog niet afgerond.'}
  foreach($program in $report.Programs){
   $prefix=if(!$program.Running){'WAARSCHUWING'}elseif($program.Result -eq 'Venster reageert'){'OK'}else{'INFO'}
   $attemptText=if($program.Attempts){"Startpogingen · $($program.Attempts)"}else{'Geen startopdracht'}
   $lines+="$prefix  $($program.Name) · $($program.Result) · $($program.Seconds) s · $attemptText"
  }
  if($report.Donation -and $report.Donation -ne 'Uitgeschakeld'){$lines+="Donatiemelding · $($report.Donation)"}
  if($report.Target){$lines+="$($report.Target) · $($report.Focus)"}
  if(!$report.Programs.Count){$lines+='Geen actieve opstartprogramma''s.'}
 }
 Show-ManagerReport $c 'Laatste opstartcontrole' $lines $Inspect
}
AddTrayItem 0xe81c 'Werkplekhistorie...' {Show-WorkHistory}
AddTrayItem 0xe823 'Laatste opstartcontrole...' {Show-StartupReport (Read-LocalStatus 'Opstartstatus.json')}
AddTrayItem 0xe90f 'Onderhoudsmodus...' {Show-Maintenance}
$maintenanceItem=$menu.Items[$menu.Items.Count-1]
AddTrayItem 0xe768 'Ontbrekende programma''s starten' {StartMissing -Manual;Scan}
$missingItem=$menu.Items[$menu.Items.Count-1]
AddTrayItem 0xe7c4 'Voorkeursprogramma naar voorgrond' {
 Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Focus')
}
$focusItem=$menu.Items[$menu.Items.Count-1]
AddTrayItem 0xe72c 'Programma veilig herstarten...' {RestartApp;Scan}
$restartItem=$menu.Items[$menu.Items.Count-1]
AddTrayItem 0xe839 'Net Use-toolbox...' {Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Network')}
AddTrayItem 0xe968 'Netwerkstations opnieuw verbinden' {ShowStatus -Connect}
AddTrayItem 0xe722 'Camera, printer en USB controleren' {ShowStatus}
[void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
AddTrayItem 0xe713 'Instellingen...' {Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Settings')}
AddTrayItem 0xe8b7 'Mapcontrole...' {Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Folders')}
function Open-WorkLog($viewer=(Join-Path $env:SystemRoot 'System32\notepad.exe')){
 if(Test-Path -LiteralPath $log){
  # A viewer can outlive the tray. Its current directory must not lock App.
  Start-Process -FilePath $viewer -WorkingDirectory $base -ArgumentList ('"'+$log+'"')
 }
}
AddTrayItem 0xe8a5 'Logboek openen' {Open-WorkLog}
AddTrayItem 0xe74e 'Diagnostisch ZIP exporteren' {
 $script:pendingExport=$true
 Scan
}
function Export-Report {
 try{$save=New-Object Windows.Forms.SaveFileDialog;$save.Filter='ZIP (*.zip)|*.zip';$save.FileName='Werkplek-diagnose.zip';if($save.ShowDialog() -eq 'OK'){$tmp=Join-Path $env:TEMP ([guid]::NewGuid().ToString());New-Item -ItemType Directory $tmp|Out-Null;try{$script:last|Set-Content (Join-Path $tmp 'Status.txt') -Encoding UTF8;if(Test-Path $log){Copy-Item $log $tmp};Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $save.FileName -Force}finally{Remove-Item $tmp -Recurse -Force}}}catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message)}
}
function RunUpdate($mode){Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $base 'UpdateHost.vbs')+'" '+$mode)}
[void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
AddTrayItem 0xe895 'Software-updates...' {Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $base 'Bootstrap.vbs')+'" Updates')}
AddTrayItem 0xe721 'Controleren op updates' {RunUpdate 'Check'}
AddTrayItem 0xe896 'Beschikbare update installeren' {RunUpdate 'Apply'}
AddTrayItem 0xe81c 'Updategeschiedenis' {RunUpdate 'History'}
AddTrayItem 0xe7a7 'Vorige versie herstellen...' {RunUpdate 'Rollback'}
[void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
AddTrayItem 0xe7e8 'Werkplek Manager afsluiten' {$context.ExitThread()}
if($Preview){& $Preview $menu;return}
$menu.Add_Opening({try{LoadConfig;$missingItem.Enabled=[bool]@($c.Apps|Where-Object Enabled).Count;$restartItem.Enabled=[bool]$c.Apps.Count;$menu.Renderer.Company=$c.CompanyName;$paused=Get-Maintenance;$focusItem.Enabled=(!$paused -and [bool]$c.FocusApp);$maintenanceItem.Text=if($paused){"Onderhoud $paused..."}else{'Onderhoudsmodus...'}}catch{Log 'Menu niet bijgewerkt. Controleer de instellingen.' 'WAARSCHUWING'}})
$tray.Add_DoubleClick({ShowStatus})
$timer=New-Object Windows.Forms.Timer
$timer.Interval=5000
$script:lastTick=Get-Date
$script:nextCleanup=(Get-Date).AddMinutes(1)
$script:lastUpdate=[datetime]::MinValue;$script:firstUpdate=$true;$script:updateNotice=''
$script:lastCheck=[datetime]::MinValue
function StartupBusy {
 $m=$null;$acquired=$false
 try{$m=[Threading.Mutex]::OpenExisting('Local\PasfotoWerkplek-v31-startup');try{$acquired=$m.WaitOne(0)}catch [Threading.AbandonedMutexException]{$acquired=$true};return (-not $acquired)}catch [Threading.WaitHandleCannotBeOpenedException]{return $false}finally{if($m){if($acquired){$m.ReleaseMutex()};$m.Dispose()}}
}
function Suspend-TrayWork($paused){
 if($script:pendingConnect -eq 'Automatic'){$script:pendingConnect=$null}
 if($script:busy -and $script:autoScan){
  $script:scanTimer.Stop()
  $script:busy=$false
  $script:notice='Automatische controle gepauzeerd.'
  Close-Probe $script:localSlot
  Close-Probe $script:networkSlot
  Update-Dashboard
 }
 if(!$script:busy){Close-Probe $script:localSlot;Close-Probe $script:networkSlot}
 $tray.Icon=[Drawing.SystemIcons]::Information
 $tray.Text="Onderhoud · $paused";$script:lastCheck=[datetime]::MinValue
}
function Invoke-DueCleanup([datetime]$now){
 $script:nextCleanup=$now.AddMinutes(1)
 $rulePath=Join-Path $base 'Mapcontrole.json'
 if(![IO.File]::Exists($rulePath) -or [IO.File]::Exists((Join-Path $base 'UpdateJournal.json'))){return}
 $reportPath=Join-Path $base 'Mapcontrole-status.json'
 $report=if([IO.File]::Exists($reportPath)){[IO.File]::GetLastWriteTime($reportPath)}
 $period=(Read-LocalStatus 'Mapcontrole-status.json').Minutes
 if(Test-CleanupDue $now ([IO.File]::GetLastWriteTime($rulePath)) $report $period){
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Cleanup')
 }
}
function Invoke-TrayPlan($plan,$now,$status){
 if($plan.CheckCleanup){
  try{Invoke-DueCleanup $now}catch{Log 'Mapcontrole uitgesteld. Controleer de mapregels.' 'WAARSCHUWING'}
 }
 if($plan.Notify){
  $tray.ShowBalloonTip(5000,'Werkplek Manager - Update',$status.Message,[Windows.Forms.ToolTipIcon]::Info)
  $script:updateNotice=$status.Version
 }
 if($plan.Update -and [IO.File]::Exists((Join-Path $base 'UpdatePublicKey.xml'))){
  $script:lastUpdate=$now
  try{RunUpdate $plan.Update;$script:firstUpdate=$false}
  catch{Log 'Updater kon niet starten. Controleer Software-updates.' 'WAARSCHUWING'}
 }
 if(!$plan.Scan -or (Get-Maintenance)){return}
 if($plan.Connect){Log 'Hervatting of lange timerpauze gedetecteerd'}
 Scan -Connect:$plan.Connect -Auto
 if($c.AutoRecoverMissing -and !(Get-Maintenance)){StartMissing}
}
function Invoke-TrayTick {
 if(Test-Path -LiteralPath (Join-Path $base 'UpdatePause.flag')){
  if($script:livePanel){$script:livePanel.Close()}
  $context.ExitThread()
  return
 }
 $now=Get-Date
 $previousTick=$script:lastTick
 $script:lastTick=$now
 $paused=Get-Maintenance
 if($paused){Suspend-TrayWork $paused;return}
 if(StartupBusy){return}
 try{LoadConfig}catch{
  $tray.Text='Configuratie beschadigd · Open Instellingen'
  $tray.Icon=[Drawing.SystemIcons]::Warning
  return
 }
 $status=Read-LocalStatus 'UpdateStatus.json'
 $plan=Get-TrayPlan $c $now $previousTick $script:lastCheck $script:lastUpdate $script:nextCleanup $script:busy $script:firstUpdate $status $script:updateNotice
 Invoke-TrayPlan $plan $now $status
}
$timer.Add_Tick({
 try{Invoke-TrayTick}catch{
  $tray.Icon=[Drawing.SystemIcons]::Warning
  $tray.Text='Controle onderbroken · Open het dashboard'
  Log 'Timerfout. Open het dashboard en vernieuw de controle.' 'FOUT'
 }
})
$tray.Visible=$true
try{$v=Get-ManagerVersion -Technical;$tmp=Join-Path $base ('TrayReady-'+$PID+'.tmp');@{Version=$v;Pid=$PID;Time=(Get-Date).ToString('o')}|ConvertTo-Json|Set-Content $tmp -Encoding UTF8;$rp=Join-Path $base 'TrayReady.json';if(Test-Path $rp){[IO.File]::Replace($tmp,$rp,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($tmp,$rp)}}catch{Log 'Startbevestiging mislukt. Controleer de lokale schrijfrechten.' 'FOUT'}
Log 'NotifyIcon geregistreerd; controleer ook verborgen pictogrammen (^).'
$timer.Start()
Log 'Systeemvak message loop gestart.'
[Windows.Forms.Application]::Run($context)
Log 'Systeemvak normaal afgesloten.'
}catch{Log 'FATAAL systeemvak. Start TrayDiagnose.bat.' 'FOUT';throw}
finally{
 if($script:scanTimer){$script:scanTimer.Stop();$script:scanTimer.Dispose()}
 if($script:localSlot){Close-Probe $script:localSlot}
 if($script:networkSlot){Close-Probe $script:networkSlot}
 if($timer){$timer.Stop();$timer.Dispose()};if($tray){$tray.Visible=$false;$tray.Dispose()};if($healthyIcon){$healthyIcon.Dispose()};if($menu){$menu.Dispose()};if($context){$context.Dispose()};if($owned){$mutex.ReleaseMutex()};if($mutex){$mutex.Dispose()}}
