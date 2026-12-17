# Disposable GitHub-hosted runner only. Never run on a workstation.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$root=Split-Path $PSScriptRoot -Parent
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
if(Test-Path $base){throw 'Existing installation'}
$app=Join-Path $base 'App'
$backups=Join-Path $base 'Backups'
$journal=Join-Path $base 'UpdateJournal.json'
$pause=Join-Path $base 'UpdatePause.flag'
$state=Join-Path $base 'UpdateStatus.json'
$ready=Join-Path $base 'TrayReady.json'
$blocked=Join-Path $base 'UpdateBlocked.json'
$keyfile=Join-Path $base 'UpdatePublicKey.xml'
$log=Join-Path $base 'Update.log'
$history=Join-Path $base 'UpdateHistory.log'
$Mode='Apply'
function Assert($condition,$message){if(!$condition){throw $message}}
$fixture=Join-Path $env:RUNNER_TEMP 'fixture'
$null=New-Item -ItemType Directory $fixture,$app -Force
Copy-Item "$root\src","$root\tools" $fixture -Recurse
$src=Join-Path $fixture 'src'
$v=(Get-Content "$src\version.json" -Raw|ConvertFrom-Json).version
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new(3072,[Security.Cryptography.CspParameters]::new(24))
$rsa.PersistKeyInCsp=$false
try{
 $rsa.ToXmlString($false)|Set-Content "$fixture\release-public-key.xml" -Encoding ASCII
 $env:PWM_RELEASE_PRIVATE_KEY=$rsa.ToXmlString($true)
 & "$fixture\tools\Build-Release.ps1" -Repository $env:GITHUB_REPOSITORY -Tag "v$v"
}finally{$rsa.Dispose();Remove-Item Env:PWM_RELEASE_PRIVATE_KEY -ErrorAction SilentlyContinue}
Copy-Item "$root\release-public-key.xml" "$src\UpdatePublicKey.xml"
$c=Get-Content "$src\defaults.json" -Raw|ConvertFrom-Json
$c.UpdateMode='manual'
$c.CompanyName='Test'
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
$hash=(Get-FileHash "$app\config.json").Hash
& "$src\Installeren.ps1"
$allowedFiles=@(Get-Content "$root\tools\package-files.txt")
$installedFiles=@(Get-ChildItem -LiteralPath $app -Force|Where-Object Name -ne 'config.json'|ForEach-Object {$_.Name})
Assert (!(Compare-Object $allowedFiles $installedFiles)) 'Unexpected file set in installed application'
foreach($name in $allowedFiles){
 $installed=Join-Path $app $name
 Assert ([IO.File]::Exists($installed)) "Installer skipped $name"
 Assert ((Get-FileHash -LiteralPath $installed).Hash -eq (Get-FileHash -LiteralPath (Join-Path $src $name)).Hash) "Installer changed $name"
}
Write-Host 'Installer matches package allowlist OK'
$null=New-Item -ItemType Directory $backups -Force
Assert ((Get-FileHash $keyfile).Hash -eq (Get-FileHash "$root\release-public-key.xml").Hash) 'Installed key mismatch'
$keyfile="$fixture\dist\UpdatePublicKey.xml"
Assert ((Get-FileHash "$app\config.json").Hash -eq $hash) 'Installer changed config'
Assert ((Get-ChildItem $base -Filter 'Legacy-*').Count -eq 1) 'No legacy backup'
$ast=[Management.Automation.Language.Parser]::ParseFile("$base\UpdateWorker.ps1",[ref]$null,[ref]$null)
foreach($fn in $ast.FindAll({param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst]},$true)){
 . ([scriptblock]::Create($fn.Extent.Text))
}
try{
 if(!(WaitTray $v)){LaunchTray;Assert (WaitTray $v) 'Tray failed'}
 Write-Host 'Installer, legacy backup and live tray OK'
 function Download($url,$path){Copy-Item (Join-Path "$fixture\dist" (Split-Path $url -Leaf)) $path}
 $assets=Get-ChildItem "$fixture\dist" | Select-Object Name,@{n='size';e={$_.Length}}
 $rel=@{Version=$v;Release=@{tag_name="v$v";assets=$assets}}
 $work=New-Item -ItemType Directory "$base\Update-fixture"
 $sigFile="$fixture\dist\manifest.sig"
 $signature=[IO.File]::ReadAllBytes($sigFile)
 $signature[0]=$signature[0] -bxor 1
 [IO.File]::WriteAllBytes($sigFile,$signature)
 try{StageRelease $c $rel $work.FullName;throw 'Accepted invalid signature'}catch{if($_.Exception.Message -notlike '*handtekening*'){throw}}
 $signature[0]=$signature[0] -bxor 1
 [IO.File]::WriteAllBytes($sigFile,$signature)
 $zip="$fixture\dist\PasfotoWerkplek-$v.zip"
 $data=[IO.File]::ReadAllBytes($zip)
 $data[0]=0
 [IO.File]::WriteAllBytes($zip,$data)
 try{StageRelease $c $rel $work.FullName;throw 'Accepted corruption'}catch{if($_.Exception.Message -notlike '*SHA256*'){throw}}
 $data[0]=80
 [IO.File]::WriteAllBytes($zip,$data)
 $stage=StageRelease $c $rel $work.FullName
 '{"version":"3.1.4","bootstrapProtocol":1}'|Set-Content "$app\version.json"
 # Keep a log reader alive across the actual directory swap. Use a disposable
 # executable instead of Notepad so this test never touches a desktop session.
 $trayAst=[Management.Automation.Language.Parser]::ParseFile("$app\Tray.ps1",[ref]$null,[ref]$null)
 $openLog=$trayAst.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Open-WorkLog'},$true)
 . ([scriptblock]::Create($openLog.Extent.Text))
 $reader=Join-Path $base 'TrialReader.exe'
 Add-Type -OutputAssembly $reader -OutputType WindowsApplication -TypeDefinition @'
using System;
using System.IO;
using System.Threading;
public class TrialReader {
 public static void Main(string[] args){
  try{
   using(var stream=File.Open(args[0],FileMode.Open,FileAccess.Read,FileShare.ReadWrite)){
    File.WriteAllText(args[0]+".reading",Environment.CurrentDirectory);
    for(int i=0;i<900 && !File.Exists(args[0]+".stop");i++) Thread.Sleep(100);
   }
  }finally{File.WriteAllText(args[0]+".done","done");}
 }
}
'@
 function Start-Reader($viewer,$log,$working){
  Start-Process -FilePath $viewer -WorkingDirectory $working -ArgumentList ('"'+$log+'"')
 }
 function Wait-Marker($file){
  for($i=0;$i -lt 100;$i++){if(Test-Path -LiteralPath $file){return};Start-Sleep -Milliseconds 100}
  throw 'Log reader timeout'
 }
 $trialDir=Join-Path $base 'TrialApp'
 $null=New-Item -ItemType Directory $trialDir
 $sample=Join-Path $base 'Trial.log'
 Set-Content $sample 'Fixture'
 try{
  Start-Reader $reader $sample $trialDir
  Wait-Marker "$sample.reading"
  $held=$false
  try{[IO.Directory]::Move($trialDir,$trialDir+'-moved')}
  catch{$held=($_.Exception.GetBaseException().HResult -band 65535) -in 5,32,33}
  if($held){Write-Host 'Reproduced folder lock with viewer working directory inside App'}
  else{Write-Host 'No folder lock observed on this Windows build'}
 }finally{Set-Content "$sample.stop" 'stop';Wait-Marker "$sample.done"}
 $startupLog=Join-Path $base 'Opstart.log'
 try{
  & {param($log) Open-WorkLog $reader} $startupLog
  Wait-Marker "$startupLog.reading"
  Assert ((Get-Content "$startupLog.reading" -Raw) -eq $base) 'Unsafe log viewer working directory'
  ApplyStage $stage $v $c
  Assert (!(Test-Path "$startupLog.done")) 'Reader ended before swap'
  Write-Host 'Live log reader remained open across signed fixture update OK'
 }finally{Set-Content "$startupLog.stop" 'stop';Wait-Marker "$startupLog.done"}
 Assert ((VersionOf $app) -eq $v -and (Get-FileHash "$app\config.json").Hash -eq $hash -and !(Test-Path $journal)) 'Swap failed'
 Write-Host 'Signed ZIP, hash rejection, swap and new tray OK'
 $Mode='Rollback'
 $previous=Get-ChildItem $backups -Directory|Select-Object -First 1
 Copy-Item $previous.FullName $stage -Recurse
 TestPackage $stage '3.1.4'
 ApplyStage $stage '3.1.4' $c
 Assert ((VersionOf $app) -eq '3.1.4' -and (LoadConfig).UpdateMode -eq 'manual') 'Rollback failed'
 PauseTray
 Remove-Item $ready -ErrorAction SilentlyContinue
 $id='20000101-000000-abcdef12'
 SaveJson $journal @{BackupId=$id;NewVersion=$v}
 [IO.Directory]::Move($app,(Join-Path $backups $id))
 & cscript.exe //NoLogo "$base\Bootstrap.vbs" Invalid
 Assert ($LASTEXITCODE -eq 2) 'Bootstrap mode validation'
 Start-Process wscript.exe -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+$base+'\Bootstrap.vbs" Tray')
 Assert (WaitTray '3.1.4') 'Bootstrap recovery failed'
 Assert (!(Test-Path $journal) -and (Test-Path $blocked)) 'Journal recovery failed'
 Write-Host 'Rollback and bootstrap after interrupted swap OK'
 . "$app\Configuratie.ps1"
 function Assert-TaskState([bool]$expected){
  $tasks=@(Get-ManagerTasks)
  Assert ($tasks.Count -eq 3) 'Incomplete task set'
  foreach($task in $tasks){Assert ($task.Enabled -eq $expected) "Unexpected task state $($task.Name)"}
 }
 function Save-StartChoice([bool]$wanted){
  & "$app\Instellingen.ps1" -Preview {
   param($editor)
   $editor.Show()
   $box=$editor.FindName('AutoStartManager')
   if(!$box.IsEnabled -or $box.IsChecked -ne (!$wanted)){throw 'Unexpected auto-start preference'}
   $box.IsChecked=$wanted
   $editor.FindName('Save').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
   if($editor.IsVisible){throw $editor.FindName('Feedback').Text}
  }
  Assert-TaskState $wanted
 }
 Assert-TaskState $true
 try{Set-ManagerAutoStart $false {throw 'fixture save failure'};throw 'Failure ignored'}
 catch{if($_.Exception.Message -ne 'fixture save failure'){throw}}
 Assert-TaskState $true
 Save-StartChoice $false
 Assert (WaitTray '3.1.4') 'Changing startup stopped the running tray'
 PauseTray
 Remove-Item $ready,$pause -ErrorAction SilentlyContinue
 & "$src\Installeren.ps1"
 Assert-TaskState $false
 Start-Process wscript.exe -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+$app+'\StartTray.vbs"')
 Assert (WaitTray $v) 'Manual tray launch failed'
 Assert-TaskState $false
 Save-StartChoice $true
 Write-Host 'Auto-start: three real tasks, failed save rollback, reinstall, manual tray and re-enable OK'
}finally{
 if(Test-Path "$base\Opstart.log"){Get-Content "$base\Opstart.log" -Tail 12}
 if(Test-Path $log){Get-Content $log -Tail 12}
 PauseTray
 Remove-Item $ready -ErrorAction SilentlyContinue
}
