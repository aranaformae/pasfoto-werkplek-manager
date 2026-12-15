param([string]$Source=(Join-Path (Split-Path $PSScriptRoot -Parent) 'src'))
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){throw 'Test vereist Windows PowerShell 5.1.'}
function Assert($condition,$message){if(!$condition){throw $message}}
foreach($f in Get-ChildItem -LiteralPath (Split-Path $Source -Parent) -Recurse -Filter '*.ps1' -File){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$t,[ref]$e);if($e.Count){throw (($e|ForEach-Object {"$($f.Name):$($_.Extent.StartLineNumber): $($_.Message)"}) -join "`n")};Write-Host "Syntax OK: $($f.Name)"}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms,System.Drawing
[xml]$x=Get-Content (Join-Path $Source 'Pasfoto.xaml') -Raw;$r=New-Object System.Xml.XmlNodeReader $x;$window=[Windows.Markup.XamlReader]::Load($r);$r.Dispose()
foreach($name in 'Headline','Status','Progress','Percent','Rows','Countdown','Details','Skip','Logo','CompanyName','VersionLabel'){Assert ($null -ne $window.FindName($name)) "WPF-element ontbreekt: $name"}
$t=New-Object Windows.Controls.TextBlock;$t.TextWrapping=[System.Windows.TextWrapping]::Wrap;Assert ($t.TextWrapping -eq [System.Windows.TextWrapping]::Wrap) 'TextWrapping ongeldig'
# Execute the actual WPF row-construction statement without starting customer programs.
$line=(Get-Content (Join-Path $Source 'Pasfoto.ps1')|Where-Object {$_ -like 'foreach($label in $labels)*'}) -join "`n"
Assert ($line.Length -gt 0) 'WPF row code ontbreekt';$labels=@('Test');$rows=@();$ui=@{Rows=$window.FindName('Rows')};. ([scriptblock]::Create($line));Assert ($ui.Rows.Children.Count -eq 1) 'WPF row test mislukt'
$icon=New-Object Windows.Forms.NotifyIcon;try{$icon.Text='Pasfoto Werkplek test';$icon.Icon=[Drawing.SystemIcons]::Information;Assert ($null -ne $icon.Icon) 'NotifyIcon test mislukt'}finally{$icon.Dispose()}
$default=Get-Content (Join-Path $Source 'defaults.json') -Raw|ConvertFrom-Json;Assert ($default.Apps -is [array] -and !$default.Apps.Count -and !$default.DonationEnabled -and !$default.FocusApp -and !$default.CameraApp) 'General workstation expected'
. (Join-Path $Source 'Beheer.ps1')
& {
 $file=[IO.Path]::GetTempFileName()
 try{
  '{"Apps":[],"CriticalGB":"5","LowGB":"20","MonitorSeconds":"60"}'|Set-Content -LiteralPath $file
  $loaded=Read-WorkConfig $file
  Assert ($loaded.MonitorSeconds -is [int]) 'Numeric migration failed'
  '{"Apps":[],"CriticalGB":"20","LowGB":"5"}'|Set-Content -LiteralPath $file
  $rejected=$false
  try{$null=Read-WorkConfig $file}catch{$rejected=$true}
  Assert $rejected 'Reversed disk thresholds accepted'
 }finally{[IO.File]::Delete($file)}
}
. (Join-Path $Source 'Planning.ps1')
& {
 $now=[datetime]::new(2026,1,1,23,0,0)
 $prefs=$default.PSObject.Copy()
 $available=@{Status='Available';Version='test'}
 function Plan([int]$gap,[int]$age,[bool]$busy){
  Get-TrayPlan $prefs $now $now.AddSeconds(-$gap) $now.AddSeconds(-60) $now.AddSeconds(-$age) $now $busy $true $available ''
 }
 $plan=Plan 5 299 $false
 Assert ($plan.Scan -and !$plan.Connect -and !$plan.Update -and $plan.Notify -and $plan.CheckCleanup) 'Normal interval failed'
 $plan=Plan 5 300 $true
 Assert (!$plan.Scan -and $plan.Update -eq 'AutoStartup') 'Duplicate scan or idle retry failed'
 $prefs.QuietStart='22:00';$prefs.QuietEnd='07:00';$prefs.UpdateMode='manual'
 $plan=Plan 21 86400 $true
 Assert ($plan.Scan -and $plan.Connect -and !$plan.Notify -and !$plan.Update) 'Resume or quiet hours failed'
 Assert (!(Test-CleanupDue $now $now.AddHours(-2) $now.AddMinutes(-59) 99)) 'Cleanup too early'
 Assert (Test-CleanupDue $now $now.AddHours(-2) $now.AddMinutes(-60) 60) 'Cleanup interval missed'
 Assert (Test-CleanupDue $now $now $now.AddMinutes(-1) 60) 'Changed rules missed'
 Write-Host 'Tray planning: idle retry, busy, resume, quiet time and cleanup OK'
}
$drives=@(foreach($freeGB in 4,5,20,40,0){
 [pscustomobject]@{Name='X:';DriveType='Fixed';IsReady=$true;AvailableFreeSpace=$freeGB*1GB;TotalSize=if($freeGB){400GB}else{0}}
})
$levels=@(Get-WorkDiskRows $default $drives|ForEach-Object Level)
Assert (($levels -join ',') -eq '2,1,1,0,1') 'Disk thresholds or unreadable capacity failed'
Assert ((Get-ManagerVersion -Technical) -eq (Get-Content (Join-Path $Source 'version.json') -Raw|ConvertFrom-Json).version) 'Wrong version'
$legacy=[pscustomobject]@{InitialWait=8;Apps=@([pscustomobject]@{Name='Test';Path='C:\Test.exe'});NetworkShares=@([pscustomobject]@{Drive='Z:';Path='\\test\share'})}
$merged=MergeConfig $legacy;Assert ($merged.InitialWait -eq 8 -and $merged.NetworkShares[0].Drive -eq 'Z:' -and $merged.UpdateChannel -eq 'stable') 'Configmigratie mislukt'
# Exercise actual version and recovery helpers without invoking the updater's network or UI.
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $Source 'Updater.ps1'),[ref]$null,[ref]$null)
foreach($n in 'ParseVersion','SaveJson','RestorePending','MaintenanceAllowed','GetRelease'){$fn=$ast.Find({param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n},$true);Assert ($null -ne $fn) "Helper ontbreekt: $n";. ([scriptblock]::Create($fn.Extent.Text))}
$photo=MergeConfig ([pscustomobject]@{Apps=@([pscustomobject]@{Name='digiCamControl'},[pscustomobject]@{Name='ID Photos Pro 8'})})
Assert ($photo.DonationEnabled -and $photo.CameraApp -eq 'digiCamControl' -and $photo.FocusApp -eq 'ID Photos Pro 8') 'Legacy photo configuration lost'
$a=ParseVersion '3.2.0-beta.2';$b=ParseVersion '3.2.0';Assert ($a.Core -eq $b.Core -and $a.Rank -lt $b.Rank) 'Versievergelijking onjuist'
$rc=ParseVersion '3.2.0-beta.11'
Assert ($rc.Rank -gt (ParseVersion '3.2.0-beta.10').Rank -and $rc.Rank -lt $b.Rank) 'RC2 ordering failed'
$next=ParseVersion '3.2.0-beta.3'
Assert ($next.Core -eq $a.Core -and $a.Rank -lt $next.Rank -and $next.Rank -lt $b.Rank) 'Beta ordering failed'
# Exercise the installed selection logic without network access or publishing a tag.
& {
 function Invoke-RestMethod($Uri,$Headers,$TimeoutSec){return $releases}
 $settings=[pscustomobject]@{UpdateRepo='aranaformae/pasfoto-werkplek-manager';UpdateChannel='stable'}
 $releases=@(
  [pscustomobject]@{tag_name='v3.2.1-beta.1';draft=$false;prerelease=$true}
  [pscustomobject]@{tag_name='v3.3.0';draft=$true;prerelease=$false}
  [pscustomobject]@{tag_name='v3.2.2-beta.1';draft=$false;prerelease=$false}
  [pscustomobject]@{tag_name='v3.2.0';draft=$false;prerelease=$true}
 )
 Assert ($null -eq (GetRelease $settings $next)) 'Stable selected an unpublished or beta release'
 $releases[3].prerelease=$false
 Assert ((GetRelease $settings $next).Version -eq '3.2.0') 'Stable upgrade from beta 3 failed'
 Assert ($null -eq (GetRelease $settings $b)) 'Already installed version selected'
 $settings.UpdateChannel='beta'
 Assert ((GetRelease $settings $next).Version -eq '3.2.2-beta.1') 'Beta ordering failed'
 $releases=@(
  [pscustomobject]@{tag_name='v3.2.1-beta.9';draft=$false;prerelease=$true}
  [pscustomobject]@{tag_name='v3.2.1';draft=$false;prerelease=$false}
 )
 foreach($channel in 'stable','beta'){
  $settings.UpdateChannel=$channel
  foreach($sourceVersion in '3.2.0','3.2.1-beta.9'){
   Assert ((GetRelease $settings (ParseVersion $sourceVersion)).Version -eq '3.2.1') 'Stable 3.2.1 not selected'
  }
  Assert ($null -eq (GetRelease $settings (ParseVersion '3.2.1'))) 'Reinstall or downgrade offered'
 }
 Write-Host '3.2.1 selection from stable and RC2 on both channels OK'
 Write-Host 'Channel selection with local release fixtures OK'
}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('PWM-test-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory $tmp
try{$base=$tmp;$app=Join-Path $base 'App';$backups=Join-Path $base 'Backups';$journal=Join-Path $base 'UpdateJournal.json';$pause=Join-Path $base 'UpdatePause.flag';$id='20260101-120000-abcdef12';$null=New-Item -ItemType Directory $app,(Join-Path $backups $id) -Force;Set-Content (Join-Path $app 'candidate.txt') 'new';Set-Content (Join-Path (Join-Path $backups $id) 'original.txt') 'old';function Log($s){Write-Host $s};SaveJson $journal @{BackupId=$id};RestorePending;Assert ((Test-Path (Join-Path $app 'original.txt')) -and !(Test-Path $journal)) 'Herstel na onderbroken update mislukt'}finally{Remove-Item $tmp -Recurse -Force}
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new(2048,[Security.Cryptography.CspParameters]::new(24));$pub=[Security.Cryptography.RSACryptoServiceProvider]::new([Security.Cryptography.CspParameters]::new(24));try{$rsa.PersistKeyInCsp=$false;$pub.PersistKeyInCsp=$false;$pub.FromXmlString($rsa.ToXmlString($false));$msg=[Text.Encoding]::UTF8.GetBytes('manifest');$sig=$rsa.SignData($msg,'SHA256');Assert ($pub.VerifyData($msg,'SHA256',$sig)) 'Handtekening verificatie mislukt';$msg[0]=0;Assert (!$pub.VerifyData($msg,'SHA256',$sig)) 'Gewijzigd manifest geaccepteerd'}finally{$rsa.Dispose();$pub.Dispose()}
Write-Host 'Windows-validatie geslaagd.'
