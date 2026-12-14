# Called from Views.ps1 on an isolated runner. Only generic fixtures may be rendered.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$base=Join-Path $env:RUNNER_TEMP ('Monitor-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $base
$app=Join-Path (Split-Path $PSScriptRoot -Parent) 'src'
. "$app\Beheer.ps1"
. "$app\Dashboard.ps1"
. "$app\ManagerUI.ps1"
$c=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$c.CameraPatterns=@('id:USB\SECRET')
$c.Printers=@('Printer A')
$now=[datetime]::UtcNow
$testDevice=[pscustomobject]@{InstanceId='USB\SECRET';FriendlyName='PrivateCamera';ConfigManagerErrorCode=0;Status='OK'}
$testPrinter=[pscustomobject]@{Name='Printer A';PrinterStatus=3;WorkOffline=$false;DetectedErrorState=2;ExtendedDetectedErrorState=0}
$testJob=[pscustomobject]@{Name='Printer A, 3';JobId=3;TimeSubmitted=$now;PagesPrinted=0;StatusMask=16;Document='private.jpg';Owner='SecretUser'}
$jobs=@($testJob)
$devices=@($testDevice)
function Get-PnpDevice([switch]$PresentOnly,$ErrorAction){$script:devices}
function Get-CimInstance($ClassName,$Property,$ErrorAction){
 if($ClassName -eq 'Win32_Printer'){$script:testPrinter}
 if($ClassName -eq 'Win32_PrintJob'){
  if(!$Property -or 'Owner' -in $Property -or 'Document' -in $Property){throw 'Unsafe query'}
  $script:jobs
 }
}
function Expect-Code($row,$code){
 if($row.Code -ne $code){throw "Expected $code got $($row.Code)"}
}
function Observe {
 $list=@(Get-DeviceRows $c)
 if($list.Count -ne 3){throw "Expected 3 devices, got $($list.Count)"}
 Save-ObservedChanges $list $null $now
 return $list
}
$path=Join-Path $base 'Werkplekhistorie.tsv'
$expired=@($now.AddDays(-31).Ticks,'USB','Fault',2,1,0) -join [char]9
[IO.File]::WriteAllLines($path,[string[]]@($expired,'invalid'))
Write-WorkEvent Startup Started 0
$memory=@{}
$missing=Get-CameraState @() 'Private*' 1 $true
$back=Get-CameraState $devices 'Private*' 1 $true
if(@(Get-StatusChanges $memory @($missing) $now $true).Count){throw 'Quiet time ignored'}
if(@(Get-StatusChanges $memory @($missing) $now $false).Count -ne 1){throw 'Missing USB alert'}
if(@(Get-StatusChanges $memory @($missing) $now $false).Count){throw 'Repeated USB alert'}
if((Get-StatusChanges $memory @($back) $now $false).Previous -ne 'Missing'){throw 'USB recovery not detected'}
$rows=@(Observe)
Expect-Code $rows[0] Ready
Expect-Code $rows[1] Ready
Expect-Code $rows[2] Ready
$devices=@()
$rows=@(Observe)
Expect-Code $rows[0] Missing
$null=Observe
$devices=@($testDevice)
$rows=@(Observe)
Expect-Code $rows[0] Ready
if(@(Read-WorkEvents).Count -ne 3){throw 'Duplicate alerts, retention or recovery failed'}
$testDevice.ConfigManagerErrorCode=22
Expect-Code (Get-CameraState $devices 'Private*' 1 $true) Disabled
$testDevice.ConfigManagerErrorCode=43
Expect-Code (Get-CameraState $devices 'Private*' 1 $true) Fault
$testDevice.ConfigManagerErrorCode=0
Expect-Code (Get-CameraState $devices 'Private*' 1 $false) Unknown
foreach($state in 3,4,5,6,8,9){
 $testPrinter.DetectedErrorState=$state
 $expected=@{3='PaperLow';4='PaperOut';5='InkLow';6='InkOut';8='Jam';9='Offline'}
 Expect-Code (Get-PrinterState $testPrinter 'A' 1 $true) $expected[$state]
}
Expect-Code (Get-PrinterState @{PrinterStatus=3;ExtendedPrinterStatus=9} 'A' 1 $true) Fault
Expect-Code (Get-PrinterState @{PrinterStatus=3;ExtendedPrinterStatus=15} 'A' 1 $true) Ready
Expect-Code (Get-PrinterState @{PrinterStatus=3;ExtendedPrinterStatus=18} 'A' 1 $true) Paper
$testPrinter.ExtendedDetectedErrorState=9
Expect-Code (Get-PrinterState $testPrinter 'A' 1 $true) Service
$testPrinter.ExtendedDetectedErrorState=0
$testPrinter.DetectedErrorState=2
$testPrinter.WorkOffline=$true
$rows=@(Observe)
Expect-Code $rows[1] Offline
$testPrinter.WorkOffline=$false
$null=Observe
$before=@{}
$later=@{}
Expect-Code (Get-QueueState $jobs 'Printer A' 1 $true @{} $before $now) Ready
Expect-Code (Get-QueueState $jobs 'Printer A' 1 $true $before $later $now.AddMinutes(5)) Stalled
$testJob.PagesPrinted=1
Expect-Code (Get-QueueState $jobs 'Printer A' 1 $true $later @{} $now.AddMinutes(6)) Ready
Expect-Code (Get-QueueState $jobs 'Printer A' 1 $false $later @{} $now) Unknown
$testJob.StatusMask=512
$rows=@(Observe)
Expect-Code $rows[2] Blocked
$testPrinter.DetectedErrorState=3
$rows=@(Observe)
$health=@{Programs=@{};Devices=$rows;Print='Fout';USB='OK';NAS='Uit';Disk='OK'}
foreach($a in $c.Apps){$health.Programs[$a.Name]='Actief'}
$display=@(Get-DashboardRows $c $health $null $null)
if(@($display|Where-Object Level -gt 0).Count -ne 2){throw 'Per-device dashboard missing'}
$null=Show-Dashboard $c $display '' {
 param($dialog)
 $dialog.Show()
 Render-Page $dialog 'hardwarestatus'
 $dialog.Close()
}
$jobs=@()
$testPrinter.DetectedErrorState=2
$null=Observe
Write-WorkEvent Folders Cleanup 0 0 23
Write-WorkEvent USB 'private.jpg' 1
if([IO.File]::ReadAllText($path) -match 'private|secret|Printer A|invalid|Fault'){throw 'Private data or expired records retained'}
Show-WorkHistory {
 param($dialog)
 $dialog.Show()
 $table=$dialog.FindName('Events')
 if($table.Items.Count -lt 9){throw 'History missing'}
 Render-Page $dialog 'werkplekhistorie'
 $dialog.FindName('Category').SelectedItem='Camera en USB'
 if($table.Items.Count -ne 2){throw 'Category filtering failed'}
 $dialog.FindName('Severity').SelectedItem='Hersteld'
 if($table.Items.Count -ne 1 -or $table.Items[0].Description -notlike '*aangesloten*'){throw 'Recovery filtering failed'}
 $dialog.Close()
}
Write-Host 'Monitoring: USB reconnect, printer states, queue progress, history filtering, retention and privacy OK'
