# Render only generic, isolated fixture data. No desktop capture.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP 'UiTrial'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $base -Force
$root=Split-Path $PSScriptRoot -Parent
Copy-Item "$root\src" $app -Recurse
Copy-Item "$root\release-public-key.xml" "$base\UpdatePublicKey.xml"
$targetDir=Join-Path $env:RUNNER_TEMP 'UiPreview'
$null=New-Item -ItemType Directory $targetDir
$fixture=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$legacyPhoto=Get-Content "$PSScriptRoot\PhotoFixture.json" -Raw|ConvertFrom-Json
foreach($field in 'Apps','FocusApp','CameraApp','DonationEnabled'){$fixture.$field=$legacyPhoto.$field}
$fixture.CompanyName='Werkplek Manager'
$fixture.UpdateMode='idle'
$fixture.UpdateChannel='stable'
$fixture|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
. "$app\Configuratie.ps1"
. "$app\ManagerUI.ps1"
function Render-Page($dialog,$name){
 $dialog.UpdateLayout()
 $page=$dialog.FindName('Page')
 $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$page.ActualWidth,[int]$page.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
 $bitmap.Render($page)
 $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
 $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
 $stream=[IO.File]::Create("$targetDir\$name.png")
 try{$encoder.Save($stream)}finally{$stream.Dispose()}
}
function Press-Button($dialog,$name){
 $dialog.FindName($name).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
}
& "$PSScriptRoot\Responsiveness.ps1"
& "$PSScriptRoot\Diagnostics.ps1"
Copy-Item "$app\defaults.json" "$app\config.json" -Force
& "$app\Instellingen.ps1" -Preview {
 param($editor)
 $editor.Show()
 if(!$editor.FindName('IncludeSmartAppControl').IsChecked){throw 'Smart App Control default lost'}
 $editor.FindName('IncludeSmartAppControl').IsChecked=$false
 if($editor.FindName('DonationEnabled').IsVisible){throw 'Photo option visible by default'}
 $editor.FindName('Tabs').SelectedIndex=1
 Render-Page $editor 'general'
 Press-Button $editor 'Save'
 if($editor.IsVisible){throw $editor.FindName('Feedback').Text}
}
$general=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
if($general.IncludeSmartAppControl -ne $false){throw 'Smart App Control preference not saved'}
if($general.Apps -isnot [array] -or $general.Apps.Count -or $general.FocusApp -or $general.DonationEnabled){throw 'Unexpected programs after saving empty settings'}
Write-Host 'General workstation without startup programs OK'
& "$app\NetUse.ps1" -Preview {
 param($editor)
 $editor.Show()
 if($editor.FindName('Letter').SelectedIndex -ne 0){throw 'Default UNC choice missing'}
 $editor.FindName('Remote').Text='\\example.invalid\test'
 $editor.FindName('Automatic').IsChecked=$true
 Press-Button $editor 'Save'
 if($editor.FindName('Entries').Items.Count -ne 1){throw $editor.FindName('Feedback').Text}
 Press-Button $editor 'New'
 $editor.FindName('Remote').Text='\\EXAMPLE.invalid\test\'
 Press-Button $editor 'Save'
 if($editor.FindName('Entries').Items.Count -ne 1 -or $editor.FindName('Feedback').Text -notmatch 'bestaat al'){throw 'Duplicate UNC accepted'}
 $draft=[pscustomobject]@{Drive='W:';Path='\\example.invalid\other';ManualOnly=$false;IncludeStatus=$false}
 $state.Used=@('W:')
 Show-NetworkRows $draft $draft
 if($editor.FindName('Letter').SelectedItem -ne 'W:' -or !$editor.FindName('Automatic').IsChecked -or $editor.FindName('Counted').IsChecked){throw 'Draft lost on connect'}
 Press-Button $editor 'Save'
 if($editor.FindName('Entries').Items.Count -ne 2){throw 'Drive row missing'}
 Render-Page $editor 'net-use'
 Press-Button $editor 'Check'
 if($editor.FindName('Target').Text -ne $draft.Path -or $editor.FindName('Save').IsVisible){throw 'Diagnostic target missing'}
 $editor.FindName('Target').Text='localhost'
 Press-Button $editor 'Transfer'
 if($editor.FindName('Feedback').Text -notmatch 'volledig netwerkpad'){throw 'Missing consent guard'}
 Press-Button $editor 'RunCheck'
 $deadline=[datetime]::Now.AddSeconds(22)
 while($state.Busy -and [datetime]::Now -lt $deadline){
  Start-Sleep -Milliseconds 80
  $editor.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Background)
 }
 if($editor.FindName('Report').Text -notmatch '445'){throw "Missing diagnosis $($editor.FindName('Feedback').Text)"}
 $editor.FindName('Target').Text='example.invalid'
 $editor.FindName('Scroller').ScrollToTop()
 if($editor.FindName('Feedback').IsVisible){throw 'Stale feedback after target change'}
 Render-Page $editor 'network-tools'
 Press-Button $editor 'Local'
 $deadline=[datetime]::Now.AddSeconds(20)
 while($state.Busy -and [datetime]::Now -lt $deadline){
  Start-Sleep -Milliseconds 80
  $editor.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Background)
 }
 if(!$editor.FindName('Adapters').Text -or !$editor.FindName('Events').Text){throw 'Local overview missing'}
 Press-Button $editor 'Maps'
 if($editor.FindName('Remote').Text -ne $draft.Path){throw 'Lost target on tab switch'}
 Write-Host 'Network UI: target, transfer guard, live loopback probe and navigation OK'
 $editor.Close()
}
& "$app\Instellingen.ps1" -Preview {
 param($editor)
 $editor.Show()
 Press-Button $editor 'Save'
 if($editor.IsVisible){throw $editor.FindName('Feedback').Text}
}
$toolConfig=Read-WorkConfig "$app\config.json"
if($toolConfig.NetworkLocations.Count -ne 1 -or $toolConfig.NetworkShares.Count -ne 1 -or $toolConfig.NetworkShares[0].IncludeStatus -ne $false){throw 'Network settings round-trip failed'}
Write-Host 'Net Use WPF: UNC, duplicate, drive and settings round-trip OK'
$fixture|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
& "$app\Instellingen.ps1" -Preview {
 param($dialog)
 foreach($category in 'Camera','Printers','Shares'){
  $null=@(Get-DeviceChoices $category)
 }
 Write-Host 'Local device enumeration completed, no real device values exported'
 $dialog.Show()
 $tabs=$dialog.FindName('Tabs')
 if($tabs.Items.Count -ne 4){throw 'Settings tabs missing'}
 foreach($i in 0..3){
  $tabs.SelectedIndex=$i
  Render-Page $dialog "settings-$i"
  if($i -eq 1 -and $dialog.FindName('Programs').Columns[1].ActualWidth -lt 195){throw 'EXE column collapsed'}
 }
 $tabs.SelectedIndex=1
 $grid=$dialog.FindName('Programs')
 $grid.SelectedIndex=0
 Press-Button $dialog 'Down'
 if($grid.Items[1]['Name'] -ne 'digiCamControl'){throw 'Moving program failed'}
 Press-Button $dialog 'Up'
 $dialog.FindName('LowPercent').Text='150'
 Press-Button $dialog 'Save'
 if(!$dialog.IsVisible -or !$dialog.FindName('Feedback').Text){throw 'Invalid threshold accepted'}
 $dialog.FindName('LowPercent').Text='10'
 $dialog.FindName('QuietStart').Text='25:00'
 Press-Button $dialog 'Save'
 if(!$dialog.IsVisible -or $dialog.FindName('Feedback').Text -notmatch 'tijden'){throw 'Invalid quiet time accepted'}
 $dialog.FindName('QuietStart').Text='22:00'
 $dialog.FindName('QuietEnd').Text='07:00'
 $dialog.FindName('Camera').Text='Test*'
 Press-Button $dialog 'Save'
 if($dialog.IsVisible){throw $dialog.FindName('Feedback').Text}
}
$saved=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
if($saved.FocusApp -ne $fixture.FocusApp){throw 'Focus lost after reordering'}
if($saved.QuietStart -ne '22:00' -or $saved.QuietEnd -ne '07:00' -or $saved.CameraPatterns[0] -ne 'Test*' -or $saved.Apps.Count -ne $fixture.Apps.Count){throw 'Settings round trip failed'}
for($index=0;$index -lt $fixture.Apps.Count;$index++){
 foreach($field in 'Name','Path','Enabled','Dependencies'){
  if((ConvertTo-Json -InputObject $saved.Apps[$index].$field) -cne (ConvertTo-Json -InputObject $fixture.Apps[$index].$field)){throw "Program $index mismatch in $field"}
 }
}
# Exercise the real picker on this isolated runner. Only invoke buttons in
# our own process, on a dialog carrying a fresh per-test title.
Add-Type -TypeDefinition @'
using System;
using System.Threading;
using System.Runtime.InteropServices;
public static class PickerTrial {
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr FindWindow(string cls,string title);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr dialog,int id);
 [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
 [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint msg,IntPtr w,IntPtr l);
 public static void Choose(string title, uint pid, int id) {
  Thread worker=new Thread(delegate(){
   bool clicked=false;
   for(int attempt=0;attempt<120;attempt++){
    Thread.Sleep(150);
    IntPtr dialog=FindWindow("#32770",title);
    if(dialog==IntPtr.Zero){if(clicked)return; continue;}
    uint owner;
    GetWindowThreadProcessId(dialog,out owner);
    if(owner!=pid || clicked)continue;
    IntPtr button=GetDlgItem(dialog,id);
    if(button==IntPtr.Zero || !IsWindowEnabled(button))continue;
    Thread.Sleep(350);
    clicked=PostMessage(dialog,0x111,(IntPtr)id,button);
   }
   Console.Error.WriteLine("Timed out in fixture file dialog. ID="+id+", click posted="+clicked);
   Environment.Exit(2);
  });
  worker.IsBackground=true;
  worker.Start();
 }
}
'@

