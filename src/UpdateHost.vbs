Option Explicit
Dim sh, fs, root, mode, ps, cmd, rc
Set sh=CreateObject("WScript.Shell")
Set fs=CreateObject("Scripting.FileSystemObject")
root=fs.GetParentFolderName(WScript.ScriptFullName)
mode="Auto"
If WScript.Arguments.Count>0 Then mode=WScript.Arguments(0)
Select Case LCase(mode)
 Case "auto", "autostartup", "check", "apply", "rollback", "recover", "history"
 Case Else: WScript.Quit 2
End Select
ps=sh.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
sh.CurrentDirectory=root
cmd=Q(ps) & " -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Q(fs.BuildPath(root,"UpdateWorker.ps1")) & " -Mode " & mode
rc=sh.Run(cmd,0,True)
WScript.Quit rc
Function Q(ByVal x): Q=Chr(34)&x&Chr(34): End Function
