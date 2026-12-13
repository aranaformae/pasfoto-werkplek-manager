Option Explicit
Dim sh,fs,p
Set sh=CreateObject("WScript.Shell")
Set fs=CreateObject("Scripting.FileSystemObject")
p=fs.BuildPath(sh.ExpandEnvironmentStrings("%LOCALAPPDATA%"),"PasfotoWerkplek\Bootstrap.vbs")
sh.Run "wscript.exe //B //NoLogo " & Chr(34) & p & Chr(34) & " Startup",0,False