$pickQueue=[Collections.Queue]::new()
$dummy=Join-Path $env:LOCALAPPDATA 'Test app [1].exe'
$otherExe=Join-Path $env:LOCALAPPDATA 'Andere.EXE'
[IO.File]::WriteAllText($dummy,'dummy')
[IO.File]::WriteAllText($otherExe,'dummy')
$pickQueue.Enqueue('')
$pickQueue.Enqueue($dummy)
$pickQueue.Enqueue($otherExe)
& "$app\Instellingen.ps1" -TestPicker {
 param($picker)
 if($picker.Filter -notlike '*exe*' -or !$picker.CheckFileExists -or $picker.Multiselect){throw 'Picker options'}
 $choice=$pickQueue.Dequeue()
 $picker.Title='PWM-file-'+[guid]::NewGuid().ToString('N')
 $buttonId=if($choice){1}else{2}
 if($choice){
  $picker.InitialDirectory=[IO.Path]::GetDirectoryName($choice)
  $picker.FileName=[IO.Path]::GetFileName($choice)
 }
 Write-Host "Testing native picker, button $buttonId"
 [PickerTrial]::Choose($picker.Title,$PID,$buttonId)
 if($picker.ShowDialog($f)){return $picker.FileName}
 if($choice){throw 'Unexpected cancellation'}

} -Preview {
 param($dialog)
 $dialog.Show()
 $dialog.FindName('Tabs').SelectedIndex=1
 $grid=$dialog.FindName('Programs')
 $grid.SelectedIndex=2
 $panel=$dialog.FindName('Requirements')
 if($panel.Children.Count -ne 2){throw 'Earlier program choices missing'}
 Render-Page $dialog 'programs'
 Press-Button $dialog 'AddExe'
 if($grid.Items.Count -ne 4){throw 'Cancel changed list'}
 Press-Button $dialog 'AddExe'
 if($grid.SelectedIndex -ne 3 -or $grid.SelectedItem['Path'] -ne $dummy){throw ('Add EXE failed '+$dialog.FindName('Feedback').Text)}
 if($panel.Children.Count -ne 3){throw 'New program choices failed'}
 Press-Button $dialog 'ClearFocus'
 if($dialog.FindName('ClearFocus').IsEnabled){throw 'Clearing foreground failed'}
 Press-Button $dialog 'ChooseFocus'
 $box=$panel.Children[2]
 $box.IsChecked=$true
 $box.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 Press-Button $dialog 'ChangeExe'
 if($grid.SelectedItem['Name'] -ne 'Test app [1]' -or $grid.SelectedItem['Path'] -ne $otherExe -or !$panel.Children[2].IsChecked){throw 'EXE replacement changed name or requirements'}
 Press-Button $dialog 'Up'
 Press-Button $dialog 'Save'
 if(!$dialog.IsVisible -or $dialog.FindName('Feedback').Text -notlike '*startvoorwaarden*'){throw 'Invalid order accepted'}
 Press-Button $dialog 'Down'
 Press-Button $dialog 'Save'
 if($dialog.IsVisible){throw $dialog.FindName('Feedback').Text}
}
$roundTrip=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
if($roundTrip.FocusApp -ne $roundTrip.Apps[3].Name){throw 'Foreground selection lost'}
Write-Host 'Foreground choice, clear and reorder OK'
if($roundTrip.Apps.Count -ne 4 -or $roundTrip.Apps[3].Dependencies.Count -ne 1 -or $roundTrip.Apps[3].Dependencies[0] -ne $fixture.Apps[2].Name -or $roundTrip.Apps[3].Path -ne $otherExe){throw 'EXE and dependencies did not persist'}
$saved|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
Write-Host 'Native picker, cancel, add, replace, dependency selection and ordering OK'
& "$app\UpdateMenu.ps1" -Preview {
 param($dialog)
 $dialog.Show()
 Render-Page $dialog 'updates'
 $dialog.FindName('WindowTime').Text='25:00-11:00'
 Press-Button $dialog 'Save'
 if(!$dialog.IsVisible -or !$dialog.FindName('Feedback').Text){throw 'Invalid time accepted'}
 $dialog.FindName('WindowTime').Text='22:00-06:00'
 $dialog.FindName('Channel').SelectedValue='beta'
 $dialog.FindName('Mode').SelectedValue='startup'
 Press-Button $dialog 'Save'
 if($dialog.IsVisible){throw $dialog.FindName('Feedback').Text}
}
$saved=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
if($saved.UpdateChannel -ne 'beta' -or $saved.UpdateMode -ne 'startup' -or $saved.UpdateWindowEnd -ne '06:00' -or $saved.CameraPatterns[0] -ne 'Test*'){throw 'Update settings round trip failed'}
Show-ManagerReport $fixture 'Werkplekstatus' @('OK  digiCamControl','OK  ID Photos Pro 8','OK  Pasfoto Organisatie App 2.3','INFO  Controle van de printer','WAARSCHUWING  Testprinter offline') {
 param($dialog)
 $dialog.Show()
 Render-Page $dialog 'status'
 $dialog.Close()
}
& "$app\Mapcontrole.ps1" -Preview {
 param($editor)
 $editor.Show()
 $editor.FindName('Folder').Text='C:\Voorbeeld\Uitvoer'
 Render-Page $editor 'mapcontrole'
 $editor.Close()
}
& "$app\Tray.ps1" -Preview {
 param($popup)
 if($popup.Items.Count -ne 24 -or !($popup.Items|Where-Object Text -eq 'Net Use-toolbox...')){throw 'Missing menu actions'}
 $trialPrograms=@(foreach($a in $fixture.Apps){
  [pscustomobject]@{Name=$a.Name;Result='Venster reageert';Running=$true;Attempts=1;Seconds=2.5}
 })
 $example=@{Time='14-12-2026 09:00';Complete=$true;Programs=$trialPrograms;Donation='Sluiting bevestigd';Target=$fixture.FocusApp;Focus='Voorgrond bevestigd'}
 Show-StartupReport $example {
  param($panel)
  $panel.Show()
  if($panel.FindName('Results').Children.Count -ne 6){throw 'Startup report incomplete'}
  Render-Page $panel 'opstartcontrole'
  $panel.Close()
 }
 $health=@{Programs=@{};USB='OK';Print='Fout';NAS='OK';Disk='OK';Space=@('C:\ 184 GB vrij')}
 foreach($program in $fixture.Apps){$health.Programs[$program.Name]='Actief'}
 $rows=@(Get-DashboardRows $fixture $health @{Active=1;Removed=12;Time='10:00'} @{Status='Current';Version='3.2.0-beta.7'})
 if($rows.Count -ne 9){throw 'Dashboard incomplete'}
 $action=Show-Dashboard $fixture $rows '' {
  param($panel)
  $panel.Show()
  Render-Page $panel 'dashboard'
  Press-Button $panel Refresh
 }
 if($action -ne 'Refresh'){throw 'Dashboard action failed'}
 Show-Maintenance {
  param($panel)
  $panel.Show()
  Render-Page $panel 'onderhoud'
  Press-Button $panel Short
 }
 if(!(Get-Maintenance)){throw 'Maintenance not saved'}
 Show-Maintenance {
  param($panel)
  $panel.Show()
  Press-Button $panel Resume
 }
 if(Get-Maintenance){throw 'Resume failed'}
 Set-Maintenance '60'
 if(!(Get-Maintenance)){throw 'Hour failed'}
 Set-Maintenance Boot
 if(!(Get-Maintenance)){throw 'Boot failed'}
 @{Boot=1}|ConvertTo-Json|Set-Content "$base\Onderhoud.json"
 if(Get-Maintenance){throw 'Boot expiry failed'}
 @{Until=[datetime]::UtcNow.AddMinutes(-1).Ticks}|ConvertTo-Json|Set-Content "$base\Onderhoud.json"
 if(Get-Maintenance){throw 'Expiry failed'}
 Set-Maintenance Resume
 $clock=[datetime]::Today
 $quiet=@{QuietStart='22:00';QuietEnd='07:00'}
 if(!(Test-QuietTime $quiet $clock) -or (Test-QuietTime $quiet $clock.AddHours(7)) -or !(Test-QuietTime $quiet $clock.AddHours(22))){throw 'Quiet hours failed'}
 $memory=@{}
 $nas=New-StatusRow 'NAS' 'Netwerkstations' 'Offline' 1
 function Expect-Change([int]$sec,[bool]$silent,[int]$expected){
  $changes=@(Get-StatusChanges $memory @($nas) $clock.AddSeconds($sec) $silent)
  if($expected -lt 0){if($changes.Count){throw "Unexpected alert at $sec"}}
  elseif($changes.Count -ne 1 -or $changes[0].Level -ne $expected){throw "Expected level $expected at $sec, got $($changes.Count) events, levels $($changes.Level)"}
 }
 Expect-Change 0 $false (-1)
 $nas.Level=0
 Expect-Change 10 $false (-1)
 $nas.Level=1
 Expect-Change 20 $false (-1)
 Expect-Change 40 $false (-1)
 Expect-Change 55 $true (-1)
 Expect-Change 60 $false 1
 Expect-Change 90 $false (-1)
 $nas.Level=-1
 Expect-Change 95 $false (-1)
 $nas.Level=0
 Expect-Change 100 $false 0
 Expect-Change 120 $false (-1)
 $health.Critical=$true
 $disk=Get-DashboardRows $fixture $health $null $null|Where-Object Key -eq 'Disk'
 if($disk.Level -ne 2){throw 'Critical storage warning missing'}
 Write-Host 'Dashboard actions, maintenance, expiry, quiet hours, NAS debounce, recovery and critical level OK'
 $popup.Show(20,20)
 $popup.Update()
 $bmp=[Drawing.Bitmap]::new($popup.Width,$popup.Height)
 try{
  $popup.DrawToBitmap($bmp,[Drawing.Rectangle]::new(0,0,$bmp.Width,$bmp.Height))
  $bmp.Save("$targetDir\menu.png",[Drawing.Imaging.ImageFormat]::Png)
 }finally{$bmp.Dispose();$popup.Close()}
}
& "$PSScriptRoot\Monitoring.ps1"
Write-Host 'All manager views rendered, action count, validation and settings round trip OK'

