param([ValidateSet('Startup','Unlock','Donation','Focus')][string]$Mode='Startup')
$ErrorActionPreference='Stop'
$taskClock=[Diagnostics.Stopwatch]::StartNew()
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
New-Item -ItemType Directory -Path $base -Force | Out-Null
$log=Join-Path $base 'Opstart.log'
. (Join-Path $PSScriptRoot 'Logboek.ps1')
function Log($s,$severity='INFO'){Write-WorkLog $Mode $s $severity}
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
 Log 'Configuratie ongeldig. Open Instellingen voor herstel.' 'FOUT'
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
# A confirmed unlock without a donation check needs no window interop at all.
if($Mode -eq 'Unlock' -and !$c.DonationEnabled -and (!$c.FocusApp -or (DoneFocus))){return}
if($Mode -eq 'Startup'){Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase}
if($c.DonationEnabled -and $Mode -ne 'Focus'){Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes}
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
delegate bool Visitor(IntPtr window,IntPtr data);
[DllImport("user32.dll")] static extern bool EnumWindows(Visitor visitor,IntPtr data);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
[DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window,uint command);
[DllImport("user32.dll")] static extern int GetWindowLong(IntPtr window,int index);
[DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr window,int attribute,out int value,int size);
[StructLayout(LayoutKind.Sequential)] struct Bounds { public int left,top,right,bottom; }
[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window,out Bounds rect);
public static bool Usable(IntPtr window,uint process) {
 uint id; int cloaked;
 return GetWindowThreadProcessId(window,out id)!=0 && id==process && IsWindowVisible(window)
  && IsWindowEnabled(window) && !IsHungAppWindow(window)
  && (GetWindowLong(window,-20) & 0x08000080)==0 // WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW
  && (DwmGetWindowAttribute(window,14,out cloaked,4)!=0 || cloaked==0);
}
public static IntPtr SelectWindow(uint process,out string details) {
 IntPtr best=IntPtr.Zero;
 int visible=0,disabled=0,usable=0,rank=0;
 long area=0;
 EnumWindows(delegate(IntPtr window,IntPtr data) {
  uint id;
  if(GetWindowThreadProcessId(window,out id)==0 || id!=process || !IsWindowVisible(window)) return true;
  visible++;
  if(!IsWindowEnabled(window)) disabled++;
  if(!Usable(window,process)) return true;
  Bounds rect;
  if(!GetWindowRect(window,out rect) || rect.right<=rect.left || rect.bottom<=rect.top) return true;
  IntPtr owner=GetWindow(window,4); // GW_OWNER
  int priority=2;
  if(owner!=IntPtr.Zero) {
   uint ownerPid;
   if(GetWindowThreadProcessId(owner,out ownerPid)==0 || ownerPid!=process) return true;
   priority=IsWindowEnabled(owner) ? 1 : 3;
  }
  usable++;
  long size=(long)(rect.right-rect.left)*(rect.bottom-rect.top);
  if(priority>rank || (priority==rank && size>area)){
   best=window; area=size; rank=priority;
  }
  return true;
 },IntPtr.Zero);
 details="zichtbaar="+visible+", uitgeschakeld="+disabled+", bruikbaar="+usable+", keuze="+
  (rank==3 ? "dialoog" : rank==2 ? "hoofdvenster" : rank==1 ? "nevenvenster" : "geen");
 return best;
}
static int transferring;
public static string Transfer(IntPtr front,uint owner,IntPtr target,uint destination) {
 if(System.Threading.Interlocked.Exchange(ref transferring,1)!=0) return "Nog bezig";
 string result="Voorgrond gewijzigd voor overdracht";
 // Keep the host dispatcher independent of the other application's message queue.
 var worker=new System.Threading.Thread(delegate() {
  try {
   NativeMessage message;
   PeekMessage(out message,IntPtr.Zero,0,0,0);
   uint current=GetCurrentThreadId(), pid;
   uint other=GetWindowThreadProcessId(front,out pid);
   if(other==0 || owner!=pid){result="Bronvenster verdwenen of vervangen"; return;}
   if(GetForegroundWindow()!=front) return;
   if(IsHungAppWindow(front)){result="Bron reageert niet"; return;}
   uint targetThread=GetWindowThreadProcessId(target,out pid);
   if(targetThread==0 || destination!=pid){result="Doelvenster verdwenen of vervangen"; return;}
   if(!IsWindowEnabled(target)){result="Doelvenster uitgeschakeld"; return;}
   if(IsHungAppWindow(target)){result="Doel reageert niet"; return;}
   if(!AttachThreadInput(current,other,true)){ result="Bron niet beschikbaar"; return; }
   try {
    if(GetForegroundWindow()!=front){result="Voorgrond gewijzigd tijdens overdracht"; return;}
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
 }catch{Log 'Donatiecontrole mislukt. Controleer de melding handmatig.' 'WAARSCHUWING';return 'Unresolved'}
}
function Get-FocusSource {
 $window=[Desk]::GetForegroundWindow()
 [uint32]$frontId=0
 [void][Desk]::GetWindowThreadProcessId($window,[ref]$frontId)
 $role='Unavailable'
 if($frontId){
  $process=$null
  try{
   $process=[Diagnostics.Process]::GetProcessById($frontId)
   $role=Get-DesktopRole $process $sid
  }catch{$role='Unavailable'}finally{if($process){$process.Dispose()}}
 }
 [pscustomobject]@{Window=$window;Id=$frontId;Role=$role}
}
function Get-FrontProgram($source){
 if($source.Role -eq 'Explorer'){
  return [pscustomobject]@{Name='Windows Verkenner';Enabled=$true}
 }
 if($source.Role -ne 'Other'){return}
 foreach($program in $c.Apps){
  if($source.Id -in @(Get-WorkProcess -VerifiedOnly $program.Path | Select-Object -ExpandProperty Id)){return $program}
 }
}
function Set-FocusResult($message){
 if($script:startupReport){
  $script:startupReport.Focus=$message
  $script:startupReport.Target=$c.FocusApp
 }
 if($script:focusMessage -ne $message){Log "Voorgrond $($c.FocusApp) · $message";$script:focusMessage=$message}
}
function Test-FocusDesktop {
 if(!(Unlocked)){return $false}
 $before=Get-FocusSource
 if($before.Role -eq 'Locked' -and $Mode -eq 'Unlock' -and !$script:lockLogged){
  Log 'Vergrendelscherm actief bij ontgrendeling. Wacht op bureaublad.'
  $script:lockLogged=$true
 }
 if($before.Role -in 'Locked','Unavailable'){return $false}
 if($Mode -eq 'Unlock' -and $before.Role -eq 'Explorer'){Start-Sleep -Milliseconds 50}
 else{Start-Sleep -Milliseconds 200}
 return ((Unlocked) -and [Desk]::GetForegroundWindow() -eq $before.Window)
}
function FocusPhotos {
 if(!$c.FocusApp){return $true}
 if((Get-Maintenance) -or !(Unlocked)){return $false}
 $initial=Get-FocusSource
 if($initial.Role -eq 'Locked'){
  Set-FocusResult 'Vergrendelscherm actief. Uitgesteld tot ontgrendeling'
  return $false
 }
 if($initial.Role -eq 'Unavailable'){return $false}
 $target=$c.Apps|Where-Object {$_.Enabled -and $_.Name -eq $c.FocusApp}|Select-Object -First 1
 if(!$target){Set-FocusResult 'Geen actief programma met deze naam';return $false}
 $found=$false
 foreach($a in @(Get-WorkProcess -VerifiedOnly $target.Path)){
  try{
   $a.Refresh()
   $details=''
   $h=[Desk]::SelectWindow($a.Id,[ref]$details)
   if($script:lastDetails -ne $details){
    Log "Vensterkeuze $($target.Name) · PID=$($a.Id), $details"
    $script:lastDetails=$details
   }
   if($h -eq [IntPtr]::Zero){continue}
   $found=$true
   if(!(Unlocked) -or [Desk]::GetForegroundWindow() -ne $initial.Window){return $false}
   if([Desk]::IsIconic($h)){[void][Desk]::ShowWindowAsync($h,9)}
   # On unlock go straight from a verified shell to the selected window.
   $shellFirst=$Mode -eq 'Unlock' -and $initial.Role -eq 'Explorer'
   $requested=$false
   if(!$shellFirst -and [Desk]::GetForegroundWindow() -ne $h){
    if(![Desk]::Usable($h,$a.Id)){continue}
    $requested=[Desk]::SetForegroundWindow($h)
    if($requested){Start-Sleep -Milliseconds 200}
   }
   if($Mode -eq 'Startup' -and $w.IsVisible){$w.Hide();Pump}
   if([Desk]::GetForegroundWindow() -ne $h -and (Unlocked) -and !(Get-Maintenance)){
    $source=Get-FocusSource
    if($shellFirst -and ($source.Role -ne 'Explorer' -or $source.Window -ne $initial.Window)){return $false}
    $other=Get-FrontProgram $source
    if($other -and $other.Enabled -and $source.Id -ne $a.Id -and (Unlocked) -and !(Get-Maintenance)){
     $transfer=[Desk]::Transfer($source.Window,$source.Id,$h,$a.Id)
     Log "Vensterwissel vanuit $($other.Name) · $transfer"
     if($shellFirst -and $transfer -in 'Geweigerd','Bron niet beschikbaar','Doel niet beschikbaar' -and
        (Unlocked) -and !(Get-Maintenance) -and [Desk]::GetForegroundWindow() -eq $source.Window -and [Desk]::Usable($h,$a.Id)){
      [void][Desk]::SetForegroundWindow($h)
     }
    }
   }
   # Stop waiting as soon as the foreground actually changes.
   for($tick=0;$tick -lt 10 -and [Desk]::GetForegroundWindow() -ne $h;$tick++){Start-Sleep -Milliseconds 20}
   if($Mode -eq 'Unlock' -and [Desk]::GetForegroundWindow() -eq $h -and ![Desk]::IsIconic($h)){
    Log "Venster vooraan na $($taskClock.ElapsedMilliseconds) ms vanaf taakstart. Stabiliteitscontrole gestart."
   }
   # A late window activation after unlock must invalidate the whole sample.
   $intervals=if($Mode -eq 'Unlock'){20}else{10}
   $confirmed=Test-StableForeground $h {
    if(!(Unlocked) -or (Get-Maintenance)){return}
    $a.Refresh()
    if($a.HasExited -or ![Desk]::Usable($h,$a.Id) -or [Desk]::IsIconic($h)){return}
    return [Desk]::GetForegroundWindow()
   } -intervals $intervals
   if(!$confirmed){
    if(Unlocked){
     $source=Get-FocusSource
     $active=Get-FrontProgram $source
     $label=if($active){$active.Name}elseif($source.Role -eq 'Locked'){'vergrendelscherm'}else{"ander venster (PID=$($source.Id))"}
     Set-FocusResult ('Hoofdvenster niet stabiel vooraan. Voorgrond · '+$label)
    }
    else{Set-FocusResult 'Uitgesteld tot ontgrendeling'}
    continue
   }
   if(![Desk]::Usable($h,$a.Id) -or [Desk]::GetForegroundWindow() -ne $h){continue}
   Set-FocusResult 'Voorgrond bevestigd'
   try{Set-Content -LiteralPath $marker -Value $focusToken -Encoding UTF8}catch{Log 'Voorgrondstatus kon niet worden opgeslagen.'}
   return $true
  }catch{Set-FocusResult ('Venstercontrole onderbroken · '+$_.Exception.GetBaseException().GetType().Name);return $false}
 }
 if(!$found){Set-FocusResult 'Geen reagerend hoofdvenster gevonden'}
 return $false
}
if($Mode -eq 'Focus'){
 if(!$c.FocusApp){Log 'Geen voorkeursprogramma ingesteld.';return}
 if(!(Test-FocusDesktop)){Set-FocusResult 'Bureaublad nog niet beschikbaar';return}
 if(!(FocusPhotos)){Log 'Handmatige activering niet bevestigd.' 'WAARSCHUWING'}
 return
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
  $null=Popup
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
 $lastChance=$false
 while($true){
  # Startup performs the same popup and focus checks after launching the apps.
  try{$free=$startupGate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$free=$true}
  if(!$free){Log 'Opstarttaak neemt de venstercontrole over.';return}
  $startupGate.ReleaseMutex()
  $ready=(Unlocked) -and (Popup) -eq 'OK'
  if($ready -and $c.FocusApp -and !(Test-FocusDesktop)){
   $ready=$false
   Set-FocusResult 'Bureaublad of actief venster nog niet stabiel'
  }
  if($lastChance){
   # One extra attempt only from a verified workstation application or Explorer.
   if(!$ready -or (Get-Maintenance)){break}
   $active=Get-FrontProgram (Get-FocusSource)
   if(!$active -or !$active.Enabled -or $active.Name -eq $c.FocusApp){break}
   Log "Late vensterwissel naar $($active.Name). Laatste poging voor $($c.FocusApp)."
  }
  if($ready -and (FocusPhotos)){return}
  if($lastChance){break}
  Start-Sleep -Milliseconds 500
  if((Get-Date) -ge $end){
   if(!$ready -or !$c.FocusApp -or !$c.UnlockWait){break}
   $lastChance=$true
  }
 }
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
$w.Add_PreviewKeyDown({ $e=$args[1];if($e.Key -eq 'Space'){$script:skip=$true;$e.Handled=$true}})
$w.Add_Closing({ $e=$args[1];$e.Cancel=$true;if($script:finished){$script:skip=$true}})
function Pump { $frame=New-Object Windows.Threading.DispatcherFrame;$cb=[Windows.Threading.DispatcherOperationCallback]{param($f)$f.Continue=$false;return $null};[void]$w.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background,$cb,$frame);[Windows.Threading.Dispatcher]::PushFrame($frame) }
function Say($i,$s,$color='#555555'){ $rows[$i].Text=$s;$rows[$i].Foreground=$color;$ui.Details.AppendText("$s`r`n");$ui.Details.ScrollToEnd();$level=if($color -in '#B45D00','#B91C1C'){'WAARSCHUWING'}else{'INFO'};Log "$($labels[$i]): $s" $level;Pump }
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
}catch{Warn 0 'Schijfcontrole mislukt. Controleer de lokale opslag.'};Progress 1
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
. (Join-Path $PSScriptRoot 'Opstartprogramma.ps1')
for($i=0;$i -lt $c.Apps.Count;$i++){
 $row=$i+2
 $run=Invoke-ProgramStartup $c.Apps[$i] {param($message) Say $row $message}
 if(!$run){return}
 switch($run.Status){
  'Ready' {
   if(Unlocked){Say $row 'Reagerend venster gedetecteerd' '#21844A'}
   else{Say $row 'Proces actief; venstercontrole bij ontgrendeling beperkt' '#555555'}
  }
  'ProcessOnly' {Warn $row 'Proces na herstart actief; venster nog niet bevestigd'}
  'Skipped' {Warn $row 'Wachttijd overgeslagen; gereedheid niet bevestigd'}
  'Failed' {Warn $row "Startprobleem: $($run.Issue)"}
  default {Warn $row 'Gereedheid niet tijdig bevestigd'}
 }
 $script:startupReport.Programs+=$run.Report
 Save-StartupReport
 Progress ($row+1)
}
if(Unlocked){$pr=Popup;if($pr -eq 'Unresolved'){Warn ($labels.Count-1) 'Donatiemelding niet veilig gesloten'}}
foreach($a in $c.Apps){if(@(Get-WorkProcess $a.Path).Count -eq 0){$script:warn++;Log "Niet actief: $($a.Name)"}}
Say ($labels.Count-1) 'Apparaten en opslag controleren…'
try{$checks=@(Wait-StartupProbe Basic 25)+$networkChecks;foreach($check in $checks){if($check -match '^WAARSCHUWING'){$script:warn++;Log $check 'WAARSCHUWING'}else{Log $check}}}catch{$script:warn++;Log 'Controle afgebroken. Vernieuw het dashboard.' 'WAARSCHUWING'};Progress $labels.Count;$ui.Countdown.Text='';$script:finished=$true
if($script:warn){$ui.Headline.Text='Aandacht vereist';$ui.Status.Text='Controleer de meldingen. Details blijven beschikbaar via het systeemvak.';Say ($labels.Count-1) "$script:warn waarschuwing(en)" '#B45D00';$ui.Skip.Content='Sluiten en verdergaan';if(Unlocked){$null=WaitFor 30 {!(Unlocked) -or !$w.IsVisible}}}else{$ui.Headline.Text='Werkplek gereed';$ui.Status.Text='De opstartcontroles zijn afgerond.';Say ($labels.Count-1) 'Gereed' '#21844A';$null=WaitFor $c.CloseSeconds {$false}}
$w.Topmost=$false
if(Unlocked){
 if((Popup) -eq 'OK' -and $c.FocusApp){
  $focusWait=[Diagnostics.Stopwatch]::StartNew()
  do{
   if(FocusPhotos){break}
   if((Get-FocusSource).Role -eq 'Locked'){break}
   if($w.IsVisible){$w.Hide();Pump}
   if(!(Unlocked) -or (Get-Maintenance)){break}
   Start-Sleep -Milliseconds 500
  }while($focusWait.Elapsed.TotalSeconds -lt 5)
  if(!(DoneFocus)){Log 'Voorgrond niet bevestigd; opnieuw bij ontgrendeling.'}
 }
}elseif($c.FocusApp){Set-FocusResult 'Uitgesteld tot ontgrendeling'}
if($w.IsVisible){$w.Hide()}
$script:startupReport.Complete=$true
if($c.TrayEnabled){
 $launchDirect=$true
 try{
  $taskSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  $service=New-Object -ComObject 'Schedule.Service'
  $service.Connect()
  $trayTask=$service.GetFolder('\').GetTask("PasfotoWerkplek-Tray-$taskSid")
  if($trayTask.Enabled){
   $null=$trayTask.Run($null)
   $launchDirect=$false
   Log 'Onafhankelijke systeemvaktaak aangeroepen.'
  }
 }catch{Log 'Systeemvaktaak niet beschikbaar. Directe start geprobeerd.' 'WAARSCHUWING'}
 if($launchDirect){
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $PSScriptRoot 'TaskHost.vbs')+'" Tray')
 }
}
$w.Dispatcher.InvokeShutdown()
}catch{Log 'FATAAL: Taak afgebroken. Controleer de instellingen en probeer opnieuw.' 'FOUT';if($Mode -eq 'Startup'){try{[void][System.Windows.MessageBox]::Show($_.Exception.Message,'Werkplek Manager')}catch{Log 'Foutvenster niet beschikbaar. Controleer Opstart.log.' 'FOUT'}}}finally{if($owned){if($script:startupReport){
 Save-StartupReport
 if($Mode -eq 'Startup'){
  if($script:startupReport.Complete -and !$script:warn){Write-WorkEvent Startup Started 0}
  elseif($script:startupReport.Complete){Write-WorkEvent Startup Attention 1}
  else{Write-WorkEvent Startup Incomplete 1}
 }
};$mutex.ReleaseMutex()};$mutex.Dispose();if($ownsGate){$startupGate.ReleaseMutex()};$startupGate.Dispose()}
