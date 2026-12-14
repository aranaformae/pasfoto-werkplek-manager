# Local application log. Do not retain failed message bodies or exception details.
function Write-WorkLog([string]$component,[string]$message,[string]$severity='INFO'){
 try{
  $stamp=Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
  if($message -match '\\\\|//|(?i)(password|wachtwoord|token|secret|authorization)\s*[:=]|-----BEGIN|<RSAKeyValue'){
   $message='Gevoelige details weggelaten. Controleer het onderdeel lokaal.'
  }
  $message=$message -replace '[\r\n\t]+',' '
  $lines=@()
  if($script:missedLogEntries){
   $lines+="[$stamp] [WAARSCHUWING] [$component] Logboek weer beschikbaar. Gemiste regels: $script:missedLogEntries."
  }
  $lines+="[$stamp] [$severity] [$component] $message"
  Add-Content -LiteralPath $log -Value $lines -Encoding UTF8 -ErrorAction Stop
  $script:missedLogEntries=0
 }catch{
  $script:missedLogEntries++
  Write-Verbose 'Logboek tijdelijk niet schrijfbaar.'
 }
}
function RotateLogs {
 try{
  if([IO.File]::Exists($log) -and (Get-Item -LiteralPath $log).Length -gt 2MB){
   Move-Item -LiteralPath $log -Destination (Join-Path $base ('Opstart-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.log')) -ErrorAction Stop
  }
  Get-ChildItem -LiteralPath $base -File -Filter 'Opstart-*.log' |
   Where-Object {$_.Name -match '^Opstart-\d{8}-\d{6}\.log$' -and $_.LastWriteTime -lt (Get-Date).AddDays(-$c.LogDays)} |
   Remove-Item -Force -ErrorAction Stop
 }catch{Log 'Logrotatie uitgesteld. Controleer de schrijfrechten en sluit eventuele loglezers.' 'WAARSCHUWING'}
}
