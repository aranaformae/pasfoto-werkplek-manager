param([ValidateSet('Startup','Unlock','Donation')][string]$Mode='Startup')
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
New-Item -ItemType Directory -Path $base -Force | Out-Null
$log=Join-Path $base 'Opstart.log'
function Log($s){try {Add-Content -LiteralPath $log -Value ('[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Mode,$s)}catch{} }
$mutex=New-Object System.Threading.Mutex($false,'Local\PasfotoWerkplek-v31-startup')
# A second Startup should exit, but an earlier Unlock must not suppress Startup.
$startupGate=[Threading.Mutex]::new($false,'Local\PasfotoWerkplek-startup-instance')
$ownsGate=$false
$owned=$false
try {
 if($Mode -eq 'Startup'){
  try{$ownsGate=$startupGate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$ownsGate=$true}
  if(!$ownsGate){Log 'Tweede opstartverzoek overgeslagen.';return}
 }
 try{
  $owned=$mutex.WaitOne(0)
  if(!$owned){
   Log 'Wacht op de actieve taak voor opstarten, ontgrendelen of bijwerken.'
   $owned=$mutex.WaitOne(120000)
  }
 }catch [Threading.AbandonedMutexException]{$owned=$true}
 if(!$owned){Log 'Time-out na 120 seconden. Start zo nodig App\Start.vbs.';exit 1}
. (Join-Path $PSScriptRoot 'Beheer.ps1')
try{$c=Read-WorkConfig (Join-Path $PSScriptRoot 'config.json')}catch{
 Log 'Configuratie ongeldig. Open Instellingen voor herstel.'
 if($Mode -eq 'Startup'){Add-Type -AssemblyName PresentationFramework;[void][Windows.MessageBox]::Show('Configuratie ongeldig. Kies Instellingen via het systeemvak voor herstel.')}
 return
}
if((Get-Maintenance)){Log 'Onderhoud actief. Automatische taak overgeslagen.';return}
Log 'Taak gestart.'
$sid=(Get-Process -Id $PID).SessionId
$boot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
$token="$boot|$sid"
$marker=Join-Path $base 'Foreground.txt'
# One confirmation per startup and configured target. A login can reuse a session ID.
$focusToken="$token|$($c.FocusApp)"
if($Mode -eq 'Startup'){
 try{if([IO.File]::Exists($marker)){[IO.File]::Delete($marker)}}catch{Log 'Vorige voorgrondstatus kon niet worden gewist.'}
}
function DoneFocus {
 try{return ([IO.File]::Exists($marker) -and [IO.File]::ReadAllText($marker).Trim() -eq $focusToken)}
 catch{return $false}
}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,UIAutomationClient,UIAutomationTypes
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class Desk {
[DllImport("user32.dll", SetLastError=true)] public static extern IntPtr OpenInputDesktop(uint f,bool i,uint a);
[DllImport("user32.dll", SetLastError=true)] public static extern bool GetUserObjectInformation(IntPtr h,int n,System.Text.StringBuilder b,int l,out int r);
[DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
[DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h,int n);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
[DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
[StructLayout(LayoutKind.Sequential)] struct NativeMessage { public IntPtr hwnd; public uint id; public IntPtr w,l; public uint time; public int x,y; public uint reserved; }
[DllImport("user32.dll")] static extern bool PeekMessage(out NativeMessage message,IntPtr window,uint first,uint last,uint flags);
[DllImport("user32.dll")] static extern bool AttachThreadInput(uint caller,uint other,bool attach);
[DllImport("user32.dll")] static extern IntPtr SetActiveWindow(IntPtr window);
[DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr window);
[DllImport("user32.dll")] static extern bool IsHungAppWindow(IntPtr window);
[DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr window);
static int transferring;
public static string Transfer(IntPtr front,uint owner,IntPtr target,uint destination) {
 if(System.Threading.Interlocked.Exchange(ref transferring,1)!=0) return "Nog bezig";
 string result="Venster gewijzigd";
 // Keep the host dispatcher independent of the other application's message queue.
 var worker=new System.Threading.Thread(delegate() {
  try {
   NativeMessage message;
   PeekMessage(out message,IntPtr.Zero,0,0,0);
   uint current=GetCurrentThreadId(), pid;
   uint other=GetWindowThreadProcessId(front,out pid);
   if(other==0 || owner!=pid || GetForegroundWindow()!=front || IsHungAppWindow(front)) return;
   uint targetThread=GetWindowThreadProcessId(target,out pid);
   if(targetThread==0 || destination!=pid || !IsWindowEnabled(target) || IsHungAppWindow(target)) return;
   if(!AttachThreadInput(current,other,true)){ result="Bron niet beschikbaar"; return; }
   try {
    if(GetForegroundWindow()!=front) return;
    if(!AttachThreadInput(current,targetThread,true)){ result="Doel niet beschikbaar"; return; }
    try {
     BringWindowToTop(target);
     SetActiveWindow(target);
     result=SetForegroundWindow(target) ? "Aangevraagd" : "Geweigerd";
    } finally { AttachThreadInput(current,targetThread,false); }
   } finally { AttachThreadInput(current,other,false); }
  } finally { System.Threading.Interlocked.Exchange(ref transferring,0); }
 });
 worker.IsBackground=true;
 worker.Start();
 return worker.Join(350) ? result : "Wachttijd verstreken";
}
}
'@
function Unlocked {
 $h=[Desk]::OpenInputDesktop(0,$false,1);if($h -eq [IntPtr]::Zero){return $false}
 try{$b=New-Object Text.StringBuilder 256; $n=0; if([Desk]::GetUserObjectInformation($h,2,$b,512,[ref]$n)){return ($b.ToString() -eq 'Default')};return $false}finally{[void][Desk]::CloseDesktop($h)}
}
$statusPath=Join-Path $base 'Opstartstatus.json'
$script:startupReport=$null
if($Mode -eq 'Startup'){
 $script:startupReport=[pscustomobject]@{
  Token=$token;Time=(Get-Date).ToString('dd-MM-yyyy HH:mm:ss');Complete=$false
  Programs=@();Donation='Niet gecontroleerd';Focus='Niet bevestigd';Target=$c.FocusApp
 }
}elseif(Test-Path -LiteralPath $statusPath){
 try{
  $oldReport=Get-Content -LiteralPath $statusPath -Raw|ConvertFrom-Json
  if($oldReport.Token -eq $token){$script:startupReport=$oldReport}
 }catch{Log 'Vorige opstartstatus onleesbaar.'}
}
function Save-StartupReport {
 if(!$script:startupReport){return}
 try{
  $tmp=$statusPath+'.'+$PID+'.tmp'
  $script:startupReport|ConvertTo-Json -Depth 6|Set-Content -LiteralPath $tmp -Encoding UTF8
  if([IO.File]::Exists($statusPath)){[IO.File]::Replace($tmp,$statusPath,[System.Management.Automation.Language.NullString]::Value)}
  else{[IO.File]::Move($tmp,$statusPath)}
 }catch{Log 'Opstartstatus kon niet worden opgeslagen.'}
}
if($Mode -eq 'Startup'){Save-StartupReport}
function Popup {
 $outcome=Invoke-DonationCheck
 if($script:startupReport){
  $script:startupReport.Donation=if(!$c.DonationEnabled){'Uitgeschakeld'}
   elseif($outcome -eq 'Deferred'){'Uitgesteld tot ontgrendeling'}
   elseif($outcome -ne 'OK'){'Niet bevestigd'}
   elseif($script:closedVerified){'Sluiting bevestigd'}
   elseif($script:startupReport.Donation -eq 'Sluiting bevestigd'){'Sluiting bevestigd'}
   else{'Geen melding aangetroffen'}
 }
 return $outcome
}
function Invoke-DonationCheck {
 if((Get-Maintenance)){return 'Paused'}
 $script:dialogClosed=$false
 if(-not $c.DonationEnabled){return 'OK'}
 if(-not (Unlocked)){return 'Deferred'}
 try{
 $ids=@(Get-WorkProcess -VerifiedOnly ($c.Apps | Where-Object Name -eq $c.CameraApp | Select-Object -First 1).Path | Select-Object -ExpandProperty Id)
 $root=[System.Windows.Automation.AutomationElement]::RootElement
 $condition=New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty,'digiCamControl by Duka Istvan')
 $unresolved=$false
 foreach($w in $root.FindAll([System.Windows.Automation.TreeScope]::Children,$condition)){
 if($w.Current.ProcessId -notin $ids){continue}
 $names=@($w.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)|ForEach-Object {$_.Current.Name}) -join ' '
 $pat=$null
 if($names -match 'Open\s+Source' -and $names -match 'donat(e|ion)|PayPal' -and $w.TryGetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern,[ref]$pat)){$pat.Close()
  Log 'Sluitopdracht donatiemelding uitgevoerd.'
  Start-Sleep -Milliseconds 200
  $left=@($root.FindAll([System.Windows.Automation.TreeScope]::Children,$condition)|Where-Object {$_.Current.ProcessId -in $ids})
  if($left.Count){$unresolved=$true}else{$script:dialogClosed=$true;$script:closedVerified=$true}}else{$unresolved=$true}
 }
 if($unresolved){return 'Unresolved'};return 'OK'
 }catch{Log "Donatiecontrole: $_";return 'Unresolved'}
}
function Get-FrontProgram {
 [uint32]$frontId=0
 [void][Desk]::GetWindowThreadProcessId([Desk]::GetForegroundWindow(),[ref]$frontId)
 foreach($program in $c.Apps){
  if($frontId -in @(Get-WorkProcess -VerifiedOnly $program.Path | Select-Object -ExpandProperty Id)){return $program.Name}
 }
 return 'ander venster'
}
function Set-FocusResult($message){
 if($script:startupReport){
  $script:startupReport.Focus=$message
  $script:startupReport.Target=$c.FocusApp
 }
 if($script:focusMessage -ne $message){Log "Voorgrond $($c.FocusApp) · $message";$script:focusMessage=$message}
}
function FocusPhotos {
 if(!$c.FocusApp){return $true}
 if((Get-Maintenance) -or !(Unlocked)){return $false}
 $target=$c.Apps|Where-Object {$_.Enabled -and $_.Name -eq $c.FocusApp}|Select-Object -First 1
 if(!$target){Set-FocusResult 'Geen actief programma met deze naam';return $false}
 $found=$false
 foreach($a in @(Get-WorkProcess -VerifiedOnly $target.Path)){
  try{
   $a.Refresh()
   $h=$a.MainWindowHandle
   if($h -eq [IntPtr]::Zero -or !$a.Responding){continue}
   $found=$true
   if([Desk]::IsIconic($h)){[void][Desk]::ShowWindowAsync($h,9)}
   # Hand off while the startup window is still visible, then verify after hiding it.
   if([Desk]::GetForegroundWindow() -ne $h){
    [void][Desk]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 200
   }
   if($Mode -eq 'Startup' -and $w.IsVisible){$w.Hide();Pump}
   if([Desk]::GetForegroundWindow() -ne $h -and (Unlocked) -and !(Get-Maintenance)){
    $sh=New-Object -ComObject WScript.Shell
    [void]$sh.AppActivate($a.Id)
    Start-Sleep -Milliseconds 200
   }
   if([Desk]::GetForegroundWindow() -ne $h -and (Unlocked) -and !(Get-Maintenance)){
    # Only hand off from a verified, enabled program in this workstation's list.
    $front=[Desk]::GetForegroundWindow()
    [uint32]$ownerId=0
    [void][Desk]::GetWindowThreadProcessId($front,[ref]$ownerId)
    foreach($other in $c.Apps){
     if(!$other.Enabled -or $other.Name -eq $target.Name){continue}
     if($ownerId -in @(Get-WorkProcess -VerifiedOnly $other.Path | Select-Object -ExpandProperty Id)){
      $transfer=[Desk]::Transfer($front,$ownerId,$h,$a.Id)
      Log "Vensterwissel · $transfer"
      Start-Sleep -Milliseconds 200
      break
     }
    }
   }
   $confirmed=Test-StableForeground $h {
    if(!(Unlocked) -or (Get-Maintenance)){return}
    $a.Refresh()
    if($a.HasExited -or $a.MainWindowHandle -ne $h -or [Desk]::IsIconic($h)){return}
    return [Desk]::GetForegroundWindow()
   }
   if(!$confirmed){
    if(Unlocked){Set-FocusResult ('Hoofdvenster niet stabiel vooraan. Voorgrond · '+(Get-FrontProgram))}
    else{Set-FocusResult 'Uitgesteld tot ontgrendeling'}
    continue
   }
   Set-FocusResult 'Voorgrond bevestigd'
   try{Set-Content -LiteralPath $marker -Value $focusToken -Encoding UTF8}catch{Log 'Voorgrondstatus kon niet worden opgeslagen.'}
   return $true
  }catch{Set-FocusResult 'Venstercontrole onderbroken'}
 }
 if(!$found){Set-FocusResult 'Geen reagerend hoofdvenster gevonden'}
 return $false
}
if($Mode -eq 'Donation'){
 if(!$c.DonationEnabled){return}
 # The splash screen can precede the donation window. Do not steal focus.
 $until=(Get-Date).AddSeconds([Math]::Max(5,[Math]::Min(30,[int]$c.MaxAppWait)))
 do{
  try{$free=$startupGate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$free=$true}
  if(!$free){return}
  $startupGate.ReleaseMutex()
  if(!(Unlocked)){Log 'Donatiecontrole uitgesteld tot ontgrendeling.';return}
  $result=Popup
  if($script:dialogClosed){return}
  Start-Sleep -Milliseconds 500
 }while((Get-Date) -lt $until)
 Log 'Geen veilig herkenbare donatiemelding gevonden.'
 return
}
if($Mode -eq 'Unlock'){
 if(!$c.FocusApp -and !$c.DonationEnabled){return}
 if(DoneFocus){$null=Popup;return}
 $end=(Get-Date).AddSeconds($c.UnlockWait)
 do {
  # Startup performs the same popup and focus checks after launching the apps.
  try{$free=$startupGate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$free=$true}
  if(!$free){Log 'Opstarttaak neemt de venstercontrole over.';return}
  $startupGate.ReleaseMutex()
  if(Unlocked){$r=Popup;if($r -eq 'OK' -and (FocusPhotos)){return}};Start-Sleep -Milliseconds 500}while((Get-Date) -lt $end)
 Log 'Ontgrendeling: donatiecontrole of focus niet bevestigd; volgende ontgrendeling probeert opnieuw.';return
}
 $c.Apps=@($c.Apps | Where-Object {$_.Enabled -ne $false})
 RotateLogs
 [xml]$x=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Pasfoto.xaml') -Raw
$reader=New-Object System.Xml.XmlNodeReader $x
try{$w=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
$w.FindName('VersionLabel').Text='Automatisch werkplekbeheer   |   v'+(Get-ManagerVersion)
$ui=@{};foreach($n in 'Headline','Status','Progress','Percent','Rows','Countdown','Details','Skip'){$ui[$n]=$w.FindName($n)}
if(-not [string]::IsNullOrWhiteSpace([string]$c.CompanyName)){$w.FindName('CompanyName').Text=[string]$c.CompanyName}
if($c.LogoPath -and (Test-Path -LiteralPath $c.LogoPath)){try{$w.FindName('Logo').Source=[Windows.Media.Imaging.BitmapImage]::new([uri]$c.LogoPath);$w.FindName('Logo').Visibility='Visible'}catch{Log 'Logo niet leesbaar'}}
if(!$c.Apps.Count){$ui.Status.Text='De werkplek wordt gecontroleerd.'}
$rows=@();$labels=@('Schijfruimte controleren','Windows voorbereiden')+@($c.Apps|ForEach-Object {$_.Name})+@('Werkplek afronden')
foreach($label in $labels){$b=New-Object Windows.Controls.Border;$b.Background='White';$b.CornerRadius=6;$b.Padding=10;$b.Margin='0,0,0,6';$s=New-Object Windows.Controls.StackPanel;$t=New-Object Windows.Controls.TextBlock;$t.Text=$label;$t.FontWeight='SemiBold';$d=New-Object Windows.Controls.TextBlock;$d.Text='Wachten';$d.Foreground='#777777';$d.TextWrapping=[System.Windows.TextWrapping]::Wrap;[void]$s.Children.Add($t);[void]$s.Children.Add($d);$b.Child=$s;[void]$ui.Rows.Children.Add($b);$rows+=,$d}
$script:skip=$false;$script:finished=$false;$script:warn=0
$ui.Skip.Add_Click({$script:skip=$true})
$w.Add_PreviewKeyDown({param($sender,$e) if($e.Key -eq 'Space'){$script:skip=$true;$e.Handled=$true}})
$w.Add_Closing({param($sender,$e)$e.Cancel=$true;if($script:finished){$script:skip=$true}})
function Pump { $frame=New-Object Windows.Threading.DispatcherFrame;$cb=[Windows.Threading.DispatcherOperationCallback]{param($f)$f.Continue=$false;return $null};[void]$w.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background,$cb,$frame);[Windows.Threading.Dispatcher]::PushFrame($frame) }
function Say($i,$s,$color='#555555'){ $rows[$i].Text=$s;$rows[$i].Foreground=$color;$ui.Details.AppendText("$s`r`n");$ui.Details.ScrollToEnd();Log "$($labels[$i]): $s";Pump }
function Warn($i,$s){$script:warn++;Say $i $s '#B45D00'}
function Progress($n){$ui.Progress.Maximum=$labels.Count;$ui.Progress.Value=$n;$ui.Percent.Text=('{0:0}%' -f (100*$n/$labels.Count));Pump}
function WaitFor([int]$seconds,[scriptblock]$test){$script:skip=$false;$sw=[Diagnostics.Stopwatch]::StartNew();do{Pump;if($script:skip){return 'Skipped'};if(& $test){return 'Ready'};$ui.Countdown.Text=('Maximaal {0} sec. wachten - SPATIE om over te slaan' -f [Math]::Max(0,[Math]::Ceiling($seconds-$sw.Elapsed.TotalSeconds)));Start-Sleep -Milliseconds 250}while($sw.Elapsed.TotalSeconds -lt $seconds);return 'Timeout'}
function Wait-StartupProbe($operation,$seconds){
 $slot=@{}
 $script:skip=$false
 try{
  Start-Probe $slot $operation $seconds
  do{
   $left=[Math]::Max(0,[Math]::Ceiling($seconds-$slot.Clock.Elapsed.TotalSeconds))
   $ui.Countdown.Text="Maximaal $left sec. wachten - SPATIE om over te slaan"
   Pump
   if($script:skip){return 'INFO: Controle overgeslagen'}
   $answer=Receive-Probe $slot
   if(!$answer){Start-Sleep -Milliseconds 80}
  }until($answer)
  if($answer.Failure){return "WAARSCHUWING: $operation - $($answer.Failure)"}
  return $answer.Lines
 }catch{return "WAARSCHUWING: $operation niet beschikbaar"}
 finally{Close-Probe $slot;$ui.Countdown.Text=''}
}
$w.Show();Pump
try{
 $disks=@(Get-WorkDiskRows $c)
 $msgs=if($disks.Count){$disks.Text}else{'Geen lokale schijf beschikbaar'}
 $critical=2 -in $disks.Level
 $bad=1 -in $disks.Level
 if($critical){$script:warn++;Say 0 ($msgs -join ' | ') '#B91C1C'}elseif($bad -or !$msgs.Count){Warn 0 ($msgs -join ' | ')}else{Say 0 ($msgs -join ' | ') '#21844A'}
}catch{Warn 0 "Schijfcontrole mislukt: $_"};Progress 1
Say 1 'Windows voorbereiden';$r=WaitFor $c.InitialWait {$false};if((Get-Maintenance)){return};
$networkChecks=@()
if(@($c.NetworkShares).Count){
 Say 1 'Netwerkstations verbinden en controleren…'
 $networkChecks=@(Wait-StartupProbe StartupNetwork 5)
}
if($networkChecks -match '^WAARSCHUWING'){Say 1 'Controleer de netwerkstations' '#B45D00'}
elseif($networkChecks -match 'overgeslagen' -or $r -eq 'Skipped'){Say 1 'Overgeslagen'}
else{Say 1 'Gereed' '#21844A'}
Progress 2
for($i=0;$i -lt $c.Apps.Count;$i++){
 $app=$c.Apps[$i];$row=$i+2
 $watch=[Diagnostics.Stopwatch]::StartNew()
 $attempts=0
 $r='Failed'
 $startIssue=$null
 try{if(!(DependenciesReady $app)){throw 'Afhankelijkheid niet beschikbaar; controleer instellingen'};if(@(Get-WorkProcess $app.Path).Count -eq 0){if(!(Test-Path -LiteralPath $app.Path -PathType Leaf)){throw 'Programmabestand ontbreekt'};if((Get-Maintenance)){return};if(Test-LaunchBlocked $app.Path){throw (Get-LaunchText (Read-LaunchCode $app.Path))};$attempts++;Start-WorkProgram $app.Path;Say $row 'Programma wordt gestart'}else{Say $row 'Al actief; niet opnieuw gestart'}
 $script:stable=$null;$script:popupResult='Deferred'
 $r=WaitFor $c.MaxAppWait {
 if($app.Name -eq $c.CameraApp){$script:popupResult=Popup}
 $ready=$false;foreach($pr in @(Get-WorkProcess $app.Path)){try{$pr.Refresh();if((!(Unlocked)) -or ($pr.MainWindowHandle -ne [IntPtr]::Zero -and $pr.Responding)){$ready=$true}}catch{}}
 if($app.Name -eq $c.CameraApp -and $script:popupResult -eq 'Unresolved'){$ready=$false}
 if($ready){if($null -eq $script:stable){$script:stable=Get-Date};return (((Get-Date)-$script:stable).TotalSeconds -ge $c.MinStable)};$script:stable=$null;return $false
 }
 if($r -eq 'Timeout' -and @(Get-WorkProcess $app.Path).Count -eq 0){for($retry=0;$retry -lt $c.RetryCount;$retry++){Say $row ('Nieuwe startpoging '+($retry+1));if((Get-Maintenance)){return};if(Test-LaunchBlocked $app.Path){throw (Get-LaunchText (Read-LaunchCode $app.Path))};$attempts++;Start-WorkProgram $app.Path;$r=WaitFor $c.MaxAppWait {@(Get-WorkProcess $app.Path).Count -gt 0};if($r -ne 'Timeout'){break}};if($r -eq 'Ready'){$r='ProcessOnly'}}
 if($r -eq 'ProcessOnly'){Warn $row 'Proces na herstart actief; venster nog niet bevestigd'}elseif($r -eq 'Ready'){if(Unlocked){Say $row 'Reagerend venster gedetecteerd' '#21844A'}else{Say $row 'Proces actief; venstercontrole bij ontgrendeling beperkt' '#555555'}}elseif($r -eq 'Skipped'){Warn $row 'Wachttijd overgeslagen; gereedheid niet bevestigd'}else{Warn $row 'Gereedheid niet tijdig bevestigd'}
 }catch{$r='Failed';$startIssue=$_.Exception.Message;Warn $row "Startprobleem: $_"}
 $watch.Stop()
 $observed=@(Get-WorkProcess $app.Path).Count -gt 0
 $outcome=if(!$observed -and $startIssue){$startIssue}elseif(!$observed){'Niet actief'}elseif($r -eq 'Ready' -and (Unlocked)){'Venster reageert'}elseif($r -eq 'Skipped'){'Controle overgeslagen'}else{'Proces actief, venster niet bevestigd'}
 $script:startupReport.Programs+=[pscustomobject]@{Name=$app.Name;Attempts=$attempts;Seconds=[Math]::Round($watch.Elapsed.TotalSeconds,1);Result=$outcome;Running=$observed}
 Save-StartupReport
 Progress ($row+1)
}
if(Unlocked){$pr=Popup;if($pr -eq 'Unresolved'){Warn ($labels.Count-1) 'Donatiemelding niet veilig gesloten'}}
foreach($a in $c.Apps){if(@(Get-WorkProcess $a.Path).Count -eq 0){$script:warn++;Log "Niet actief: $($a.Name)"}}
Say ($labels.Count-1) 'Apparaten en opslag controleren…'
try{$checks=@(Wait-StartupProbe Basic 25)+$networkChecks;foreach($check in $checks){Log $check;if($check -match '^WAARSCHUWING'){$script:warn++}}}catch{Log "Controle: $_"};Progress $labels.Count;$ui.Countdown.Text='';$script:finished=$true
if($script:warn){$ui.Headline.Text='Aandacht vereist';$ui.Status.Text='Controleer de meldingen. Details blijven beschikbaar via het systeemvak.';Say ($labels.Count-1) "$script:warn waarschuwing(en)" '#B45D00';$ui.Skip.Content='Sluiten en verdergaan';if(Unlocked){$null=WaitFor 30 {!(Unlocked) -or !$w.IsVisible}}}else{$ui.Headline.Text='Werkplek gereed';$ui.Status.Text='De opstartcontroles zijn afgerond.';Say ($labels.Count-1) 'Gereed' '#21844A';$null=WaitFor $c.CloseSeconds {$false}}
$w.Topmost=$false
if(Unlocked){
 if((Popup) -eq 'OK' -and $c.FocusApp){
  $focusWait=[Diagnostics.Stopwatch]::StartNew()
  do{
   if(FocusPhotos){break}
   if($w.IsVisible){$w.Hide();Pump}
   if(!(Unlocked) -or (Get-Maintenance)){break}
   Start-Sleep -Milliseconds 500
  }while($focusWait.Elapsed.TotalSeconds -lt 5)
  if(!(DoneFocus)){Log 'Voorgrond niet bevestigd; opnieuw bij ontgrendeling.'}
 }
}elseif($c.FocusApp){Set-FocusResult 'Uitgesteld tot ontgrendeling'}
if($w.IsVisible){$w.Hide()}
$script:startupReport.Complete=$true
if($c.TrayEnabled){try{$taskSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value;$service=New-Object -ComObject 'Schedule.Service';$service.Connect();$task=$service.GetFolder('\').GetTask("PasfotoWerkplek-Tray-$taskSid");$null=$task.Run($null);Log 'Onafhankelijke systeemvaktaak aangeroepen.'}catch{Log "Systeemvaktaak niet beschikbaar; directe start: $_";Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Tray')}};$w.Dispatcher.InvokeShutdown()
}catch{Log "FATAAL: $_";if($Mode -eq 'Startup'){try{[void][System.Windows.MessageBox]::Show($_.Exception.Message,'Werkplek Manager')}catch{}}}finally{if($owned){if($script:startupReport){
 Save-StartupReport
 if($Mode -eq 'Startup'){
  if($script:startupReport.Complete -and !$script:warn){Write-WorkEvent Startup Started 0}
  elseif($script:startupReport.Complete){Write-WorkEvent Startup Attention 1}
  else{Write-WorkEvent Startup Incomplete 1}
 }
};$mutex.ReleaseMutex()};$mutex.Dispose();if($ownsGate){$startupGate.ReleaseMutex()};$startupGate.Dispose()}
