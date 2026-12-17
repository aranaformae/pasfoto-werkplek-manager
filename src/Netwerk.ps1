# Validate both editor input and imported legacy settings before contacting Windows.
function Test-NetworkServer($server){
 return ($server -is [string] -and $server -cmatch '\A[a-zA-Z0-9_][a-zA-Z0-9._-]{0,252}\z' -and !$server.EndsWith('.'))
}
function Test-ShareEntry($letter,$target,[switch]$AllowUNC){
 if($letter -isnot [string] -or $target -isnot [string]){return $false}
 if((!($AllowUNC -and !$letter) -and $letter -notmatch '^[A-Za-z]:$') -or $target -notmatch '\A\\\\[^\\]+\\[^\\/:*?"<>|\x00-\x1f]+(?:\\[^\\/:*?"<>|\x00-\x1f]+)*\\?\z'){return $false}
 return ($target -notmatch '[. ](\\|$)' -and (Test-NetworkServer ($target.Split('\')[2])))
}

function Get-NetworkEntries($config){
 foreach($entry in @($config.NetworkShares)+@($config.NetworkLocations)){
  if($null -ne $entry){$entry}
 }
}
function Test-NetworkEntry($entry){
 if($entry.Drive -isnot [string]){return $false}
 foreach($key in 'ManualOnly','IncludeStatus'){
  if($entry.PSObject.Properties[$key] -and $entry.$key -isnot [bool]){return $false}
 }
 return Test-ShareEntry $entry.Drive $entry.Path -AllowUNC
}
function Get-NetworkKey($entry){
 if($entry.Drive){return $entry.Drive.ToUpperInvariant()}
 return $entry.Path.TrimEnd('\').ToUpperInvariant()
}
# Legacy text input only edits automatic drive letters. Keep manual and UNC rules intact.
function ConvertFrom-StationLines($config,$lines){
 foreach($line in $lines){
  $parts=$line -split '\|',2
  if($parts.Count -ne 2 -or !(Test-ShareEntry $parts[0] $parts[1])){throw 'Gebruik per regel een letter en een netwerkpad, bijvoorbeeld U:|\\server\share.'}
  $old=$config.NetworkShares|Where-Object {$_.Drive -eq $parts[0] -and $_.Path.TrimEnd('\') -eq $parts[1].TrimEnd('\')}|Select-Object -First 1
  if($old){$old}else{[pscustomobject]@{Drive=$parts[0];Path=$parts[1]}}
 }
 foreach($saved in $config.NetworkLocations){$saved}
}
function Set-NetworkEntries($config,$entries){
 $keys=@{}
 foreach($entry in $entries){
  if(!(Test-NetworkEntry $entry)){throw 'Controleer de stationsletter en het netwerkpad.'}
  $key=Get-NetworkKey $entry
  if($keys.ContainsKey($key)){throw 'Deze stationsletter of UNC-verbinding bestaat al.'}
  $keys[$key]=$true
 }
 # Older managers only understand monitored drive mappings.
 $config.NetworkShares=@($entries|Where-Object {$_.Drive -and !$_.ManualOnly})
 $config.NetworkLocations=@($entries|Where-Object {!$_.Drive -or $_.ManualOnly})
}
function Initialize-DriveCheck {
 if('PwmDrive' -as [type]){return}
 Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Threading.Tasks;
using System.Runtime.InteropServices;
using System.Collections.Concurrent;
public static class PwmDrive {
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
 struct Resource {
  public int Scope, Type, Display, Usage;
  public string Local, Remote, Comment, Provider;
 }
 [DllImport("mpr.dll", CharSet=CharSet.Unicode)]
 static extern int WNetGetConnection(string local, StringBuilder remote, ref int length);
 [DllImport("mpr.dll", CharSet=CharSet.Unicode)]
 static extern int WNetAddConnection2(ref Resource resource, IntPtr password, IntPtr user, int flags);
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
 static extern uint GetFileAttributes(string name);
 [DllImport("mpr.dll", CharSet=CharSet.Unicode)]
 static extern int WNetCancelConnection2(string name,int flags,bool force);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
 static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string path,uint access,uint sharing,IntPtr security,uint disposition,uint flags,IntPtr template);
 // GetFileAttributes cannot reliably probe a share root. Open the directory read-only.
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]
 static extern bool GetDiskFreeSpaceEx(string path,out ulong available,out ulong total,out ulong free);
 public static long FreeGB(string path){
  ulong available,total,free;
  return GetDiskFreeSpaceEx(path+"\\",out available,out total,out free) ? (long)(available/1073741824) : -1;
 }
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
 struct Share { public string Name; public uint Type; public string Remark; }
 [DllImport("netapi32.dll",CharSet=CharSet.Unicode)]
 static extern int NetShareEnum(string server,int level,out IntPtr data,int max,out int count,out int total,IntPtr resume);
 [DllImport("netapi32.dll")] static extern int NetApiBufferFree(IntPtr data);
 public static string[] Shares(string server){
  IntPtr data; int count,total;
  int rc=NetShareEnum("\\\\"+server,1,out data,-1,out count,out total,IntPtr.Zero);
  try{
   if(rc!=0) throw new System.ComponentModel.Win32Exception(rc);
   var names=new System.Collections.Generic.List<string>();
   for(int i=0;i<count;i++){
    var s=(Share)Marshal.PtrToStructure(IntPtr.Add(data,i*Marshal.SizeOf(typeof(Share))),typeof(Share));
    if(s.Type==0 && !s.Name.EndsWith("$")) names.Add(s.Name);
   }
   return names.ToArray();
  }finally{if(data!=IntPtr.Zero) NetApiBufferFree(data);}
 }
 public static int ReadDirectory(string path){
  if(path.Split('\\').Length>4){
   uint attrs=GetFileAttributes(path);
   if(attrs==0xffffffff) return Marshal.GetLastWin32Error();
   if((attrs & 16)==0) return 3;
  }
  using(var h=CreateFile(path,1,7,IntPtr.Zero,3,0x02000000,IntPtr.Zero)){
   if(h.IsInvalid) return Marshal.GetLastWin32Error();
   return 0;
  }
 }
 public static int Disconnect(string drive,string path){
  if(String.IsNullOrEmpty(drive)){
   if(path.Split('\\').Length!=4) return 87;
   return WNetCancelConnection2(path,0,false);
  }
  int size=32768;
  var name=new StringBuilder(size);
  int rc=WNetGetConnection(drive,name,ref size);
  if(rc!=0 && rc!=1201) return rc;
  if(!String.Equals(name.ToString().TrimEnd('\\'),path,StringComparison.OrdinalIgnoreCase)) return 85;
  return WNetCancelConnection2(drive,1,false);
 }
 static readonly ConcurrentDictionary<string,int> blocked = new ConcurrentDictionary<string,int>(StringComparer.OrdinalIgnoreCase);
 public static void Reset(){blocked.Clear();}
 public static Task<int> Start(string drive, string path, bool repair){
  return Task.Run(() => {
   string server=path.Split('\\')[2];
   lock (locks.GetOrAdd(server, k => new object())){
    int result;
    if(blocked.TryGetValue(server,out result)) return result;
    result=Check(drive,path,repair);
    switch(result){
     case 86: case 1219: case 1326: case 1330: case 1331: case 1909:
      blocked[server]=result; break;
    }
    return result;
   }
  });
 }
 static readonly ConcurrentDictionary<string,object> locks = new ConcurrentDictionary<string,object>(StringComparer.OrdinalIgnoreCase);
 static int Check(string drive,string path,bool repair){
  if(String.IsNullOrEmpty(drive)){
   if(repair){
    string[] parts=path.Split('\\');
    var remote=new Resource { Type=1, Remote="\\\\"+parts[2]+"\\"+parts[3] };
    int status=WNetAddConnection2(ref remote,IntPtr.Zero,IntPtr.Zero,0);
    if(status!=0) return status;
   }
   return ReadDirectory(path);
  }
  int size=32768;
  var name=new StringBuilder(size);
  int rc=WNetGetConnection(drive,name,ref size);
  if(rc==2250 && Array.Exists(Environment.GetLogicalDrives(), d => d.StartsWith(drive,StringComparison.OrdinalIgnoreCase))) return 85;
  if(rc==2250){ // ERROR_NOT_CONNECTED. Never unmap an occupied letter.
   if(!repair) return rc;
   var r=new Resource { Type=1, Local=drive, Remote=path };
   // No interactive prompt or supplied credentials. Windows owns authentication.
   rc=WNetAddConnection2(ref r,IntPtr.Zero,IntPtr.Zero,1);
   if(rc!=0) return rc;
  } else if(rc!=0 && rc!=1201) return rc;
  if(name.Length>0 && !String.Equals(name.ToString().TrimEnd('\\'),path,StringComparison.OrdinalIgnoreCase)) return 85;
  // Access also wakes a remembered but disconnected Windows mapping.
  uint attrs=GetFileAttributes(drive+"\\");
  if(attrs==0xffffffff) return Marshal.GetLastWin32Error();
  if((attrs & 16)==0) return 3;
  size=32768;
  name.Clear();
  rc=WNetGetConnection(drive,name,ref size);
  if(rc!=0) return rc;
  return String.Equals(name.ToString().TrimEnd('\\'),path,StringComparison.OrdinalIgnoreCase) ? 0 : 85;
 }
}
'@
}
function Get-DriveMessage([int]$code){
 switch($code){
  0 {'Verbonden'}
  87 {'Kies de gedeelde hoofdmap om te ontkoppelen'}
  2401 {'Er zijn nog bestanden geopend. Sluit deze eerst'}
  2404 {'De verbinding is in gebruik'}
  3 {'Map niet gevonden'}
  2250 {'Niet gekoppeld. Kies Stations koppelen'}
  53 {'Netwerkpad niet gevonden. Controleer de servernaam en verbinding'}
  67 {'Gedeelde map niet gevonden. Controleer de mapnaam'}
  64 {'Netwerkverbinding verbroken'}
  1201 {'Verbinding met het opgeslagen station niet beschikbaar'}
  1222 {'Geen netwerkverbinding beschikbaar'}
  1231 {'Netwerk niet bereikbaar'}
  1232 {'Server niet bereikbaar'}
  1909 {'Account vergrendeld. Neem contact op met de beheerder'}
  1330 {'Netwerkwachtwoord verlopen'}
  1331 {'Netwerkaccount uitgeschakeld'}
  {$_ -in 85,1202} {'Stationsletter bezet of ander doel'}
  1219 {'Ander account actief voor deze server'}
  5 {'Geen toegang. Controleer rechten en referenties'}
  {$_ -in 86,1326} {'Controleer Windows-referenties en account'}
  1460 {'Tijdslimiet bereikt'}
  default {"Niet bereikbaar (Windows $code)"}
 }
}
function Get-ShareHealth($Summary,[switch]$Repair,[switch]$Manual,[int]$Budget=7500){
 $Summary.NAS='Uit'
 $Summary.Stations=@()
 $entries=@(Get-NetworkEntries $c)
 if(!$entries.Count){return}
 Initialize-DriveCheck
 if($Manual){[PwmDrive]::Reset()}
 $keys=@{}
 foreach($item in $entries){
  if(Test-NetworkEntry $item){$key=Get-NetworkKey $item;$keys[$key]++}
 }
 $number=0
 $jobs=@(foreach($share in $entries){
  $number++
  if(!(Test-NetworkEntry $share) -or $keys[(Get-NetworkKey $share)] -ne 1){
   @{Letter='?';Invalid=$true}
   continue
  }
  if($share.ManualOnly){continue}
  $letter=$share.Drive.ToUpperInvariant()
  $label=if($letter){$letter}else{"UNC $number"}
  $counted=($share.IncludeStatus -ne $false)
  @{Letter=$label;Informational=(!$counted);Task=[PwmDrive]::Start($letter,$share.Path.TrimEnd('\'),($Repair -and [bool]$letter))}
 })
 $timeout=$Budget
 $watch=[Diagnostics.Stopwatch]::StartNew()
 foreach($job in $jobs){
  $letter=$job.Letter
  if($job.Invalid){$message='Ongeldige of dubbele stationsregel';$code=-1}
  else{
   $left=[Math]::Max(0,[int]($timeout-$watch.ElapsedMilliseconds))
   if($job.Task.Wait($left)){$code=$job.Task.Result}
   else{$code=1460;$Summary.Recycle=$true}
   $message=Get-DriveMessage $code
  }
  if($job.Informational){
   $Summary.Stations+="$letter $message (informatie)"
   "INFO: NAS $letter $message"
   continue
  }
  $Summary.Stations+="$letter $message"
  if($code -gt 0){"INFO: Station $letter · Windows-fout $code"}
  if($code -eq 0){
   if($Summary.NAS -eq 'Uit'){$Summary.NAS='OK'}
   "OK: NAS $letter $message"
  }else{
   $Summary.NAS='Fout'
   "WAARSCHUWING: NAS $letter $message"
  }
 }
}

# Only called by the isolated helper. Never use user input in a shell command.
function Invoke-NetworkTool($request){
 $op=$request.Operation
 if($op -isnot [string] -or $op -notin 'List','Browse','Test','Connect','Disconnect'){throw 'Onbekende actie.'}
 if($op -eq 'List'){
  $rows=@(foreach($mapping in Get-SmbMapping -ErrorAction Stop){
   $letter=[string]$mapping.LocalPath
   $row=[pscustomobject]@{Drive=$letter;Path=[string]$mapping.RemotePath;State=[string]$mapping.Status}
   if(Test-NetworkEntry $row){$row}
  })
  return @{Items=$rows;Used=@([Environment]::GetLogicalDrives()|ForEach-Object {$_.Substring(0,2)})}
 }
 Initialize-DriveCheck
 if($op -eq 'Browse'){
  $server=$request.Server
  if(!(Test-NetworkServer $server)){throw 'Ongeldige servernaam.'}
  try{
   $items=@(foreach($name in [PwmDrive]::Shares($server)){
    $unc="\\$server\$name"
    if(Test-ShareEntry '' $unc -AllowUNC){$unc}
   })
   return @{Items=$items;Code=0}
  }catch{return @{Code=5;Message='Delen opvragen mislukt. Controleer je rechten of vul het pad zelf in.'}}
 }
 if(!(Test-NetworkEntry $request)){throw 'Controleer het netwerkpad.'}
 $drive=$request.Drive
 $path=$request.Path.TrimEnd('\')
 $watch=[Diagnostics.Stopwatch]::StartNew()
 if($op -eq 'Disconnect'){
  $code=[PwmDrive]::Disconnect($drive,$path)
 }elseif($op -eq 'Test'){
  $code=[PwmDrive]::ReadDirectory($path)
 }else{
  [PwmDrive]::Reset()
  $code=[PwmDrive]::Start($drive,$path,$true).GetAwaiter().GetResult()
 }
 $ms=$watch.ElapsedMilliseconds
 $message=Get-DriveMessage $code
 if($code -eq 0){
  if($op -eq 'Disconnect'){$message='Ontkoppeld'}
  else{
   if($op -eq 'Test'){$message='Map leesbaar'}
   $gb=[PwmDrive]::FreeGB($path)
   if($gb -ge 0){$message+=" · $gb GB beschikbaar"}
  }
 }
 return @{Code=$code;Message=$message;Milliseconds=$ms}
}
