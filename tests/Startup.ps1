# Run the real startup and unlock scripts in separate 5.1 processes.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Hosted runner required'}
$env:LOCALAPPDATA=Join-Path $env:RUNNER_TEMP 'StartupTrial'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
$app=Join-Path $base 'App'
$null=New-Item -ItemType Directory $base -Force
Copy-Item (Join-Path (Split-Path $PSScriptRoot -Parent) 'src') $app -Recurse
Add-Type -ReferencedAssemblies System.Windows.Forms -OutputAssembly "$base\PWMTrial1.exe" -OutputType WindowsApplication -TypeDefinition @'
using System.Windows.Forms;
public static class TestWindow {
 [System.STAThread] public static void Main(){
  var form=new Form(); form.Text="PWM CI";
  var timer=new Timer(); timer.Interval=90000;
  timer.Tick+=delegate {form.Close();}; timer.Start(); Application.Run(form);
 }
}
'@
$c=Get-Content "$app\defaults.json" -Raw|ConvertFrom-Json
$c.TrayEnabled=$false
$c.DonationEnabled=$false
$c.InitialWait=2
$c.MinStable=0
$c.CloseSeconds=1
$c.UnlockWait=30
$c.LowGB=0
$c.LowPercent=0
$c.CriticalGB=0
$c.Apps=@(foreach($i in 1..3){
 if($i -gt 1){Copy-Item "$base\PWMTrial1.exe" "$base\PWMTrial$i.exe"}
 [pscustomobject]@{Name="Trial$i";Path="$base\PWMTrial$i.exe";Enabled=$true;Dependencies=@()}
})
$c.FocusApp='Trial2'
$c.CameraApp='Trial1'
$c|ConvertTo-Json -Depth 20|Set-Content "$app\config.json" -Encoding UTF8
function Start-Trial($mode){
 Start-Process powershell.exe -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -File "'+$app+'\Pasfoto.ps1" -Mode '+$mode) -PassThru
}
function Wait-Log($pattern){
 $until=(Get-Date).AddSeconds(30)
 do{
  if((Test-Path "$base\Opstart.log") -and (Select-String -Path "$base\Opstart.log" -SimpleMatch $pattern -Quiet)){return}
  Start-Sleep -Milliseconds 100
 }while((Get-Date) -lt $until)
 throw "Missing $pattern"
}
try{
 $unlock=Start-Trial Unlock
 Wait-Log '[Unlock] Taak gestart.'
 $startup=Start-Trial Startup
 Wait-Log '[Startup] Wacht op'
 $duplicate=Start-Trial Startup
 Wait-Log 'Tweede opstartverzoek overgeslagen'
 Wait-Log 'Opstarttaak neemt de venstercontrole over'
 foreach($proc in $unlock,$startup,$duplicate){
  if(!$proc.WaitForExit(70000) -or $proc.ExitCode -ne 0){throw 'Task failed'}
 }
 foreach($i in 1..3){
  if(@(Get-Process -Name "PWMTrial$i").Count -ne 1){throw "Missing or duplicate app $i"}
 }
 if(Select-String -Path "$base\Opstart.log" -Pattern 'FATAAL|Startprobleem|Time-out na'){throw 'Startup error'}
 Write-Host 'Unlock first, concurrent Startup and duplicate Startup: three live test windows OK'
}finally{Get-Content "$base\Opstart.log" -ErrorAction SilentlyContinue}