# Mock only enumeration. Use real controls and a private, disposable config.
& {
 function Get-PnpDevice([switch]$PresentOnly,$ErrorAction){
  [pscustomobject]@{FriendlyName='Test Camera [A]';InstanceId='USB\A';Status='OK';Class='Camera'}
  foreach($n in 1,2){[pscustomobject]@{FriendlyName='Test USB';InstanceId="USB\B$n";Status='OK';Class='USB'}}
 }
 function Get-CimInstance($ClassName,$Filter,$ErrorAction){
  if($ClassName -eq 'Win32_Printer'){[pscustomobject]@{Name='Test printer';PrinterStatus=3;Default=$true;WorkOffline=$false}}
  elseif($ClassName -eq 'Win32_LogicalDisk'){[pscustomobject]@{DeviceID='Z:';ProviderName='\\example.invalid\test'}}
 }
 function Get-PSDrive($PSProvider,$ErrorAction){}
 $fixture.Printers=@('Handmatig')
 $fixture.CameraPatterns=@('Hand*')
 $fixture.NetworkShares=@([pscustomobject]@{Drive='U:';Path='\\example.invalid\manual'})
 $fixture|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 & "$app\Instellingen.ps1" -TestDevices {
  param($pickerWindow,$category)
  $pickerWindow.Show()
  $options=$pickerWindow.FindName('Choices').Children
  if(!$options.Count){throw 'No choices'}
  $pickerWindow.FindName('Search').Text='no-match'
  if($options[0].Visibility -ne 'Collapsed'){throw 'Search ignored'}
  $pickerWindow.FindName('Search').Text=''
  foreach($option in $options){
   if($option.IsEnabled){
    $option.IsChecked=$true
    $option.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
   }
  }
  Render-Page $pickerWindow "picker-$category"
  Press-Button $pickerWindow 'Append'
  if($pickerWindow.IsVisible){$pickerWindow.Close()}
 } -Preview {
  param($editor)
  $editor.Show()
  $editor.FindName('Tabs').SelectedIndex=2
  foreach($button in 'USB','PrintList','DriveList','PrintList'){
   Press-Button $editor $button
   if($editor.FindName('Feedback').Text){throw $editor.FindName('Feedback').Text}
  }
  if(!$editor.FindName('Credentials') -or !$editor.FindName('RepairShares').IsChecked){throw 'Network settings missing'}
  $editor.FindName('Scroller').ScrollToEnd()
  Render-Page $editor 'hardware'
  $entries=$editor.FindName('Shares')
  $before=$entries.Text
  $entries.Text+=[Environment]::NewLine+'u:|\\example.invalid\other'
  Press-Button $editor 'Save'
  if(!$editor.IsVisible -or $editor.FindName('Feedback').Text -notmatch 'stationsletter'){throw 'Duplicate drive accepted'}
  $entries.Text=$before
  $editor.FindName('RepairShares').IsChecked=$false
  Press-Button $editor 'Save'
  if($editor.IsVisible){throw $editor.FindName('Feedback').Text}
 }
 $c=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
 if($c.Printers.Count -ne 2 -or $c.Printers[0] -ne 'Handmatig' -or $c.Printers[1] -ne 'Test printer'){throw 'Printer choice or manual entry lost'}
 if($c.RepairShares){throw 'Network preference lost'}
 if($c.NetworkShares.Count -ne 2 -or $c.NetworkShares[1].Drive -ne 'Z:' -or $c.NetworkShares[1].Path -ne '\\example.invalid\test'){throw 'Mapped station lost'}
 if($c.CameraPatterns.Count -ne 4 -or $c.CameraPatterns[0] -ne 'Hand*' -or 'id:USB\B1' -notin $c.CameraPatterns){throw 'Device choices missing'}
 . "$app\Beheer.ps1"
 $c.CameraPatterns=@($c.CameraPatterns|Where-Object {$_ -ne 'Hand*'})
 $c.Printers=@('Test printer')
 $c.NetworkShares=@()
 $summary=@{}
 $null=CheckHealth -Basic -Summary $summary
 if($summary.USB -ne 'OK' -or $summary.Print -ne 'OK' -or $summary.NAS -ne 'Uit'){throw 'Healthy/unconfigured state incorrect'}
 $c.Printers=@('Unknown')
 $c.CameraPatterns=@('id:USB\Absent')
 $null=CheckHealth -Basic -Summary $summary
 if($summary.USB -ne 'Fout' -or $summary.Print -ne 'Fout'){throw 'Missing hardware not detected'}
 function Get-PnpDevice([switch]$PresentOnly,$ErrorAction){throw 'Unavailable'}
 $null=CheckHealth -Basic -Summary $summary
 if($summary.USB -ne '?'){throw 'Unavailable USB scan reported a known state'}
 $tip=Get-HealthTip @{Apps='Fout';Print='Fout';USB='Fout';NAS='Fout';Disk='Fout'}
 $icon=[Windows.Forms.NotifyIcon]::new()
 try{$icon.Text=$tip;if($tip.Length -gt 63 -or $icon.Text -notmatch 'NAS Fout'){throw 'Invalid tooltip'}}finally{$icon.Dispose()}
 Write-Host 'Device selection, manual entries, duplicate names, hardware states and NotifyIcon tooltip OK'
}

