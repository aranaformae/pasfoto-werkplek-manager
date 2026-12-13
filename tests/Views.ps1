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
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,WindowsBase
$references=@([Windows.Automation.AutomationElement].Assembly.Location,[Windows.Automation.ControlType].Assembly.Location,[Windows.DependencyObject].Assembly.Location)
Add-Type -ReferencedAssemblies $references -TypeDefinition @'
using System;
using System.Threading;
using System.Windows.Automation;
public static class PickerTrial {
 public static void Choose(string title, int pid, string buttonId) {
  Thread worker=new Thread(delegate(){
   for(int attempt=0;attempt<80;attempt++){
    Thread.Sleep(150);
    try {
     var dialog=AutomationElement.RootElement.FindFirst(TreeScope.Children,
      new AndCondition(new PropertyCondition(AutomationElement.ProcessIdProperty,pid),
                       new PropertyCondition(AutomationElement.NameProperty,title)));
     if(dialog==null) continue;
     var button=dialog.FindFirst(TreeScope.Descendants,
      new AndCondition(new PropertyCondition(AutomationElement.AutomationIdProperty,buttonId),
                       new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button)));
     if(button==null || !button.Current.IsEnabled)continue;
     ((InvokePattern)button.GetCurrentPattern(InvokePattern.Pattern)).Invoke();
     return;
    } catch(ElementNotAvailableException){} catch(InvalidOperationException){}
   }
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
 $buttonId=if($choice){'1'}else{'2'}
 if($choice){$picker.FileName=$choice}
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
& "$app\Tray.ps1" -Preview {
 param($popup)
 if($popup.Items.Count -ne 18){throw 'Missing menu actions'}
 $popup.Show(20,20)
 $popup.Update()
 $bmp=[Drawing.Bitmap]::new($popup.Width,$popup.Height)
 try{
  $popup.DrawToBitmap($bmp,[Drawing.Rectangle]::new(0,0,$bmp.Width,$bmp.Height))
  $bmp.Save("$targetDir\menu.png",[Drawing.Imaging.ImageFormat]::Png)
 }finally{$bmp.Dispose();$popup.Close()}
}
Write-Host 'All manager views rendered, action count, validation and settings round trip OK'
