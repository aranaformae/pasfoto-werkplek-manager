# Only exercise the live dashboard against an isolated copy with artificial delays.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$original=$env:LOCALAPPDATA
try{
 $env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP 'FeedbackTrial'
 $base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
 $app=Join-Path $base 'App'
 $null=New-Item -ItemType Directory $base
 Copy-Item "$PSScriptRoot\..\src" $app -Recurse
 $fixture=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
 $fixture.NetworkShares=@([pscustomobject]@{Drive='Z:';Path='\\example.invalid\test'})
 $fixture|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 Add-Content "$app\Beheer.ps1" -Encoding UTF8 -Value @'

function Get-ShareHealth($Summary){
 Start-Sleep -Milliseconds 2400
 $Summary.NAS='OK'
 $Summary.Stations=@('Z: Verbonden')
 'OK: NAS test'
}
function CheckHealth([switch]$Basic,[hashtable]$Summary,[switch]$WithoutNetwork){
 Start-Sleep -Milliseconds 400
 $Summary.Programs=@{}
 foreach($a in $c.Apps){$Summary.Programs[$a.Name]='Actief'}
 foreach($key in 'Apps','USB','Print','Disk'){$Summary[$key]='OK'}
 $Summary.Space=@('C:\ 184 GB vrij')
 'OK: test'
}
'@
 $trial=@{Ticks=0;Children=@()}
 & "$app\Tray.ps1" -Preview {
  param($popup)
  $held=[IO.File]::Open($log,'Open','ReadWrite','None')
  try{
   Log 'Missing fixture message'
   $healthyRows=@(New-StatusRow 'Disk' 'Disk' 'Test' 0)
   if((Get-TrayIcon $healthyRows $false $false).Handle -eq $healthyIcon.Handle){throw 'Green with locked log'}
   if(!($popup.Items|Where-Object Text -eq 'Instellingen...')){throw 'Menu unavailable'}
  }finally{$held.Dispose()}
  Log 'Probe \\example.invalid\private\test'
  Log 'password=secretfixture'
  Log 'Logtest' 'WAARSCHUWING'
  $text=Get-Content -LiteralPath $log -Raw -Encoding UTF8
  if($text -match 'private|secretfixture|Missing fixture message' -or $text -notmatch 'Gemiste regels: 1' -or $text -notmatch '\[WAARSCHUWING\] \[Tray\] Logtest'){throw 'Log recovery, privacy or format failed'}
  Write-Host 'Locked log, warning icon, redaction and recovery OK'
  $bitmap=$healthyIcon.ToBitmap()
  try{
   $green=$bitmap.GetPixel(16,6)
   $white=$bitmap.GetPixel(14,22)
   if($green.G -le $green.R -or $green.G -le $green.B -or $white.R -lt 220){throw 'Green check artwork failed'}
   $bitmap.Save("$targetDir\gezond.png",[Drawing.Imaging.ImageFormat]::Png)
  }finally{$bitmap.Dispose()}
  foreach($level in -1,0,1,2){
   $testRows=@(New-StatusRow Disk Disk Test $level)
   $icon=Get-TrayIcon $testRows $false $false
   if(($icon.Handle -eq $healthyIcon.Handle) -ne ($level -eq 0)){throw "Wrong status icon for $level"}
   if((Get-TrayIcon $testRows $false $true).Handle -eq $healthyIcon.Handle){throw 'Green during maintenance'}
  }
  & {
   function Get-MpComputerStatus($ErrorAction,$WarningAction){return $mockStatus}
   $mockStatus=@{AntivirusEnabled=$true;RealTimeProtectionEnabled=$true;SmartAppControlState='Off'}
   $memory=@{}
   $normal=@(Get-ProtectionRows)
   $null=Get-StatusChanges $memory $normal (Get-Date) $false
   if((Get-TrayIcon $normal $false $false).Handle -eq $healthyIcon.Handle){throw 'Missing security warning'}
   foreach($state in 'Off','Eval','On','Unknown'){
    $mockStatus.SmartAppControlState=$state
    $info=@(Get-ProtectionRows $false)
    if($info[1].Value -notmatch 'telt niet mee' -or (Get-TrayIcon $info $false $false).Handle -ne $healthyIcon.Handle){throw "Informational status failed $state"}
    if(@(Get-StatusChanges $memory $info (Get-Date) $false).Count -or $memory.ContainsKey('SmartAppControl')){throw 'Spurious recovery'}
   }
   $mockStatus.RealTimeProtectionEnabled=$false
   if((Get-TrayIcon @(Get-ProtectionRows $false) $false $false).Handle -ne [Drawing.SystemIcons]::Warning.Handle){throw 'Defender warning lost'}
   Write-Host 'Smart App Control informational mode and Defender warning OK'
  }
  Show-Dashboard $c @() '' -Live -Inspect {
   param($panel)
   # Use the same modal WPF dispatcher loop as the tray in production.
   $refresh=$panel.FindName('Refresh')
   $activity=$panel.FindName('Activity')
   $message=$panel.FindName('ActionText')
   $beat=[Windows.Threading.DispatcherTimer]::new()
   $beat.Interval=[TimeSpan]::FromMilliseconds(75)
   $trial.Pass=1
   $trial.Start=$true
   $beat.Add_Tick({
    try{
     $pass=$trial.Pass
     if($trial.Start){
      $trial.Start=$false
      if($pass -gt 1){
       if($pass -eq 3){
        Scan -Auto
        if($networkSlot.Action -ne 'RepairNetwork'){throw 'Periodic repair not requested'}
       }else{Press-Button $panel Refresh}
       if(!$panel.FindName('Checks').Children.Count){throw 'Last result vanished'}
      }
     if($refresh.IsEnabled -or !$activity.IsIndeterminate -or !$message.Text){throw "Missing click feedback $($message.Text)"}
     $trial.Children+=@($localSlot.Process.Id,$networkSlot.Process.Id)
     Scan
     if($localSlot.Calls -ne $pass){throw 'Duplicate or lost local scan'}
     if($pass -eq 3){Scan -Auto -Connect}
     if($pass -eq 2){$networkSlot.Seconds=1;Render-Page $panel 'vernieuwen'}
     $trial.Ticks=0
     $trial.Limit=(Get-Date).AddSeconds(18)
     $trial.PartialSeen=$false
     }
     if(!$refresh.IsEnabled -and (Get-Date) -lt $trial.Limit){
      $trial.Ticks++
      if($message.Text -match 'Wachten op netwerkstations'){$trial.PartialSeen=$true}
      return
     }
     if(!$refresh.IsEnabled -or $activity.IsIndeterminate -or $trial.Ticks -lt 3){throw "Incomplete pass $pass, ticks $($trial.Ticks), state $($message.Text)"}
     if($pass -eq 2){
      if($message.Text -notmatch 'Tijdslimiet' -or $tray.Text -notmatch 'NAS \?'){throw 'Missing timeout feedback'}
     }elseif(!$trial.PartialSeen -or $message.Text -notmatch 'afgerond' -or $tray.Text -notmatch 'NAS OK'){throw "No recovery or partial progress $($message.Text)"}
     if(($tray.Icon.Handle -eq $healthyIcon.Handle) -ne ($pass -ne 2)){throw 'Live icon did not follow timeout and recovery'}
     if($pass -eq 3){
      if($localSlot.Calls -ne 4 -or $networkSlot.Action -ne 'RepairNetwork' -or !$autoScan -or $pendingConnect){throw 'Deferred automatic reconnect became a manual request'}
      Write-Host 'Deferred network recovery retained automatic mode OK'
     }
     if($pass -eq 3){Write-Host 'Green check artwork, warning, maintenance, timeout and recovery OK';$trial.Done=$true;$panel.Close();return}
     $trial.Pass++
     $trial.Start=$true
    }catch{$trial.Error=$_.Exception.Message;$panel.Close()}
   })
   $beat.Start()
   try{[void]$panel.ShowDialog()}finally{$beat.Stop()}
   if(!$trial.Done){throw "Live dashboard failed $($trial.Error)"}
  }
  Scan
  $localSlot.Process.Kill()
  $deadline=(Get-Date).AddSeconds(15)
  while($busy -and (Get-Date) -lt $deadline){Receive-Scan;Start-Sleep -Milliseconds 100}
  if($busy -or !$failed -or $tray.Icon.Handle -eq $healthyIcon.Handle){throw 'Aborted scan did not warn'}
  Scan
  $deadline=(Get-Date).AddSeconds(15)
  while($busy -and (Get-Date) -lt $deadline){Receive-Scan;Start-Sleep -Milliseconds 100}
  if($busy -or $failed -or $tray.Icon.Handle -ne $healthyIcon.Handle){throw 'Interrupted probe did not recover'}
  Write-Host 'Interrupted probe and subsequent healthy retry OK'
 }
 Start-Sleep -Milliseconds 500
 foreach($child in $trial.Children){if(Get-Process -Id $child -ErrorAction SilentlyContinue){throw 'Orphaned helper'}}
 Write-Host 'Responsive dashboard: input loop, immediate progress, cached rows, timeout, retry and disposal OK'
}finally{$env:LOCALAPPDATA=$original}
