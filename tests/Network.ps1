param($app,$share)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $share -notmatch '^PWM[a-f0-9]{32}$'){throw 'Hosted fixture required'}
. "$app\Beheer.ps1"
$target="\\localhost\$share"
$letter='W:'
if((Get-PSDrive W -ErrorAction SilentlyContinue) -or (Get-SmbMapping -LocalPath $letter -ErrorAction SilentlyContinue)){throw 'Test drive occupied'}
$settings=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$settings.NetworkShares=@([pscustomobject]@{Drive=$letter;Path=$target})
$slot=@{}
function Measure-TestDrive($operation,$expected){
 $settings|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
 Start-Probe $slot $operation 12
 do{Start-Sleep -Milliseconds 100;$result=Receive-Probe $slot}until($result)
 if($result.Summary.NAS -ne $expected){throw "Drive check failed $operation $($result.Failure) $($result.Lines)"}
 if(($result.Lines -join ' ') -match 'localhost|PWM'){throw 'Network path disclosed'}
}
try{
 foreach($invalid in 'C:\local','\\server','\\server\..\share','\\user:pass@server\share','\\?\C:\temp'){
  if(Test-ShareEntry $letter $invalid){throw 'Unsafe path accepted'}
 }
 if((Get-DriveMessage 1326) -notmatch 'referenties' -or (Get-DriveMessage 1219) -notmatch 'account'){throw 'Authentication messages missing'}
 foreach($invalid in 'server.',"server`n",'server\map','user@server'){
  if(Test-NetworkServer $invalid){throw 'Inconsistent server validation'}
 }
 $rules=[pscustomobject]@{
  NetworkShares=@([pscustomobject]@{Drive='W:';Path=$target;IncludeStatus=$false})
  NetworkLocations=@([pscustomobject]@{Drive='';Path=$target},[pscustomobject]@{Drive='Z:';Path=$target;ManualOnly=$true})
 }
 Set-NetworkEntries $rules @(ConvertFrom-StationLines $rules @("w:|$target\"))
 if($rules.NetworkShares[0].IncludeStatus -ne $false -or $rules.NetworkLocations.Count -ne 2){throw 'Station policy lost'}
 $duplicate=$false
 try{Set-NetworkEntries $rules @(ConvertFrom-StationLines $rules @("z:|$target"))}catch{$duplicate=$_.Exception.Message -like '*stationsletter*'}
 if(!$duplicate -or $rules.NetworkShares[0].Drive -ne 'W:'){throw 'Manual drive conflict not handled atomically'}
 Write-Host 'Shared network rules: server validation, status, manual conflicts and UNC preservation OK'
 Measure-TestDrive Network Fout
 Set-Maintenance 15
 try{Measure-TestDrive RepairNetwork Fout}finally{Set-Maintenance Resume}
 Measure-TestDrive RepairNetwork OK
 Close-Probe $slot
 if(![IO.Directory]::Exists('W:\out')){throw 'Mapping not shared with user session'}
 Measure-TestDrive Network OK
 $settings.NetworkShares[0].Path+='-other'
 Measure-TestDrive Connect Fout
 if((Get-SmbMapping -LocalPath $letter).RemotePath -ine $target){throw 'Occupied mapping changed'}
 $settings.NetworkShares[0].Path=$target
 $settings.NetworkShares+=$settings.NetworkShares[0]
 Measure-TestDrive RepairNetwork Fout
 $settings.NetworkShares=@($settings.NetworkShares[0])
 Remove-SmbMapping -LocalPath $letter -Force -UpdateProfile
 Measure-TestDrive StartupNetwork OK
 function Run-ToolTrial($op,$drive,$remote,$confirmed=$false){
  Start-Probe $slot NetUse 14 @{Operation=$op;Drive=$drive;Path=$remote;Server='localhost';Confirmed=$confirmed}
  do{Start-Sleep -Milliseconds 80;$reply=Receive-Probe $slot}until($reply)
  if($reply.Failure -or !$reply.Scan){throw "Toolbox $op failed $($reply.Failure)"}
  return $reply.Scan
 }
 $list=Run-ToolTrial List '' ''
 if($letter -notin $list.Items.Drive){throw 'Missing Windows drive in inventory'}
 $local=Run-ToolTrial Adapters '' ''
 if(!$local.Report -or !$local.History){throw 'Missing network overview'}
 $report=Run-ToolTrial Diagnose '' $target
 if($report.Report -notmatch '445 bereikbaar' -or $report.Report -notmatch 'Leesbaar'){throw 'Loopback SMB diagnosis failed'}
 $before=@([IO.Directory]::GetFiles("$target\out")|Sort-Object)
 $transfer=Run-ToolTrial Transfer '' "$target\out" $true
 if($transfer.Report -notmatch 'identiek'){throw 'SMB transfer failed'}
 if(Compare-Object $before @([IO.Directory]::GetFiles("$target\out")|Sort-Object)){throw 'Unexpected file after transfer'}
 . "$app\Netwerkdiagnose.ps1"
 foreach($trial in @(@{Drive='';Path=$target;Confirmed=$false},@{Drive='';Path='C:\';Confirmed=$true},@{Drive='';Path=$target;Confirmed='false'})){
  $rejected=$false
  try{Measure-ShareTransfer ([pscustomobject]$trial)}catch{$rejected=$_.Exception.Message -like 'Bevestigde*'}
  if(!$rejected){throw 'Unsafe transfer accepted'}
 }
 Write-Host 'Network toolbox: adapters, SMB 445, read, verified transfer, temporary file cleanup and consent OK'
 $browse=Run-ToolTrial Browse '' ''
 if($target -notin $browse.Items){throw "Local test share not found $($browse.Code)"}
 if((Run-ToolTrial Disconnect $letter ($target+'-other')).Code -ne 85){throw 'Disconnected a different target'}
 if((Run-ToolTrial Disconnect $letter $target).Code -ne 0){throw 'Disconnect failed'}
 if(Get-SmbMapping -LocalPath $letter -ErrorAction SilentlyContinue){throw 'Drive remained mapped'}
 if((Run-ToolTrial Test '' "$target\out").Code -ne 0){throw 'UNC read test failed'}
 if((Run-ToolTrial Test '' "$target\missing").Code -eq 0){throw 'Missing directory accepted'}
 if((Run-ToolTrial Connect '' $target).Code -ne 0){throw 'Deviceless connection failed'}
 if((Run-ToolTrial Disconnect '' "$target\out").Code -ne 87){throw 'Subfolder disconnect accepted'}
 if((Run-ToolTrial Disconnect '' $target).Code -ne 0){throw 'Deviceless disconnect failed'}
 $settings.NetworkShares=@()
 $settings.NetworkLocations=@(
  [pscustomobject]@{Drive='';Path=$target;ManualOnly=$false;IncludeStatus=$true}
  [pscustomobject]@{Drive='';Path="$target\out";ManualOnly=$false;IncludeStatus=$true}
  [pscustomobject]@{Drive='';Path="$target\missing";ManualOnly=$true;IncludeStatus=$true}
 )
 Measure-TestDrive StartupNetwork OK
 Measure-TestDrive Network OK
 $settings.NetworkLocations[2].ManualOnly=$false
 $settings.NetworkLocations[2].IncludeStatus=$false
 Measure-TestDrive Network OK
 $settings.NetworkLocations[2].IncludeStatus=$true
 Measure-TestDrive Network Fout
 if(Get-SmbMapping -LocalPath $letter -ErrorAction SilentlyContinue){throw 'Unexpected assigned drive'}
 $settings.NetworkLocations=@()
 if((Run-ToolTrial Connect $letter $target).Code -ne 0){throw 'Manual drive connection failed'}
 Write-Host 'Net Use: SMB list, browse, test, mapped and deviceless connect, guarded disconnect, monitoring and exclusions OK'
 Write-Host 'SMB mapping: maintenance, automatic repair, cross-process access, conflict, duplicate and startup OK'
}finally{
 Close-Probe $slot
 if((Get-SmbMapping -LocalPath $letter -ErrorAction SilentlyContinue).RemotePath -ieq $target){
  Remove-SmbMapping -LocalPath $letter -Force -UpdateProfile
 }
 Copy-Item "$app\defaults.json" "$app\config.json" -Force
}
