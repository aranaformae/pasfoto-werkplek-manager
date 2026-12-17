# Only the owning host may stop its own helper process. No process-name searches.
function Close-Probe($slot){
 if(!$slot.Process){return}
 $child=$slot.Process
 try{if(!$child.HasExited){$child.Kill()}}catch{Write-Verbose 'Controleproces al gestopt.'}
 finally{$child.Dispose();$slot.Clear()}
}
function Start-Probe($slot,[ValidateSet('Health','Basic','StartupNetwork','RepairNetwork','Network','Connect','Camera','Printers','Shares','NetUse','PreviewFolder')][string]$action,[int]$seconds=20,$request=$null){
 if($slot.Pending){return}
 try{
  if($slot.Process -and ($slot.Process.HasExited -or $slot.Calls -ge 60)){Close-Probe $slot}
  if(!$slot.Process){
   $child=[Diagnostics.Process]::new()
   $slot.Process=$child
   $info=$child.StartInfo
   $info.FileName=Join-Path $PSHOME 'powershell.exe'
   $info.Arguments='-NoProfile -STA -NonInteractive -ExecutionPolicy Bypass -File "'+(Join-Path $PSScriptRoot 'Probe.ps1')+'"'
   $info.WorkingDirectory=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
   $info.UseShellExecute=$false
   $info.CreateNoWindow=$true
   $info.RedirectStandardInput=$true
   $info.RedirectStandardOutput=$true
   $info.RedirectStandardError=$true
   if(!$child.Start()){throw 'Controle kon niet starten.'}
   $child.BeginErrorReadLine()
   $slot.Calls=0
  }
  $slot.Action=$action
  $slot.Calls++
  $slot.Seconds=$seconds
  $slot.Clock=[Diagnostics.Stopwatch]::StartNew()
  $slot.Pending=$slot.Process.StandardOutput.ReadLineAsync()
  # Use an ASCII frame even when Windows configures UTF-8 with a preamble.
  $frame=$action+"`n"
  if($action -in 'PreviewFolder','NetUse'){
   $json=ConvertTo-Json -InputObject $request -Compress
   $frame+=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))+"`n"
  }
  # WriteAsync on the underlying pipe can buffer the final newline indefinitely.
  $writer=$slot.Process.StandardInput
  $writer.AutoFlush=$true
  $slot.WriteTask=$writer.WriteAsync([string]$frame)
 }catch{Close-Probe $slot;throw 'Controle kon niet starten.'}
}
function Receive-Probe($slot){
 if(!$slot.Pending){return}
 if($slot.WriteTask.IsFaulted){Close-Probe $slot;return @{Failure='Controle onderbroken'}}
 if(!$slot.Pending.IsCompleted){
  if($slot.Clock.Elapsed.TotalSeconds -lt $slot.Seconds){return}
  Close-Probe $slot
  return @{Failure='Tijdslimiet bereikt'}
 }
 try{
  $raw=$slot.Pending.GetAwaiter().GetResult()
  $slot.Pending=$null
  if(!$raw -or !$raw.StartsWith('PWM:')){throw 'Ontbrekend antwoord.'}
  $xml=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($raw.Substring(4)))
  $result=[Management.Automation.PSSerializer]::Deserialize($xml)
  if($result -isnot [hashtable] -or $result.Action -ne $slot.Action){throw 'Ongeldig antwoord.'}
  if($result.Summary.Recycle){Close-Probe $slot}
  return $result
 }catch{
  Close-Probe $slot
  return @{Failure='Controle onderbroken'}
 }
}