# Restore/import tests use the same validated write path as the confirmed UI action.
& {
 . "$app\Beheer.ps1"
 $file="$app\config.json"
 $original=Read-WorkConfig $file
 if(@(Get-ConfigArchive).Count -lt 3){throw 'Settings or update backup missing'}
 foreach($i in 1..12){
  $original.InitialWait=$i
  Save-WorkConfig $file $original
 }
 $copies=@(Get-ConfigArchive)
 if($copies.Count -ne 10){throw 'Incorrect retention'}
 $before=Read-WorkConfig $copies[0].FullName
 if($before.InitialWait -ne 11){throw 'Most recent copy incorrect'}
 $transfer=Join-Path $env:LOCALAPPDATA 'transfer.json'
 [IO.File]::Copy($file,$transfer)
 if((Read-WorkConfig $transfer).InitialWait -ne 12){throw 'Export failed'}
 Set-Content -LiteralPath $file -Value '{invalid' -Encoding UTF8
 $damaged=(Get-FileHash $file).Hash
 & "$app\Tray.ps1" -Preview {
  param($popup)
  if($tray.Icon.Handle -eq $healthyIcon.Handle -or $tray.Text -notmatch 'beschadigd' -or !($popup.Items|Where-Object Text -eq 'Instellingen...')){throw 'No recovery access from tray'}
 }

 & "$app\Instellingen.ps1" -Preview {
  param($panel)
  $panel.Show()
  if($panel.FindName('Export').IsEnabled -or !$panel.FindName('Restore').IsEnabled){throw 'Recovery controls missing'}
  $panel.FindName('Copies').SelectedIndex=$panel.FindName('Copies').Items.Count-1
  Render-Page $panel 'configuratieherstel'
  $panel.Close()
 }
 $blocked=$false
 try{Save-WorkConfig $file $before}catch{$blocked=$true}
 if(!$blocked -or (Get-FileHash $file).Hash -ne $damaged){throw 'Silent recovery'}
 Save-WorkConfig $file $before -ConfirmedRecovery
 if((Read-WorkConfig $file).InitialWait -ne 11){throw 'Restore failed'}
 Save-WorkConfig $file (Read-WorkConfig $transfer) -ConfirmedRecovery
 if((Read-WorkConfig $file).InitialWait -ne 12){throw 'Import failed'}
 Write-Host 'Saved settings and update history, ten backups, damaged config, cancel, restore and import OK'
}

