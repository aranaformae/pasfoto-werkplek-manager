# Only disposable, generated fixtures on a hosted Windows runner.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP ('Folders-'+[guid]::NewGuid().ToString('N'))
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $base -Force
$root=Split-Path $PSScriptRoot -Parent
Copy-Item "$root\src" $app -Recurse
Copy-Item "$app\defaults.json" "$app\config.json"
. "$app\Mapregels.ps1"
$work=Join-Path $env:LOCALAPPDATA 'photos [1]'
$outside=Join-Path $env:LOCALAPPDATA 'other'
$sub=Join-Path $work 'nested'
foreach($dir in $sub,$outside){[void][IO.Directory]::CreateDirectory($dir)}
$null=New-Item -ItemType Junction -Path "$outside\link" -Target $base
function Fixture($path,$age=31){
 [IO.File]::WriteAllText($path,'fixture')
 [IO.File]::SetLastWriteTimeUtc($path,[datetime]::UtcNow.AddDays(-$age))
}
Fixture "$work\old.JPG"
Fixture "$work\young.jpg" 29
Fixture "$work\old.txt"
Fixture "$sub\a.png"
Fixture "$sub\ab.png"
Fixture "$work\readonly.jpg"
Fixture "$work\locked.jpg"
Fixture "$outside\safe.jpg"
[IO.File]::SetAttributes("$work\readonly.jpg",[IO.FileAttributes]::ReadOnly)
$seen=[PWMFolderFile]::Read("$work\old.JPG")
if(!$seen){throw 'File inspection failed'}
Fixture "$work\old.JPG" 32
if($seen.DeleteIfUnchanged([datetime]::UtcNow.AddDays(-30))){throw 'Changed file removed'}
function Reject([scriptblock]$action){
 try{& $action}catch{return}
 throw "Accepted unsafe input $action"
}
foreach($bad in $base,$app,"$outside\link","$work\..",'C:\','\\host\share','..\test',$env:SystemRoot){
 Reject {Get-CheckedDirectory $bad}
}
foreach($age in '0','-1','1.5','36501'){Reject {New-FolderRule $work $age '*' $false $true}}
foreach($mask in '','*.jpg;','..\*'){Reject {New-FolderRule $work 30 $mask $false $true}}
$ruleFile="$base\Mapcontrole.json"
function Click-Button($win,$name){
 $win.FindName($name).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
 if($win.FindName('Feedback').Visibility -eq 'Visible'){throw $win.FindName('Feedback').Text}
}
function Run-Worker {
 & cscript.exe //NoLogo "$app\TaskHost.vbs" Cleanup
 if($LASTEXITCODE){throw 'Cleanup host failed'}
 $raw=Get-Content "$base\Mapcontrole-status.json" -Raw
 if($raw -match 'photos|jpg|png'){throw 'Report contains paths'}
 $raw|ConvertFrom-Json
}
$lock=[IO.File]::Open("$work\locked.jpg",'Open','ReadWrite','None')
try{
 & "$app\Mapcontrole.ps1" -Preview {
  param($win)
  $win.Show()
  if($win.FindName('Enabled').IsChecked -or $win.FindName('Recursive').IsChecked){throw 'Unsafe defaults'}
  $win.FindName('Folder').Text=$work
  $win.FindName('Limit').Text='150'
  $win.FindName('Exclude').Text='test*'
  $win.FindName('ExcludeDirs').Text='archive'
  $win.FindName('Interval').SelectedItem=30
  $win.FindName('Filters').Text='*.jpg;?.png'
  Click-Button $win Check
  if($win.Tag.Found -notin 1,2 -or $win.Tag.Errors -or ![IO.File]::Exists("$work\old.JPG")){throw "Preview failed $($win.Tag)"}
  Click-Button $win Save
  $win.Close()
 }
 $rule=Read-FolderRules $ruleFile
 if($rule.Limit -ne 150 -or $rule.Exclude -ne 'test*' -or $rule.ExcludeDirs -ne 'archive' -or (Get-FolderInterval $ruleFile) -ne 30){throw 'Map editor options lost'}
 if(!$rule -or $rule.Enabled -or (Run-Worker).Active -or ![IO.File]::Exists("$work\old.JPG")){throw 'Disabled rule failed'}
 Reject {Invoke-FolderRule $rule -Automatic}
 . "$app\Beheer.ps1"
 $rule.Enabled=$true
 Save-FolderRules $ruleFile @($rule)
 Set-Maintenance '15'
 & cscript.exe //NoLogo "$app\TaskHost.vbs" Cleanup
 if($LASTEXITCODE -or ![IO.File]::Exists("$work\old.JPG")){throw 'Cleanup during maintenance'}
 Set-Maintenance Resume
 Set-Content "$app\config.json" '{}' -Encoding UTF8
 & cscript.exe //NoLogo "$app\TaskHost.vbs" Cleanup
 if(!$LASTEXITCODE -or ![IO.File]::Exists("$work\old.JPG")){throw 'Cleanup with invalid settings'}
 Copy-Item "$app\defaults.json" "$app\config.json" -Force
 Write-Host 'Cleanup blocked with invalid configuration OK'
 $report=Run-Worker
 if($report.Removed -ne 1 -or $report.Errors -or [IO.File]::Exists("$work\old.JPG") -or ![IO.File]::Exists("$sub\a.png")){throw "Direct selection $report"}
 $rule.Recursive=$true
 Save-FolderRules $ruleFile @($rule)
 $report=Run-Worker
 if($report.Removed -ne 1 -or $report.Errors -or [IO.File]::Exists("$sub\a.png")){throw "Recursive selection $report"}
 foreach($keep in "$work\young.jpg","$work\old.txt","$work\readonly.jpg","$work\locked.jpg","$sub\ab.png","$outside\safe.jpg"){
  if(![IO.File]::Exists($keep)){throw "Missing fixture $keep"}
 }
}finally{$lock.Dispose()}
& "$app\Mapcontrole.ps1" -Preview {
 param($win)
 $win.Show()
 Click-Button $win Disable
 if((Read-FolderRules $ruleFile).Enabled){throw 'Pause failed'}
 Click-Button $win Forget
 if(@(Read-FolderRules $ruleFile).Count){throw 'Forget failed'}
 $win.Close()
}
if((Get-FileHash "$app\defaults.json").Hash -ne (Get-FileHash "$app\config.json").Hash){throw 'Configuration changed'}
Write-Output 'Folder preview, disabled rule, age, wildcards, recursion, changed, locked and protected files, pause and removal OK'

