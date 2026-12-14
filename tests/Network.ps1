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
 Write-Host 'SMB mapping: maintenance, automatic repair, cross-process access, conflict, duplicate and startup OK'
}finally{
 Close-Probe $slot
 if((Get-SmbMapping -LocalPath $letter -ErrorAction SilentlyContinue).RemotePath -ieq $target){
  Remove-SmbMapping -LocalPath $letter -Force -UpdateProfile
 }
 Copy-Item "$app\defaults.json" "$app\config.json" -Force
}
