# Pure time decisions. The tray owns timers, UI and worker processes.
function Get-TrayPlan($settings,[datetime]$now,[datetime]$lastTick,[datetime]$lastCheck,
 [datetime]$lastUpdate,[datetime]$nextCleanup,[bool]$busy,[bool]$firstUpdate,$status,$notified){
 $resume=($now-$lastTick).TotalSeconds -gt 20
 $due=($now-$lastCheck).TotalSeconds -ge [Math]::Max(15,[int]$settings.MonitorSeconds)
 $available=$status.Status -eq 'Available'
 $interval=[Math]::Max(1,[int]$settings.UpdateIntervalHours)*3600
 if($settings.UpdateMode -eq 'idle' -and $available){$interval=300}
 $update=$null
 if($settings.UpdateMode -ne 'manual' -and ($now-$lastUpdate).TotalSeconds -ge $interval){
  $update=if($firstUpdate){'AutoStartup'}else{'Auto'}
 }
 [pscustomobject]@{
  CheckCleanup=$now -ge $nextCleanup
  Notify=$available -and $settings.UpdateNotify -and $status.Version -ne $notified -and !(Test-QuietTime $settings $now)
  Update=$update
  Scan=$resume -or ($due -and !$busy)
  Connect=$resume
 }
}
function Test-CleanupDue([datetime]$now,$rules,$report,$minutes){
 if(!$rules){return $false}
 if(!$report){return $true}
 if($minutes -notin 15,30,60,180,360,720,1440){$minutes=60}
 return ($report -le $now.AddMinutes(-[int]$minutes) -or $rules -gt $report)
}
