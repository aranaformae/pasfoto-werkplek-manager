$ErrorActionPreference='Stop'
# Reject ambiguous path syntax before any file enumeration.
function Get-CheckedDirectory([string]$Path){
 if($Path -match '^\\\\[^\\]+\\(?:[a-z]\$|admin\$|ipc\$)\\'){throw 'Gebruik een gewone gedeelde map.'}
 if(!$Path -or $Path -ne $Path.Trim() -or $Path -match '[*?"/<>|]' -or
    $Path -notmatch '^(?:[A-Za-z]:\\|\\\\[^\\:]+\\[^\\:]+\\)[^:]+' -or
    $Path -match '(?:^|\\)[^\\]*[. ](?:\\|$)'){throw 'Kies een volledig pad naar een submap.'}
 $full=[IO.Path]::GetFullPath($Path).TrimEnd('\')
 if($full -ine $Path.TrimEnd('\') -or $full -eq [IO.Path]::GetPathRoot($full).TrimEnd('\')){throw 'Een hoofdmap is niet toegestaan.'}
 if($full -match '^[A-Za-z]:'){
  $drive=[IO.DriveInfo]::new($full.Substring(0,3))
  if($drive.DriveType -eq 'Network'){
   $remote=(Get-PSDrive -Name $full.Substring(0,1) -PSProvider FileSystem -ErrorAction Stop).DisplayRoot
   if($remote -notlike '\\*'){throw 'Gebruik het volledige UNC-pad voor dit netwerkstation.'}
   return Get-CheckedDirectory ($remote.TrimEnd('\')+$full.Substring(2))
  }
  if($drive.DriveType -ne 'Fixed'){throw 'Kies een vaste schijf of een netwerkmap.'}
 }
 $system=@($env:SystemRoot,$env:ProgramFiles,${env:ProgramFiles(x86)},$env:ProgramData,(Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'))
 foreach($protected in $system){
  if(!$protected){continue}
  if(($full+'\').StartsWith($protected.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Systeem- en programmamappen zijn beschermd.'}
 }
 if($full -in @((Split-Path $env:USERPROFILE -Parent),$env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA,[Environment]::GetFolderPath('UserProfile'),[Environment]::GetFolderPath('DesktopDirectory'),[Environment]::GetFolderPath('MyDocuments'))){throw 'Kies een afzonderlijke werkmap.'}
 $dir=[IO.DirectoryInfo]::new($full)
 for($part=$dir;$part;$part=$part.Parent){
  if(!$part.Exists -or ($part.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Map niet bereikbaar of bevat een koppeling.'}
 }
 return $dir
}
# Windows file identity and metadata are checked on an open handle.
if(!('PWMFolderFile' -as [type])){
 Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public sealed class PWMFolderFile {
 [StructLayout(LayoutKind.Sequential)]
 struct Meta {
  internal FileAttributes Attributes;
  internal System.Runtime.InteropServices.ComTypes.FILETIME Created,Accessed,Written;
  internal uint Serial,High,Low,Links,IdHigh,IdLow;
 }
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
 static extern SafeFileHandle CreateFile(string name,uint access,uint share,IntPtr security,uint mode,uint flags,IntPtr template);
 [DllImport("kernel32.dll",SetLastError=true)]
 static extern bool GetFileInformationByHandle(SafeFileHandle h,out Meta data);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
 static extern uint GetFinalPathNameByHandle(SafeFileHandle h,StringBuilder path,uint size,uint flags);
 static DateTime Time(System.Runtime.InteropServices.ComTypes.FILETIME t){
  return DateTime.FromFileTimeUtc(((long)t.dwHighDateTime<<32)|(uint)t.dwLowDateTime);
 }
 public string FullName {get;private set;}
 public DateTime CreationTimeUtc {get;private set;}
 public DateTime LastWriteTimeUtc {get;private set;}
 public long Length {get;private set;}
 private string identity;
 private PWMFolderFile(){}
 static PWMFolderFile Inspect(SafeFileHandle h,string path){
  Meta m;
  if(h.IsInvalid || !GetFileInformationByHandle(h,out m) || m.Links!=1 ||
    (m.Attributes & (FileAttributes.Directory|FileAttributes.ReparsePoint|FileAttributes.Hidden|
     FileAttributes.System|FileAttributes.ReadOnly|FileAttributes.Offline))!=0) return null;
  var resolved=new StringBuilder(32768);
  uint n=GetFinalPathNameByHandle(h,resolved,(uint)resolved.Capacity,0);
  if(n==0 || n>=resolved.Capacity)return null;
  string real=resolved.ToString();
  if(real.StartsWith(@"\\?\UNC\",StringComparison.OrdinalIgnoreCase))real=@"\\"+real.Substring(8);
  else if(real.StartsWith(@"\\?\"))real=real.Substring(4);
  if(!String.Equals(real,path,StringComparison.OrdinalIgnoreCase))return null;
  return new PWMFolderFile{FullName=path,CreationTimeUtc=Time(m.Created),LastWriteTimeUtc=Time(m.Written),
   Length=((long)m.High<<32)|m.Low,identity=m.Serial+"-"+m.IdHigh+"-"+m.IdLow};
 }
 public static PWMFolderFile Read(string path){
  using(var h=CreateFile(path,0x80,7,IntPtr.Zero,3,0x00200000,IntPtr.Zero))return Inspect(h,path);
 }
 [DllImport("kernel32.dll",SetLastError=true)]
 static extern bool SetFileInformationByHandle(SafeFileHandle h,int kind,ref int disposition,uint length);
 public bool DeleteIfUnchanged(DateTime cutoff){
  // DELETE + FILE_READ_ATTRIBUTES, exclusive, OPEN_EXISTING + OPEN_REPARSE_POINT.
  using(var h=CreateFile(FullName,0x10080,0,IntPtr.Zero,3,0x00200000,IntPtr.Zero)){
   var current=Inspect(h,FullName);
   if(current==null || current.identity!=identity || current.Length!=Length ||
      current.LastWriteTimeUtc!=LastWriteTimeUtc || current.CreationTimeUtc!=CreationTimeUtc ||
      LastWriteTimeUtc.ToFileTimeUtc()<=0 || LastWriteTimeUtc>cutoff)return false;
   int remove=1;
   return SetFileInformationByHandle(h,4,ref remove,4);
  }
 }
}
'@
}
function New-FolderRule([string]$Path,[string]$Days,[string]$Filters,[bool]$Recursive,[bool]$Enabled,[string]$Limit='100',[string]$Exclude='',[string]$ExcludeDirs=''){
 if($Limit -notmatch '^[1-9][0-9]{0,3}$'){throw 'Kies een limiet van 1 tot 9999 bestanden.'}
 foreach($group in $Exclude,$ExcludeDirs){
  if(!$group){continue}
  foreach($mask in $group.Split(';')){
   if(!$mask.Trim() -or $mask -match '[\\/:<>"|\x00-\x1f]'){throw 'Gebruik uitsluitingen op naam, gescheiden door een puntkomma.'}
  }
 }
 if($Days -notmatch '^[1-9][0-9]{0,4}$' -or [int]$Days -gt 36500){throw 'Kies 1 tot 36500 hele dagen.'}
 $patterns=@(foreach($pattern in ($Filters -split ';')){
  $mask=$pattern.Trim()
  if(!$mask -or $mask -match '[\\/:<>"|\x00-\x1f]' -or $mask -in '.','..'){throw 'Gebruik bestandsnamen met * of ? en scheid filters met een puntkomma.'}
  $mask
 })
 $dir=Get-CheckedDirectory $Path
 [pscustomobject]@{Path=$dir.FullName;Days=[int]$Days;Filters=($patterns -join ';');Recursive=$Recursive;Enabled=$Enabled;Limit=[int]$Limit;Exclude=$Exclude;ExcludeDirs=$ExcludeDirs}
}
function Test-FolderOverlap([string]$left,[string]$right){
 $a=$left.TrimEnd('\')+'\'
 $b=$right.TrimEnd('\')+'\'
 return ($a.StartsWith($b,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a,[StringComparison]::OrdinalIgnoreCase))
}
function Read-FolderRules($file){
 if(![IO.File]::Exists($file)){return}
 $data=Get-Content -LiteralPath $file -Raw -Encoding UTF8|ConvertFrom-Json
 if($data.Schema -notin 1,2 -or $data.Rules -isnot [array]){throw 'Ongeldige mapinstellingen. Er wordt niets opgeruimd.'}
 foreach($entry in $data.Rules){
  if($entry.Enabled -isnot [bool] -or $entry.Recursive -isnot [bool] -or $entry.Path -isnot [string] -or $entry.Filters -isnot [string] -or $entry.Days -isnot [int] -and $entry.Days -isnot [long]){throw 'Ongeldige mapregel.'}
  if($data.Schema -eq 1){
   $entry|Add-Member NoteProperty Limit 100
   $entry|Add-Member NoteProperty Exclude ''
   $entry|Add-Member NoteProperty ExcludeDirs ''
  }
  if($entry.Limit -notmatch '^[1-9][0-9]{0,3}$' -or $entry.Exclude -isnot [string] -or $entry.ExcludeDirs -isnot [string]){throw 'Ongeldige mapbeveiliging.'}
  $entry
 }
}
function Get-FolderInterval($file){
 if(![IO.File]::Exists($file)){return 60}
 $data=Get-Content -LiteralPath $file -Raw -Encoding UTF8|ConvertFrom-Json
 if($data.Schema -eq 1){return 60}
 if($data.Minutes -notin 15,30,60,180,360,720,1440){throw 'Ongeldig controle-interval.'}
 return [int]$data.Minutes
}
function Save-FolderRules($file,[array]$rules,[int]$minutes=60){
 if($minutes -notin 15,30,60,180,360,720,1440){throw 'Ongeldig controle-interval.'}
 $tmp=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 [ordered]@{Schema=2;Minutes=$minutes;Rules=@($rules)}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $tmp -Encoding UTF8
 if([IO.File]::Exists($file)){[IO.File]::Replace($tmp,$file,[System.Management.Automation.Language.NullString]::Value)}
 else{[IO.File]::Move($tmp,$file)}
}
function Invoke-FolderRule($Rule,[switch]$Automatic){
 if($Automatic -and ($Rule.Enabled -isnot [bool] -or !$Rule.Enabled)){throw 'Regel is niet ingeschakeld.'}
 if($Rule.Recursive -isnot [bool]){throw 'Ongeldige optie voor submappen.'}
 $checked=New-FolderRule $Rule.Path $Rule.Days $Rule.Filters $Rule.Recursive $Rule.Enabled $Rule.Limit $Rule.Exclude $Rule.ExcludeDirs
 if($checked.Path -ine $Rule.Path){throw 'Het stationspad is gewijzigd. Sla de regel opnieuw op.'}
 $cutoff=[datetime]::UtcNow.AddDays(-$checked.Days)
 $result=[pscustomobject]@{Found=0;Removed=0;Blocked=0;Skipped=0;Errors=0;Bytes=[long]0;Sample=[Collections.Generic.List[string]]::new()}
 $masks=@(foreach($pattern in ($checked.Filters -split ';')){
  $escaped=[regex]::Escape($pattern).Replace('\*','.*').Replace('\?','.')
  [regex]::new(('\A'+$escaped+'\z'),[Text.RegularExpressions.RegexOptions]::IgnoreCase,[timespan]::FromMilliseconds(100))
 })
 $pending=[Collections.Generic.List[object]]::new()
 $omit=@{}
 foreach($field in 'Exclude','ExcludeDirs'){
  $omit[$field]=@(foreach($mask in $checked.$field.Split(';')){
   if(!$mask){continue}
   $escaped=[regex]::Escape($mask.Trim()).Replace('\*','.*').Replace('\?','.')
   [regex]::new(('\A'+$escaped+'\z'),[Text.RegularExpressions.RegexOptions]::IgnoreCase,[timespan]::FromMilliseconds(100))
  })
 }
 $stack=[Collections.Generic.Stack[string]]::new()
 $stack.Push($checked.Path)
 while($stack.Count){
  try{
   $dir=Get-CheckedDirectory $stack.Pop()
   if(!($dir.FullName+'\').StartsWith($checked.Path+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Buiten de gekozen map.'}
   foreach($entry in $dir.EnumerateFileSystemInfos()){
    try{
     if($entry.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)){$result.Skipped++;continue}
     $field=if($entry -is [IO.DirectoryInfo]){'ExcludeDirs'}else{'Exclude'}
     $excluded=$false
     foreach($pattern in $omit[$field]){if($pattern.IsMatch($entry.Name)){$excluded=$true;break}}
     if($excluded){$result.Skipped++;continue}
     if($entry -is [IO.DirectoryInfo]){
      if($checked.Recursive){$stack.Push($entry.FullName)}
      continue
     }
     if($entry.LastWriteTimeUtc -gt $cutoff){continue}
     $matchesFilter=$false
     foreach($mask in $masks){if($mask.IsMatch($entry.Name)){$matchesFilter=$true;break}}
     if(!$matchesFilter){continue}
     $file=[PWMFolderFile]::Read($entry.FullName)
     if(!$file -or $file.LastWriteTimeUtc -gt $cutoff -or $file.LastWriteTimeUtc.ToFileTimeUtc() -le 0){$result.Skipped++;continue}
     $result.Found++
     $result.Bytes+=$file.Length
     if($Automatic){
      if($result.Found -le $checked.Limit){$pending.Add($file)}
     }elseif($result.Sample.Count -lt 100){
      $result.Sample.Add(('{0:dd-MM-yyyy HH:mm}     {1}' -f $file.LastWriteTimeUtc.ToLocalTime(),$file.FullName.Substring($checked.Path.Length+1)))
     }
    }catch{$result.Errors++}
   }
  }catch{$result.Errors++}
 }
 # Never delete while walking a tree. A partial scan cannot establish the limit.
 if($result.Found -gt $checked.Limit){$result.Blocked=1;return $result}
 if($Automatic -and !$result.Errors){
  foreach($candidate in $pending){
   if((Get-Maintenance)){break}
   try{
    if($candidate.DeleteIfUnchanged($cutoff)){$result.Removed++}else{$result.Skipped++}
   }catch{$result.Errors++}
  }
 }
 return $result
}