# Run the real five-second timer. Substitute only the update host so no release is fetched.
& {
 $env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP 'PausedTray'
 $base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
 $app=Join-Path $base 'App'
 $null=New-Item -ItemType Directory $base
 Copy-Item "$root\src" $app -Recurse
 Copy-Item "$root\release-public-key.xml" "$base\UpdatePublicKey.xml"
 $settings=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
 foreach($trialApp in $settings.Apps){$trialApp.Enabled=$false}
 $settings.UpdateMode='startup'
 $settings|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 @'
Option Explicit
Dim fs,marker
Set fs=CreateObject("Scripting.FileSystemObject")
Set marker=fs.CreateTextFile(fs.BuildPath(fs.GetParentFolderName(WScript.ScriptFullName),"request.txt"),True)
marker.WriteLine WScript.Arguments(0)
marker.Close
'@ |Set-Content "$base\UpdateHost.vbs" -Encoding Ascii
 . "$app\Beheer.ps1"
 Set-Maintenance '15'
 $proc=Start-Process powershell.exe -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -File "'+$app+'\TrayHost.ps1"') -PassThru
 try{
  $until=(Get-Date).AddSeconds(20)
  while(!(Test-Path "$base\TrayReady.json")){
   if($proc.HasExited -or (Get-Date) -gt $until){throw 'Paused tray did not start'}
   Start-Sleep -Milliseconds 250
  }
  $proc.Refresh()
  $firstMB=[Math]::Round($proc.PrivateMemorySize64/1MB,1)
  Start-Sleep -Seconds 11
  if($proc.HasExited -or (Test-Path "$base\request.txt")){throw 'Unexpected automatic update during maintenance'}
  Set-Maintenance Resume
  $until=(Get-Date).AddSeconds(20)
  while(!(Test-Path "$base\request.txt")){
   if($proc.HasExited -or (Get-Date) -gt $until){Get-Content "$base\Opstart.log";throw 'Automatic update did not resume'}
   Start-Sleep -Milliseconds 250
  }
  Start-Sleep -Milliseconds 300
  if((Get-Content "$base\request.txt" -Raw).Trim() -ne 'AutoStartup'){throw 'Incorrect resumed request'}
  $proc.Refresh()
  Write-Host "Tray sample: initial private MB=$firstMB, current MB=$([Math]::Round($proc.PrivateMemorySize64/1MB,1)), peak working set MB=$([Math]::Round($proc.PeakWorkingSet64/1MB,1)), handles=$($proc.HandleCount)"
  Write-Host 'Live tray timer: auto update request paused and resumed with fixture host OK'
 }finally{
  Set-Content "$base\UpdatePause.flag" 'test'
  if(!$proc.WaitForExit(30000)){throw 'Tray failed to exit'}
  $limit=(Get-Date).AddSeconds(30)
  do{
   $left=@(Get-CimInstance Win32_Process -Filter ("ParentProcessId="+$proc.Id))
   if(!$left.Count){break}
   Start-Sleep -Milliseconds 500
  }while((Get-Date) -lt $limit)
  if($left.Count){throw 'Tray child processes still active after shutdown'}
  Write-Host 'Tray exit and child process cleanup OK'
  $proc.Dispose()
 }
}
