# Windows PowerShell 5.1 child. Accept fixed operations only, never evaluate input.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
function Log($message){Write-Verbose $message}
. (Join-Path $PSScriptRoot 'Beheer.ps1')
$reader=[IO.StreamReader]::new([Console]::OpenStandardInput(),[Text.Encoding]::UTF8,$true)
while($null -ne ($action=$reader.ReadLine())){
 try{
  $c=Read-WorkConfig (Join-Path $PSScriptRoot 'config.json')
  $scan=$null
  $summary=@{}
  $lines=@()
  $choices=@()
  switch($action){
   'NetUse' {
    $data=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($reader.ReadLine()))|ConvertFrom-Json
    if($data.Operation -in 'Adapters','Diagnose','Transfer'){
     . (Join-Path $PSScriptRoot 'Netwerkdiagnose.ps1')
     $scan=switch($data.Operation){
      'Adapters' {Get-LocalNetworkReport}
      'Diagnose' {Get-ServerReport $data}
      'Transfer' {Measure-ShareTransfer $data}
     }
    }else{$scan=Invoke-NetworkTool $data}
   }
   'PreviewFolder' {
    . (Join-Path $PSScriptRoot 'Mapregels.ps1')
    $data=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($reader.ReadLine()))|ConvertFrom-Json
    $rule=New-FolderRule $data.Path $data.Days $data.Filters ([bool]$data.Recursive) $false $data.Limit $data.Exclude $data.ExcludeDirs
    $scan=Invoke-FolderRule $rule
   }
   'Health' {$lines=@(CheckHealth -Summary $summary -WithoutNetwork)}
   'Basic' {$lines=@(CheckHealth -Summary $summary -Basic -WithoutNetwork)}
   'Network' {$lines=@(Get-ShareHealth $summary)}
   'Connect' {$lines=@(Get-ShareHealth $summary -Repair -Manual)}
   'StartupNetwork' {$lines=@(Get-ShareHealth $summary -Repair -Budget 3000)}
   'RepairNetwork' {$lines=@(Get-ShareHealth $summary -Repair:(!(Get-Maintenance)))}
   {$_ -in 'Camera','Printers','Shares'} {$choices=@(Get-DeviceChoices $action|Sort-Object Label,Value -Unique)}
   default {throw 'Onbekende controle.'}
  }
  $answer=@{Action=$action;Summary=$summary;Lines=$lines;Choices=$choices;Scan=$scan}
 }catch{
  $answer=@{Action=$action;Failure='Controle mislukt'}
  if($action -eq 'PreviewFolder'){$answer.Failure=$_.Exception.Message}
 }
 $xml=[Management.Automation.PSSerializer]::Serialize($answer,10)
 [Console]::Out.WriteLine('PWM:'+[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($xml)))
 [Console]::Out.Flush()
}
