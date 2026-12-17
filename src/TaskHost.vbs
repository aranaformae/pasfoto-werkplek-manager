Option Explicit
Dim sh, fs, root, mode, target, args, ps, cmd, rc, logFile, folder
Set sh = CreateObject("WScript.Shell")
Set fs = CreateObject("Scripting.FileSystemObject")
root = fs.GetParentFolderName(WScript.ScriptFullName)
mode = "Startup"
If WScript.Arguments.Count > 0 Then mode = WScript.Arguments(0)
Select Case LCase(mode)
    Case "startup"
        target = "Pasfoto.ps1"
        args = " -Mode Startup"
    Case "donation"
        target = "Pasfoto.ps1"
        args = " -Mode Donation"
    Case "focus"
        target = "Pasfoto.ps1"
        args = " -Mode Focus"
    Case "unlock"
        target = "Pasfoto.ps1"
        args = " -Mode Unlock"
    Case "tray"
        target = "TrayHost.ps1"
        args = " -Mode Tray"
    Case "settings"
        target = "TrayHost.ps1"
        args = " -Mode Settings"
    Case "cleanup"
        target = "TrayHost.ps1"
        args = " -Mode Cleanup"
    Case "folders"
        target = "TrayHost.ps1"
        args = " -Mode Folders"
    Case "network"
        target = "TrayHost.ps1"
        args = " -Mode Network"
    Case "updates"
        target = "TrayHost.ps1"
        args = " -Mode Updates"
    Case Else
        WScript.Quit 2
End Select
ps = sh.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
cmd = Quote(ps) & " -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Quote(fs.BuildPath(root, target)) & args
' Keep the replaceable App directory free during updates.
sh.CurrentDirectory = fs.GetParentFolderName(root)
On Error Resume Next
rc = sh.Run(cmd, 0, True)
If Err.Number <> 0 Then
    Err.Clear
    folder = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\PasfotoWerkplek"
    If Not fs.FolderExists(folder) Then fs.CreateFolder(folder)
    Set logFile = fs.OpenTextFile(fs.BuildPath(folder, "Opstart.log"), 8, True)
    logFile.WriteLine "[" & Now & "] [FOUT] [TaskHost] " & mode & " kon niet starten. Controleer Windows PowerShell."
    logFile.Close
    WScript.Quit 1
End If
On Error GoTo 0
WScript.Quit rc

Function Quote(ByVal value)
    Quote = Chr(34) & value & Chr(34)
End Function
