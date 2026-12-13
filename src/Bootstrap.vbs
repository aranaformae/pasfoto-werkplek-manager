Option Explicit
Dim sh,fs,root,mode,cmd,rc,wscriptExe
Set sh=CreateObject("WScript.Shell")
Set fs=CreateObject("Scripting.FileSystemObject")
root=fs.GetParentFolderName(WScript.ScriptFullName)
mode="Startup"
If WScript.Arguments.Count>0 Then mode=WScript.Arguments(0)
Select Case LCase(mode)
 Case "startup", "unlock", "tray", "settings", "updates"
 Case Else: WScript.Quit 2
End Select
wscriptExe=sh.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\wscript.exe"
sh.CurrentDirectory=root
If fs.FileExists(fs.BuildPath(root,"UpdateJournal.json")) Or fs.FileExists(fs.BuildPath(root,"UpdatePause.flag")) Then
 rc=sh.Run(Q(wscriptExe)&" //B //NoLogo "&Q(fs.BuildPath(root,"UpdateHost.vbs"))&" Recover",0,True)
 If rc<>0 Then WScript.Quit rc
End If
cmd=Q(wscriptExe)&" //B //NoLogo "&Q(fs.BuildPath(root,"App\TaskHost.vbs"))&" "&mode
rc=sh.Run(cmd,0,True)
WScript.Quit rc
Function Q(ByVal x): Q=Chr(34)&x&Chr(34): End Function
