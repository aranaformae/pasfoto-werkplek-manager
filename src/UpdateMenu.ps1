$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
$path=Join-Path $PSScriptRoot 'config.json';$c=MergeConfig (Get-Content -LiteralPath $path -Raw|ConvertFrom-Json)
$f=New-Object Windows.Forms.Form;$f.Text='Pasfoto Werkplek | Updates';$f.Size='720,665';$f.StartPosition='CenterScreen';$f.AutoScroll=$true
function Label($s,$y){$l=New-Object Windows.Forms.Label;$l.Text=$s;$l.SetBounds(18,$y,660,22);$f.Controls.Add($l)}
function TextBox($s,$y){$t=New-Object Windows.Forms.TextBox;$t.Text=$s;$t.SetBounds(18,$y,650,25);$f.Controls.Add($t);return $t}
function Combo($values,$value,$y){$t=New-Object Windows.Forms.ComboBox;$t.DropDownStyle='DropDownList';$t.SetBounds(18,$y,650,25);[void]$t.Items.AddRange([object[]]$values);$t.SelectedItem=$value;if($t.SelectedIndex -lt 0){$t.SelectedIndex=0};$f.Controls.Add($t);return $t}
function Btn($s,$x,$y,$action){$b=New-Object Windows.Forms.Button;$b.Text=$s;$b.SetBounds($x,$y,155,32);$b.Add_Click($action);$f.Controls.Add($b)}
$v=(Get-Content (Join-Path $PSScriptRoot 'version.json') -Raw|ConvertFrom-Json).version
Label "Geinstalleerd: $v" 12
$status=Join-Path $base 'UpdateStatus.json';$msg='Nog geen updatecontrole.';if(Test-Path $status){try{$msg=(Get-Content $status -Raw|ConvertFrom-Json).Message}catch{}}
Label $msg 36
Label 'GitHub-repository (owner/repo)' 66;$repo=TextBox $c.UpdateRepo 89
Label 'Kanaal: stable of beta (beta bevat ook stable)' 120;$channel=Combo @('stable','beta') $c.UpdateChannel 143
Label 'Modus: manual, notify, idle, startup' 174;$mode=Combo @('manual','notify','idle','startup') $c.UpdateMode 197
Label 'Controle-interval in uren (1-168)' 228;$interval=TextBox $c.UpdateIntervalHours 251
Label 'Minuten inactiviteit voor idle-modus (1-120)' 282;$idle=TextBox $c.UpdateIdleMinutes 305
Label 'Onderhoudsvenster (HH:mm-HH:mm); leeg = geen tijdsbeperking' 336;$window=TextBox $(if($c.UpdateWindowStart){$c.UpdateWindowStart+'-'+$c.UpdateWindowEnd}else{''}) 359
$notify=New-Object Windows.Forms.CheckBox;$notify.Text='Windows-melding bij nieuwe release';$notify.Checked=$c.UpdateNotify;$notify.SetBounds(18,391,650,26);$f.Controls.Add($notify)
$key=Join-Path $base 'UpdatePublicKey.xml';Label $(if(Test-Path $key){'Vertrouwde publieke sleutel aanwezig.'}else{'Geen publieke sleutel: updates geblokkeerd.'}) 422
function SaveUpdate {
 if($repo.Text -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' -or $repo.Text -match '\.\.') {throw 'Ongeldige repository'}
 $h=0;$m=0;if(![int]::TryParse($interval.Text,[ref]$h) -or $h -lt 1 -or $h -gt 168){throw 'Interval: 1-168 uur'};if(![int]::TryParse($idle.Text,[ref]$m) -or $m -lt 1 -or $m -gt 120){throw 'Inactiviteit: 1-120 minuten'}
 $s='';$e='';if($window.Text){if($window.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$'){throw 'Gebruik HH:mm-HH:mm'};$s=$window.Text.Substring(0,5);$e=$window.Text.Substring(6,5);if($s -eq $e){throw 'Begin en einde mogen niet gelijk zijn'}}
 $c=MergeConfig (Get-Content -LiteralPath $path -Raw|ConvertFrom-Json);$c.UpdateRepo=$repo.Text;$c.UpdateChannel=[string]$channel.SelectedItem;$c.UpdateMode=[string]$mode.SelectedItem;$c.UpdateIntervalHours=$h;$c.UpdateIdleMinutes=$m;$c.UpdateWindowStart=$s;$c.UpdateWindowEnd=$e;$c.UpdateNotify=$notify.Checked
 $tmp=$path+'.update.tmp';$c|ConvertTo-Json -Depth 20|Set-Content -LiteralPath $tmp -Encoding UTF8;[IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)
}
function Go($m){try{SaveUpdate;$f.Close();Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $base 'UpdateHost.vbs')+'" '+$m)}catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message)}}
Btn 'Opslaan' 18 452 {try{SaveUpdate;$f.Close()}catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message)}}
Btn 'Controleren' 180 452 {Go 'Check'};Btn 'Installeren' 342 452 {Go 'Apply'};Btn 'Vorige versie' 504 452 {Go 'Rollback'}
Btn 'Updategeschiedenis' 18 492 {Go 'History'}
Label 'Digitale handtekening en SHA256 zijn verplicht; rollback is automatisch.' 540
[void]$f.ShowDialog();$f.Dispose()
