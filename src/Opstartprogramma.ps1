# Program orchestration. The host supplies WaitFor (with message pump), Popup and Unlocked.
function Test-ProgramReady($program,$state){
 $popupBlocked=$false
 if($program.Name -eq $c.CameraApp){$popupBlocked=(Popup) -eq 'Unresolved'}
 $ready=$false
 foreach($process in @(Get-WorkProcess $program.Path)){
  try{
   $process.Refresh()
   if(!(Unlocked) -or ($process.MainWindowHandle -ne [IntPtr]::Zero -and $process.Responding)){
    $ready=$true
    break
   }
  }catch{Write-Verbose 'Proces verdween tijdens de venstercontrole.'}
 }
 if(!$ready -or $popupBlocked){$state.Stable=$null;return $false}
 if(!$state.Stable){$state.Stable=[Diagnostics.Stopwatch]::StartNew()}
 return $state.Stable.Elapsed.TotalSeconds -ge $c.MinStable
}
function Invoke-ProgramAttempt($program,$state){
 if(Get-Maintenance){return 'Paused'}
 if(!(DependenciesReady $program)){throw 'Afhankelijkheid niet beschikbaar. Controleer de startvoorwaarden.'}
 if(@(Get-WorkProcess $program.Path).Count){return 'Running'}
 if(!(Test-Path -LiteralPath $program.Path -PathType Leaf)){throw 'Programmabestand ontbreekt'}
 if(Test-LaunchBlocked $program.Path){throw (Get-LaunchText (Read-LaunchCode $program.Path))}
 if(Get-Maintenance){return 'Paused'}
 $state.Attempts++
 Start-WorkProgram $program.Path
 return 'Started'
}
function Get-ProgramReport($program,$state,$result){
 $running=@(Get-WorkProcess $program.Path).Count -gt 0
 $outcome=if(!$running -and $state.Issue){$state.Issue}
  elseif(!$running){'Niet actief'}
  elseif($result -eq 'Ready' -and (Unlocked)){'Venster reageert'}
  elseif($result -eq 'Skipped'){'Controle overgeslagen'}
  else{'Proces actief, venster niet bevestigd'}
 [pscustomobject]@{
  Name=$program.Name
  Attempts=$state.Attempts
  Seconds=[Math]::Round($state.Watch.Elapsed.TotalSeconds,1)
  Result=$outcome
  Running=$running
 }
}
function Invoke-ProgramStartup($program,[scriptblock]$notify){
 $state=@{Attempts=0;Stable=$null;Issue=$null;Watch=[Diagnostics.Stopwatch]::StartNew()}
 try{
  $action=Invoke-ProgramAttempt $program $state
  if($action -eq 'Paused'){return}
  if($action -eq 'Started'){& $notify 'Programma wordt gestart'}
  else{& $notify 'Al actief; niet opnieuw gestart'}
  $result=WaitFor $c.MaxAppWait {Test-ProgramReady $program $state}
  for($retry=0;$result -eq 'Timeout' -and $retry -lt $c.RetryCount;$retry++){
   if(@(Get-WorkProcess $program.Path).Count){break}
   & $notify ('Nieuwe startpoging '+($retry+1))
   $action=Invoke-ProgramAttempt $program $state
   if($action -eq 'Paused'){return}
   if($action -eq 'Running'){$result='ProcessOnly';break}
   $result=WaitFor $c.MaxAppWait {@(Get-WorkProcess $program.Path).Count -gt 0}
   if($result -eq 'Ready'){$result='ProcessOnly'}
  }
 }catch{
  $result='Failed'
  $known=@('Afhankelijkheid niet beschikbaar. Controleer de startvoorwaarden.','Programmabestand ontbreekt')
  foreach($code in 'Policy','Security','Signature','Denied','Missing','Failed'){$known+=Get-LaunchText $code}
  $state.Issue=if($_.Exception.Message -in $known){$_.Exception.Message}else{Get-LaunchText Failed}
 }
 $state.Watch.Stop()
 [pscustomobject]@{Status=$result;Issue=$state.Issue;Report=(Get-ProgramReport $program $state $result)}
}