# Loopback SMB share on the disposable runner, isolated from other test data.
$share='PWM'+[guid]::NewGuid().ToString('N')
$shareDir=Join-Path $env:LOCALAPPDATA 'share'
$null=New-Item -ItemType Directory "$shareDir\out" -Force
Fixture "$shareDir\out\old.jpg"
Fixture "$shareDir\out\recent.jpg" 1
$null=New-SmbShare -Name $share -Path $shareDir -FullAccess ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
try{
 $network=New-FolderRule "\\localhost\$share\out" 30 '*.jpg' $false $true
 $scan=Invoke-FolderRule $network
 if($scan.Found -ne 1 -or $scan.Errors){throw "SMB preview $scan"}
 Save-FolderRules $ruleFile @($network)
 $report=Run-Worker
 if($report.Removed -ne 1 -or $report.Errors -or [IO.File]::Exists("$shareDir\out\old.jpg") -or ![IO.File]::Exists("$shareDir\out\recent.jpg")){throw "SMB selection $report"}
 Write-Output 'Loopback SMB selection and deletion OK'
 & "$PSScriptRoot\Network.ps1" $app $share
}finally{Remove-SmbShare -Name $share -Force}
$report=Run-Worker
if($report.Errors -ne 1 -or $report.Removed){throw "Missing share $report"}
Write-Output 'Disconnected share skipped OK'

# Legacy limits, all-or-none decision, masks, reporting, and removal at the exact limit.
$cap=Join-Path $env:LOCALAPPDATA 'cap'
[void][IO.Directory]::CreateDirectory("$cap\KeepMe")
foreach($name in 'a.jpg','b.jpg','private.jpg','KeepMe\c.jpg'){Fixture "$cap\$name"}
$oldRule=New-FolderRule $cap 30 '*.jpg' $true $true
@{Schema=1;Rules=@($oldRule|Select-Object Path,Days,Filters,Recursive,Enabled)}|ConvertTo-Json -Depth 5|Set-Content $ruleFile
$legacy=Read-FolderRules $ruleFile
if($legacy.Limit -ne 100 -or (Get-FolderInterval $ruleFile) -ne 60){throw 'Legacy defaults'}
$guard=New-FolderRule $cap 30 '*.jpg' $true $true 1 'priv*' 'keep*'
Save-FolderRules $ruleFile @($guard) 30
$report=Run-Worker
if($report.Found -ne 2 -or $report.Blocked -ne 1 -or $report.Removed -or $report.Minutes -ne 30){throw "Limit failed $report"}
foreach($name in 'a.jpg','b.jpg','private.jpg','KeepMe\c.jpg'){
 if(![IO.File]::Exists("$cap\$name")){throw 'Partial deletion above limit'}
}
$nested=New-FolderRule "$cap\KeepMe" 30 '*.jpg' $false $true
Save-FolderRules $ruleFile @($nested,$guard)
$report=Run-Worker
if($report.Errors -ne 2 -or $report.Removed -or ![IO.File]::Exists("$cap\KeepMe\c.jpg")){throw 'Overlapping rules bypassed exclusions'}
if((Test-FolderOverlap $cap ($cap+'X')) -or !(Test-FolderOverlap $cap $cap.ToUpperInvariant())){throw 'Invalid path boundary'}
Write-Host 'Overlapping active folder rules skipped in worker OK'
$guard.Limit=2
Save-FolderRules $ruleFile @($guard) 30
$report=Run-Worker
if($report.Removed -ne 2 -or $report.Errors -or ![IO.File]::Exists("$cap\private.jpg") -or ![IO.File]::Exists("$cap\KeepMe\c.jpg")){throw 'Exact limit or exclusions failed'}
$historyText=Get-Content "$base\Mapcontrole-historie.json" -Raw
if($historyText -match 'private|KeepMe|\.jpg|photos' -or ($historyText|ConvertFrom-Json).Rounds.Count -lt 2){throw 'History failed'}
# A disconnected share must resume safely as soon as the worker can reach it again.
$null=New-SmbShare -Name $share -Path $shareDir -FullAccess ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
try{
 Fixture "$shareDir\out\second.jpg"
 Save-FolderRules $ruleFile @($network)
 $resumed=Run-Worker
 if($resumed.Removed -ne 1 -or $resumed.Errors -or ![IO.File]::Exists("$shareDir\out\recent.jpg")){throw 'SMB resume failed'}
 Write-Output 'SMB after reconnection OK'
}finally{Remove-SmbShare -Name $share -Force}
$logEntries=@(Read-WorkEvents|Where-Object Category -eq 'Mapcontrole')
if(!@($logEntries|Where-Object Description -like 'Limiet overschreden*').Count -or !@($logEntries|Where-Object Description -like '*2 verwijderd').Count){throw 'Missing cleanup history'}
Write-Output 'Limits, exclusions, legacy defaults and aggregate history OK'
