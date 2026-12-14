# Validate both editor input and imported legacy settings before contacting Windows.
function Test-ShareEntry($letter,$target){
 if($letter -isnot [string] -or $target -isnot [string]){return $false}
 if($letter -notmatch '^[A-Za-z]:$' -or $target -notmatch '^\\\\[a-zA-Z0-9_][a-zA-Z0-9._-]*\\[^\\/:*?"<>|\x00-\x1f]+(?:\\[^\\/:*?"<>|\x00-\x1f]+)*\\?$'){return $false}
 return $target -notmatch '[. ](\\|$)'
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
 if(!@($c.NetworkShares).Count){return}
 Initialize-DriveCheck
 if($Manual){[PwmDrive]::Reset()}
 $jobs=@(foreach($share in $c.NetworkShares){
  $letter=[string]$share.Drive
  if(!(Test-ShareEntry $letter $share.Path) -or @($c.NetworkShares|Where-Object Drive -eq $letter).Count -ne 1){
   @{Letter='?';Invalid=$true}
   continue
  }
  $letter=$letter.ToUpperInvariant()
  @{Letter=$letter;Task=[PwmDrive]::Start($letter,$share.Path.TrimEnd('\'),[bool]$Repair)}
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
