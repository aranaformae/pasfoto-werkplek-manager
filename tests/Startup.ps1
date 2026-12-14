# Run the real startup and unlock scripts in separate 5.1 processes.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP 'StartupTrial'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $base -Force
Copy-Item (Join-Path (Split-Path $PSScriptRoot -Parent) 'src') $app -Recurse
Add-Type -ReferencedAssemblies System.Windows.Forms -OutputAssembly "$base\PWMTrial1.exe" -OutputType WindowsApplication -TypeDefinition @'
using System.Windows.Forms;
public static class TestWindow {
 [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(System.IntPtr window);
 [System.STAThread] public static void Main(){
  var form=new Form(); form.Text="PWM CI";
  var timer=new Timer(); timer.Interval=150000;
  timer.Tick+=delegate {form.Close();}; timer.Start();
  if (Application.ExecutablePath.EndsWith("PWMTrial1.exe") || Application.ExecutablePath.EndsWith("PWMTrial3.exe")){
   var prompt=new Form(); prompt.Text="digiCamControl by Duka Istvan";
   prompt.Controls.Add(new Label { Text="Open Source donation", AutoSize=true });
   prompt.FormClosed+=delegate {System.IO.File.WriteAllText(Application.ExecutablePath+".closed","OK");};
   var delay=new Timer(); delay.Interval=1500;
   delay.Tick+=delegate {delay.Stop(); prompt.Show();}; delay.Start();
  }
  if (Application.ExecutablePath.EndsWith("PWMTrial2.exe")){
   var signal=Application.ExecutablePath+".switch";
   var check=new Timer(); check.Interval=50;
   check.Tick+=delegate {
    if (!System.IO.File.Exists(signal)) return;
    check.Stop();
    var other=System.Diagnostics.Process.GetProcessesByName("PWMTrial3")[0];
    SetForegroundWindow(other.MainWindowHandle);
   };
   check.Start();
   var modal=new Timer(); modal.Interval=100;
   modal.Tick+=delegate {
    if(!System.IO.File.Exists(signal+".modal")) return;
    modal.Stop();
    var dialog=new Form(); dialog.Text="Private fixture title";
    dialog.Shown+=delegate {
     var other=System.Diagnostics.Process.GetProcessesByName("PWMTrial3")[0];
     SetForegroundWindow(other.MainWindowHandle);
     System.IO.File.WriteAllText(signal+".handle",dialog.Handle.ToInt64().ToString());
    };
    dialog.ShowDialog(form);
   };
   modal.Start();
   var shell=new Timer(); shell.Interval=50;
   shell.Tick+=delegate {
    if(!System.IO.File.Exists(signal+".shell")) return;
    System.IO.File.Delete(signal+".shell");
    SetForegroundWindow(System.Diagnostics.Process.GetProcessesByName("PWMTrial3")[0].MainWindowHandle);
   };
   shell.Start();
  }
  Application.Run(form);
 }
}
'@
$c=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$c.TrayEnabled=$false
$c.DonationEnabled=$false
$c.InitialWait=2
$c.MinStable=0
$c.CloseSeconds=1
$c.UnlockWait=30
$c.LowGB=0
$c.LowPercent=0
$c.CriticalGB=0
$c.Apps=@(foreach($i in 1..3){
 if($i -gt 1){Copy-Item "$base\PWMTrial1.exe" "$base\PWMTrial$i.exe"}
 [pscustomobject]@{Name="Trial$i";Path="$base\PWMTrial$i.exe";Enabled=$true;Dependencies=@()}
})
$c.FocusApp='Trial2'
$c.CameraApp='Trial1'
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
function Start-Trial($mode){
 Start-Process powershell.exe -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -File "'+$app+'\Pasfoto.ps1" -Mode '+$mode) -PassThru
}
function Wait-Log($pattern){
 $until=(Get-Date).AddSeconds(30)
 do{
  if((Test-Path "$base\Opstart.log") -and (Select-String -Path "$base\Opstart.log" -SimpleMatch $pattern -Quiet)){return}
  Start-Sleep -Milliseconds 100
 }while((Get-Date) -lt $until)
 throw "Missing $pattern"
}
try{
 . "$app\Beheer.ps1"
 $shellPath=Join-Path $env:SystemRoot 'explorer.exe'
 $sample=[pscustomobject]@{ProcessName='explorer';SessionId=4;MainModule=@{FileName=$shellPath}}
 if((Get-DesktopRole $sample 4) -ne 'Explorer'){throw 'Expected Windows Explorer'}
 if((Get-DesktopRole $sample 3) -ne 'Unavailable'){throw 'Foreign session accepted'}
 $sample.MainModule.FileName=Join-Path $base 'explorer.exe'
 if((Get-DesktopRole $sample 4) -ne 'Unavailable'){throw 'Wrong Explorer path accepted'}
 $sample.ProcessName='ShellExperienceHost'
 $sample.MainModule.FileName=Join-Path $env:SystemRoot 'SystemApps\ShellExperienceHost_cw5n1h2txyewy\ShellExperienceHost.exe'
 if((Get-DesktopRole $sample 4) -ne 'ShellExperienceHost'){throw 'Expected ShellExperienceHost'}
 if((Get-DesktopRole $sample 3) -ne 'Unavailable'){throw 'Foreign shell session accepted'}
 $sample.MainModule.FileName=Join-Path $base 'ShellExperienceHost.exe'
 if((Get-DesktopRole $sample 4) -ne 'Unavailable'){throw 'Wrong shell path accepted'}
 $sample.MainModule.FileName=$null
 if((Get-DesktopRole $sample 4) -ne 'Unavailable'){throw 'Missing shell path accepted'}
 $sample.ProcessName='LockApp'
 if((Get-DesktopRole $sample 4) -ne 'Locked'){throw 'Lock screen accepted'}
 $sample.ProcessName='editor'
 if((Get-DesktopRole $sample 4) -ne 'Other'){throw 'Unknown process trusted'}
 Write-Host 'Desktop identity fixtures: lock, shell, wrong path and session OK'
 # Simulated window handles. A different window of the same process is not sufficient.
 $samples=@{Count=0}
 if(Test-StableForeground ([IntPtr]11) {
  $samples.Count++
  if($samples.Count -gt 3){return [IntPtr]12}
  return [IntPtr]11
 }){throw 'Transient foreground accepted'}
 if(Test-StableForeground ([IntPtr]11) {return}){throw 'Locked desktop accepted'}
 if(!(Test-StableForeground ([IntPtr]11) {return [IntPtr]11})){throw 'Stable foreground rejected'}
 Write-Host 'Foreground sample fixtures: late switch, lock and stable window OK'
 & {
  . "$app\Opstartprogramma.ps1"
  $fake=@{Running=$false;Calls=0;Paused=$false;Allowed=$true}
  function Get-Maintenance {if($fake.Paused){return 'Test'}}
  function DependenciesReady {return $fake.Allowed}
  function Test-LaunchBlocked {return $false}
  function Get-WorkProcess {if($fake.Running){return 1}}
  function Start-WorkProgram {$fake.Calls++}
  function WaitFor {return 'Timeout'}
  $trial=Invoke-ProgramStartup $c.Apps[0] {}
  if($trial.Report.Attempts -ne (1+$c.RetryCount) -or $fake.Calls -ne $trial.Report.Attempts){throw 'Retry limit failed'}
  $fake.Calls=0
  $trial=Invoke-ProgramStartup $c.Apps[0] {param($message) if($message -like 'Nieuwe*'){$fake.Running=$true}}
  if($fake.Calls -ne 1 -or $trial.Status -ne 'ProcessOnly'){throw 'Late process started twice'}
  $fake.Paused=$true
  if(Invoke-ProgramStartup $c.Apps[0] {}){throw 'Ignored maintenance'}
  $fake.Paused=$false;$fake.Running=$false;$fake.Allowed=$false
  $trial=Invoke-ProgramStartup $c.Apps[0] {}
  if($trial.Status -ne 'Failed' -or $trial.Report.Attempts -or $fake.Calls -ne 1){throw 'Dependency ignored'}
  Write-Host 'Startup fixtures: retries, late process, maintenance and dependency OK'
 }
 $empty=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
 $empty.TrayEnabled=$false
 $empty.InitialWait=0
 $empty.CloseSeconds=1
 $empty.LowGB=0
 $empty.CriticalGB=0
 $empty.LowPercent=0
 $empty|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 $first=Start-Trial Startup
 if(!$first.WaitForExit(55000) -or $first.ExitCode -ne 0){throw 'Empty startup failed'}
 $firstReport=Get-Content "$base\Opstartstatus.json" -Raw|ConvertFrom-Json
 if(!$firstReport.Complete -or $firstReport.Programs.Count -or $firstReport.Target){throw 'Unexpected application on new workstation'}
 Write-Host 'Live startup with zero programs completed OK'
 $c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 Set-Maintenance '15'
 foreach($taskName in 'Startup','Unlock','Donation','Focus'){
  $pausedProcess=Start-Trial $taskName
  if(!$pausedProcess.WaitForExit(15000) -or $pausedProcess.ExitCode -ne 0){throw 'Maintenance task timeout'}
  Wait-Log "[$taskName] Onderhoud actief"
 }
 if(Get-Process -Name 'PWMTrial*' -ErrorAction SilentlyContinue){throw 'Program launched during maintenance'}
 Set-Maintenance Resume
 Write-Host 'Startup, unlock and donation tasks paused OK'
 $unlock=Start-Trial Unlock
 Wait-Log '[Unlock] Taak gestart.'
 $startup=Start-Trial Startup
 Wait-Log '[Startup] Wacht op'
 $duplicate=Start-Trial Startup
 Wait-Log 'Tweede opstartverzoek overgeslagen'
 Wait-Log 'Opstarttaak neemt de venstercontrole over'
 foreach($proc in $unlock,$startup,$duplicate){
  if(!$proc.WaitForExit(70000) -or $proc.ExitCode -ne 0){throw 'Task failed'}
 }
 foreach($i in 1..3){
  if(@(Get-Process -Name "PWMTrial$i").Count -ne 1){throw "Missing or duplicate app $i"}
 }
 if(Select-String -Path "$base\Opstart.log" -Pattern 'FATAAL|Startprobleem|Time-out na'){throw 'Startup error'}
 $diagnosis=Get-Content "$base\Opstartstatus.json" -Raw|ConvertFrom-Json
 if(!$diagnosis.Complete -or $diagnosis.Programs.Count -ne 3 -or $diagnosis.Donation -ne 'Uitgeschakeld' -or !$diagnosis.Focus){throw 'Incomplete startup report'}
 Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TrialDesktop {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr window,int command);
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
}
'@
 $expectedWindow=(Get-Process -Name PWMTrial2).MainWindowHandle
 if($diagnosis.Target -ne 'Trial2' -or $diagnosis.Focus -ne 'Voorgrond bevestigd' -or $expectedWindow -eq [IntPtr]::Zero -or [TrialDesktop]::GetForegroundWindow() -ne $expectedWindow){
  throw "Wrong foreground after startup: $($diagnosis.Focus)"
 }
 Write-Host 'Foreground verified against live main window after startup host exit OK'
 # Exercise the Unlock task on the runner desktop, without locking Windows itself.
 [void][TrialDesktop]::ShowWindowAsync($expectedWindow,6)
 $deadline=(Get-Date).AddSeconds(5)
 while(![TrialDesktop]::IsIconic($expectedWindow) -and (Get-Date) -lt $deadline){Start-Sleep -Milliseconds 100}
 if(![TrialDesktop]::IsIconic($expectedWindow)){throw 'Test window did not minimize'}
 $laterUnlock=Start-Trial Unlock
 if(!$laterUnlock.WaitForExit(15000) -or $laterUnlock.ExitCode -ne 0 -or ![TrialDesktop]::IsIconic($expectedWindow)){throw 'Second unlock stole focus'}
 Set-Content "$base\Foreground.txt" 'stale' -Encoding UTF8
 # Force a real foreground change after the old two-second confirmation.
 $c.UnlockWait=2
 $c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 $firstUnlock=Start-Trial Unlock
 $deadline=(Get-Date).AddSeconds(12)
 while([TrialDesktop]::GetForegroundWindow() -ne $expectedWindow -and (Get-Date) -lt $deadline){Start-Sleep -Milliseconds 50}
 if([TrialDesktop]::GetForegroundWindow() -ne $expectedWindow){throw 'Initial unlock handoff failed'}
 Start-Sleep -Milliseconds 2500
 if((Get-Content "$base\Foreground.txt" -Raw).Trim() -ne 'stale'){throw 'Premature foreground confirmation'}
 Set-Content "$base\PWMTrial2.exe.switch" 'switch'
 Wait-Log '[Unlock] Late vensterwissel naar Trial3.'
 if(!$firstUnlock.WaitForExit(40000) -or $firstUnlock.ExitCode -ne 0){throw 'Unlock focus timeout'}
 if([TrialDesktop]::IsIconic($expectedWindow) -or [TrialDesktop]::GetForegroundWindow() -ne $expectedWindow){throw 'Unlock did not restore requested foreground'}
 Wait-Log '[Unlock] Voorgrond Trial2'
 if((Get-Content "$base\Foreground.txt" -Raw).Trim() -ne ($diagnosis.Token+'|Trial2')){throw 'Wrong focus confirmation'}
 Write-Host 'Late foreground switch after unlock deadline recovered OK'
 Write-Host 'Unlock task restored minimized foreground and respected prior confirmation OK'
 foreach($program in $diagnosis.Programs){
  if(!$program.Running -or $program.Attempts -ne 1 -or $null -eq $program.Seconds){throw 'Invalid startup measurements'}
 }
 if(!@(Read-WorkEvents|Where-Object Category -eq 'Opstarten').Count){throw 'No startup history'}
 $otherDir=New-Item -ItemType Directory "$base\other"
 $otherExe=Join-Path $otherDir.FullName 'PWMTrial2.exe'
 Copy-Item "$base\PWMTrial2.exe" $otherExe
 $required=[pscustomobject]@{Dependencies=@('Trial2')}
 if(!(DependenciesReady $required)){throw 'Running dependency missed'}
 $c.Apps[1].Path=$otherExe
 if(DependenciesReady $required){throw 'Same name satisfied wrong dependency'}
 $c.Apps[1].Path="$base\PWMTrial2.exe"
 $otherProcess=Start-Process $otherExe -PassThru
 try{
  $verified=@(Get-WorkProcess $c.Apps[1].Path -RequireAccess)
  if($verified.Count -ne 1 -or $verified[0].Id -eq $otherProcess.Id){throw 'Wrong restart target'}
  if((Get-WorkProcess $otherExe -VerifiedOnly).Id -ne $otherProcess.Id){throw 'Wrong focus target'}
 }finally{if(!$otherProcess.HasExited){$otherProcess.Kill();$otherProcess.WaitForExit()};$otherProcess.Dispose()}
 Write-Host 'Same executable name in separate folders isolated OK'
 Write-Host 'Startup status, process checks and timing OK'
 Write-Host 'Unlock first, concurrent Startup and duplicate Startup: three live test windows OK'
 $c.TrayEnabled=$true
 $c.DonationEnabled=$true
 $c.MaxAppWait=8
 $c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 $idsBefore=@(Get-Process PWMTrial1,PWMTrial2,PWMTrial3|Sort-Object Id|ForEach-Object Id)
 & "$app\Tray.ps1" -Preview {
  param($popup)
  $action=$popup.Items|Where-Object Text -eq "Ontbrekende programma's starten"
  if(!$action){throw 'Missing recovery command'}
  $action.PerformClick()
  $until=(Get-Date).AddSeconds(35)
  while($script:busy -and (Get-Date) -lt $until){Receive-Scan;Start-Sleep -Milliseconds 100}
  if($script:busy -or $script:failed){throw "Scan failed $($script:notice)"}
  if($tray.Text -notmatch 'Software OK' -or $tray.Text -notmatch 'USB Uit'){throw 'Tray status after live program scan incorrect'}
  Write-Host 'Tray hover checked against three running test programs'
 }
 Wait-Log '[Donation] Sluitopdracht donatiemelding uitgevoerd.'
 $until=(Get-Date).AddSeconds(12)
 do{
  Start-Sleep -Milliseconds 300
  $donation=(Get-Content "$base\Opstartstatus.json" -Raw|ConvertFrom-Json).Donation
 }while($donation -ne 'Sluiting bevestigd' -and (Get-Date) -lt $until)
 if($donation -ne 'Sluiting bevestigd'){throw 'Donation closure not verified'}
 $idsAfter=@(Get-Process PWMTrial1,PWMTrial2,PWMTrial3|Sort-Object Id|ForEach-Object Id)
 if(($idsBefore -join ',') -ne ($idsAfter -join ',')){throw 'Tray recovery changed a running process'}
 if(!(Test-Path "$base\PWMTrial1.exe.closed") -or (Test-Path "$base\PWMTrial3.exe.closed")){throw 'Wrong donation dialog handling'}
 $null=Get-Process PWMTrial1
 Write-Host 'Only the matching camera test dialog was closed'
 # The main window is blocked by its own modal dialog. Keep the dialog open.
 Set-Content "$base\PWMTrial2.exe.switch.modal" 'open'
 $handleFile="$base\PWMTrial2.exe.switch.handle"
 $deadline=(Get-Date).AddSeconds(8)
 while(!(Test-Path $handleFile) -and (Get-Date) -lt $deadline){Start-Sleep -Milliseconds 100}
 Start-Sleep -Milliseconds 300
 $dialog=[IntPtr]([long](Get-Content $handleFile -Raw))
 if($dialog -eq [IntPtr]::Zero -or $dialog -eq $expectedWindow -or [TrialDesktop]::GetForegroundWindow() -eq $dialog){throw 'Modal foreground fixture invalid'}
 & "$app\Tray.ps1" -Preview {
  param($popup)
  $action=$popup.Items|Where-Object Text -eq 'Voorkeursprogramma naar voorgrond'
  if(!$action){throw 'Missing focus command'}
  $action.PerformClick()
 }
 Wait-Log ('[Focus] Voorgrond Trial2 '+[char]183+' Voorgrond bevestigd')
 Wait-Log 'keuze=dialoog'
 if([TrialDesktop]::GetForegroundWindow() -ne $dialog){throw 'Wrong dialog selected'}
 if(Select-String -Path "$base\Opstart.log" -SimpleMatch 'Private fixture title' -Quiet){throw 'Window title logged'}
 Write-Host 'Tray focus command selected interactive dialog over disabled owner OK'
 # Only the disposable copy simulates shell identity and a denied initial request.
 # All HWNDs, PID checks, the handoff and stability measurements remain real.
 $trialFile=Join-Path $app 'Pasfoto.ps1'
 $code=[IO.File]::ReadAllText($trialFile)
 $model=@'
if($process.ProcessName -eq 'PWMTrial3'){
 $name=if(Test-Path "$base\locked.fixture"){'LockApp'}else{(Get-Content "$base\shell.fixture" -Raw).Trim()}
 $image=if($name -eq 'ShellExperienceHost'){"$env:SystemRoot\SystemApps\ShellExperienceHost_cw5n1h2txyewy\ShellExperienceHost.exe"}else{"$env:SystemRoot\explorer.exe"}
 $role=Get-DesktopRole ([pscustomobject]@{SessionId=$process.SessionId;ProcessName=$name;MainModule=@{FileName=$image}}) $sid
}else{$role=Get-DesktopRole $process $sid}
'@
 $code=$code.Replace('$role=Get-DesktopRole $process $sid',$model).Replace('[Desk]::SetForegroundWindow($h)','$(Log "Fixture direct request";$false)')
 Set-Content $trialFile $code -Encoding UTF8
 $c.Apps=@($c.Apps|Where-Object Name -ne 'Trial3')
 $c.DonationEnabled=$false
 $c.UnlockWait=15
 $c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 foreach($identity in 'explorer','ShellExperienceHost'){
  $previousLocks=@(Select-String -Path "$base\Opstart.log" -SimpleMatch 'Vergrendelscherm actief bij ontgrendeling').Count
  Set-Content "$base\shell.fixture" $identity
  Set-Content "$base\Foreground.txt" 'stale'
  Set-Content "$base\locked.fixture" 'locked'
  Set-Content "$base\PWMTrial2.exe.switch.shell" 'switch'
  Start-Sleep -Milliseconds 500
  $shellWindow=[TrialDesktop]::GetForegroundWindow()
  if($shellWindow -eq $dialog){throw 'Shell fixture could not take foreground'}
  $trial=Start-Process wscript.exe -ArgumentList ('//B //NoLogo "'+$app+'\TaskHost.vbs" Unlock') -PassThru
  $deadline=(Get-Date).AddSeconds(20)
  do{
   Start-Sleep -Milliseconds 100
   $locks=@(Select-String -Path "$base\Opstart.log" -SimpleMatch 'Vergrendelscherm actief bij ontgrendeling')
  }while($locks.Count -le $previousLocks -and (Get-Date) -lt $deadline)
  if($locks.Count -le $previousLocks){throw 'Missed simulated lock'}
  if([TrialDesktop]::GetForegroundWindow() -ne $shellWindow -or (Get-Content "$base\Foreground.txt" -Raw).Trim() -ne 'stale'){throw 'Lock deferral failed'}
  $watch=[Diagnostics.Stopwatch]::StartNew()
  Remove-Item "$base\locked.fixture"
  while([TrialDesktop]::GetForegroundWindow() -ne $dialog -and $watch.ElapsedMilliseconds -lt 10000){Start-Sleep -Milliseconds 20}
  $firstSeen=$watch.ElapsedMilliseconds
  if($trial.HasExited -or (Get-Content "$base\Foreground.txt" -Raw).Trim() -ne 'stale'){throw 'Foreground confirmed prematurely'}
  Write-Host "Fixture $identity available to live dialog foreground: $firstSeen ms"
  if(!$trial.WaitForExit(25000) -or $trial.ExitCode -ne 0){throw 'Shell handoff timeout'}
  if([TrialDesktop]::GetForegroundWindow() -ne $dialog -or (Get-Content "$base\Foreground.txt" -Raw).Trim() -ne ($diagnosis.Token+'|Trial2')){throw 'Wrong foreground after simulated unlock'}
  if($watch.ElapsedMilliseconds-$firstSeen -lt 3700){throw 'Stability check too short'}
  $part=((Get-Content "$base\Opstart.log" -Raw) -split 'Vergrendelscherm actief bij ontgrendeling')[-1]
  $label=if($identity -eq 'explorer'){'Windows Verkenner (explorer.exe)'}else{$identity}
  $handoff="Vensterwissel vanuit $label"
  if($part.IndexOf('Fixture direct request') -lt 0 -or $part.IndexOf($handoff) -le $part.IndexOf('Fixture direct request')){throw 'Wrong activation order'}
  if(([regex]::Matches($part,'Fixture direct request')).Count -ne 1 -or ([regex]::Matches($part,'Vensterwissel vanuit')).Count -ne 1 -or $part -notmatch 'Venster vooraan na \d+ ms'){throw 'Unexpected activation or timing'}
  Write-Host "Simulated LockApp to $identity after denied request: live dialog stable for four seconds OK"
  $trial.Dispose()
 }
}finally{Get-Content "$base\Opstart.log" -ErrorAction SilentlyContinue}
