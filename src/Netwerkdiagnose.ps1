# Called only by the isolated network worker. Results stay in the local window.
function Get-LocalNetworkReport {
 $lines=@(foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
  if($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback'){continue}
  try{
   $info=$nic.GetIPProperties()
   $ips=@($info.UnicastAddresses|ForEach-Object {$_.Address.IPAddressToString})
   $routers=@($info.GatewayAddresses|ForEach-Object {$_.Address.IPAddressToString})
   $dns=@($info.DnsAddresses|ForEach-Object {$_.IPAddressToString})
   $nic.Name
   'IP   '+($ips -join ', ')
   'Gateway   '+($routers -join ', ')
   'DNS   '+($dns -join ', ')
   ''
  }catch{'Adaptergegevens niet beschikbaar'}
 })
 if(!$lines.Count){$lines=@('Geen actieve netwerkadapter gevonden.')}
 $history=@(Read-WorkEvents|Where-Object Category -eq 'Netwerk'|Select-Object -First 12|ForEach-Object {"$($_.Time)   $($_.Status)   $($_.Description)"})
 if(!$history.Count){$history=@('Geen geregistreerde netwerkwijzigingen in de afgelopen 30 dagen.')}
 return @{Report=$lines -join [Environment]::NewLine;History=$history -join [Environment]::NewLine}
}

function Get-ServerReport($request){
 $server=$request.Server
 if($server -isnot [string] -or $server -notmatch '\A[a-zA-Z0-9_][a-zA-Z0-9._-]{0,252}\z' -or $server.EndsWith('.')){throw 'Ongeldige servernaam'}
 if($request.Path -and (!(Test-NetworkEntry $request) -or $request.Path.Split('\')[2] -ne $server)){throw 'Ongeldige map'}
 $lines=@("Server   $server")
 try{
  $addresses=[Net.Dns]::GetHostAddresses($server)
  if(!$addresses.Count){throw 'Geen adres'}
  $lines+='Naamomzetting   '+($addresses.IPAddressToString -join ', ')
 }catch{return @{Report=($lines+"Geen IP-adres gevonden. Controleer de naam, DNS en VPN.") -join [Environment]::NewLine}}
 $ping=[Net.NetworkInformation.Ping]::new()
 try{
  $reply=$ping.Send($addresses[0],1200)
  if($reply.Status -eq 'Success'){$lines+="Ping   $($reply.RoundtripTime) ms"}else{throw 'Geen reactie'}
 }catch{$lines+='Ping   Geen antwoord. ICMP kan geblokkeerd zijn.'}finally{$ping.Dispose()}
 $online=$false
 foreach($ip in ($addresses|Select-Object -First 4)){
  $client=[Net.Sockets.TcpClient]::new($ip.AddressFamily)
  try{
   if($client.ConnectAsync($ip,445).Wait(1200) -and $client.Connected){
    $online=$true
    $lines+="SMB   TCP 445 bereikbaar via $ip"
    break
   }
  }catch{continue}finally{$client.Dispose()}
 }
 if(!$online){$lines+='SMB   TCP 445 niet bereikbaar. Controleer netwerk, VPN en firewall.'}
 if($request.Path -and $online){
  Initialize-DriveCheck
  $code=[PwmDrive]::ReadDirectory($request.Path)
  if($code){$lines+="Map   $(Get-DriveMessage $code) (Windows $code)"}
  else{$lines+='Map   Leesbaar'}
 }elseif(!$request.Path){$lines+='Vul een UNC-pad in om ook de map te testen.'}
 try{
  $sessions=@(Get-SmbConnection -ErrorAction Stop|Where-Object ServerName -eq $server)
  if(!$sessions.Count){$lines+='SMB-versie   Geen sessie met deze servernaam gemeld'}
  else{
   $lines+='SMB-versie   '+(($sessions.Dialect|Sort-Object -Unique) -join ', ')
   $lines+="Actieve SMB-verbindingen   $($sessions.Count)"
   if(@($sessions.Credential|Sort-Object -Unique).Count -gt 1){$lines+='Meerdere accounts actief. Controleer Referentiebeheer.'}
  }
 }catch{$lines+='SMB-versie   Sessiegegevens niet beschikbaar met de huidige rechten.'}
 return @{Report=$lines -join [Environment]::NewLine}
}

function Measure-ShareTransfer($request){
 if(!(Test-NetworkEntry $request) -or $request.Drive -or $request.Confirmed -isnot [bool] -or !$request.Confirmed){throw 'Bevestigde UNC-map vereist'}
 $size=8MB
 $bytes=[byte[]]::new($size)
 $read=[byte[]]::new($size)
 $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
 try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
 $file=[IO.Path]::Combine($request.Path,'PWM-'+[guid]::NewGuid().ToString('N')+'.tmp')
 # Require delete-on-close at creation. Never reopen or delete by pathname.
 $options=[IO.FileOptions]::DeleteOnClose -bor [IO.FileOptions]::WriteThrough
 try{
  $stream=[IO.FileStream]::new($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,65536,$options)
  try{
   $clock=[Diagnostics.Stopwatch]::StartNew()
   $stream.Write($bytes,0,$size)
   $stream.Flush($true)
   $write=$clock.Elapsed.TotalSeconds
   $stream.Position=0
   $offset=0
   $clock.Restart()
   while($offset -lt $size){
    $count=$stream.Read($read,$offset,$size-$offset)
    if(!$count){throw 'Onvolledig'}
    $offset+=$count
   }
   $duration=$clock.Elapsed.TotalSeconds
   $hash=[Security.Cryptography.SHA256]::Create()
   try{
    if([BitConverter]::ToString($hash.ComputeHash($bytes)) -ne [BitConverter]::ToString($hash.ComputeHash($read))){throw 'Afwijkende gegevens'}
   }finally{$hash.Dispose()}
  }finally{$stream.Dispose()}
  $report="8 MiB geschreven en identiek teruggelezen.`r`nSchrijven   {0:N1} MiB/s`r`nLezen   {1:N1} MiB/s`r`nIndicatie inclusief eventuele cache." -f (8/$write),(8/$duration)
  return @{Report=$report}
 }catch{return @{Failure='Schrijftest mislukt. Controleer toegang, vrije ruimte en ondersteuning voor verwijderen bij sluiten.'}}
}
