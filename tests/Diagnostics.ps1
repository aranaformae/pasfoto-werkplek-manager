$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
. "$app\Beheer.ps1"
. "$app\Dashboard.ps1"
$probe=@{Attempts=0;Allow=$false}
function Start-Process($FilePath,$WorkingDirectory,$ErrorAction){
 $probe.Attempts++
 if(!$probe.Allow){throw [ComponentModel.Win32Exception]::new(4551)}
}
$path=Join-Path $env:RUNNER_TEMP 'DummyApp.exe'
foreach($code in 1260,4551){
 if((Get-LaunchCode ([ComponentModel.Win32Exception]::new($code))) -ne 'Policy'){throw 'Native policy code lost'}
}
if((Get-LaunchCode ([Exception]::new('Dit bestand is geblokkeerd door een beleid voor toepassingsbeheer.'))) -ne 'Policy'){throw 'Translated launch error lost'}
if((Get-LaunchCode ([ComponentModel.Win32Exception]::new(5))) -ne 'Denied'){throw 'Access denied misclassified'}
foreach($attempt in 1..3){
 try{Start-WorkProgram $path;throw 'Unblocked launch'}catch{if($_.Exception.Message -notmatch 'toepassingsbeleid'){throw}}
}
if($probe.Attempts -ne 1 -or !(Test-LaunchBlocked $path) -or (Test-LaunchBlocked ($path+'2'))){throw 'Retry suppression failed'}
$probe.Allow=$true
Start-WorkProgram $path -Manual
if($probe.Attempts -ne 2 -or (Read-LaunchCode $path)){throw 'Manual recovery failed'}
function Get-MpComputerStatus($ErrorAction,$WarningAction){return $probe.Status}
$unknown=@(Get-ProtectionRows)
if($unknown.Count -ne 2 -or @($unknown|Where-Object Level -ne -1).Count){throw 'False security result'}
$probe.Status=@{AntivirusEnabled=$true;RealTimeProtectionEnabled=$true;SmartAppControlState='On'}
$enabled=@(Get-ProtectionRows)
if($enabled.Count -ne 2 -or @($enabled|Where-Object Level -ne 0).Count){throw 'Healthy status not detected'}
$probe.Status.RealTimeProtectionEnabled=$false
$probe.Status.SmartAppControlState='Off'
$warnings=@(Get-ProtectionRows)
if(@($warnings|Where-Object Level -eq 1).Count -ne 2){throw 'Security warnings missing'}
foreach($code in 53,67,1219,1330,1909,1232){
 if(@(Get-DriveMessage $code).Count -ne 1 -or (Get-DriveMessage $code) -match 'Windows'){throw "Missing network diagnostic $code"}
}
$settings=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$settings.Apps=@([pscustomobject]@{Name='Voorbeeldprogramma';Enabled=$true})
$health=@{Programs=@{Voorbeeldprogramma=(Get-LaunchText Policy)};Protection=$warnings;Print='Uit';USB='Uit';NAS='OK';Stations=@('W: Verbonden');Disk='OK'}
$rows=@(Get-DashboardRows $settings $health $null $null)
if(@($rows|Where-Object Level -gt 0).Count -ne 3){throw 'Warnings absent from dashboard'}
$null=Show-Dashboard $settings $rows '' {
 param($panel)
 $panel.Show()
 Render-Page $panel 'diagnose'
 $panel.Close()
}
Write-Host 'Fixture policy block, retry suppression, manual recovery, Defender, Smart App Control and network errors OK'
