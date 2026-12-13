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
$fixture.CompanyName='Pasfoto Werkplek'
$fixture.UpdateMode='idle'
$fixture.UpdateChannel='stable'
$fixture|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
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
 $dialog.FindName('Camera').Text='Test*'
 Press-Button $dialog 'Save'
 if($dialog.IsVisible){throw $dialog.FindName('Feedback').Text}
}
$saved=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
if($saved.CameraPatterns[0] -ne 'Test*' -or $saved.Apps.Count -ne $fixture.Apps.Count){throw 'Settings round trip failed'}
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
 if($popup.Items.Count -ne 19){throw 'Missing menu actions'}
 $popup.Show(20,20)
 $popup.Update()
 $bmp=[Drawing.Bitmap]::new($popup.Width,$popup.Height)
 try{
  $popup.DrawToBitmap($bmp,[Drawing.Rectangle]::new(0,0,$bmp.Width,$bmp.Height))
  $bmp.Save("$targetDir\menu.png",[Drawing.Imaging.ImageFormat]::Png)
 }finally{$bmp.Dispose();$popup.Close()}
}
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
  Render-Page $editor 'hardware'
  Press-Button $editor 'Save'
  if($editor.IsVisible){throw $editor.FindName('Feedback').Text}
 }
 $c=Get-Content "$app\config.json" -Raw|ConvertFrom-Json
 if($c.Printers.Count -ne 2 -or $c.Printers[0] -ne 'Handmatig' -or $c.Printers[1] -ne 'Test printer'){throw 'Printer choice or manual entry lost'}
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
