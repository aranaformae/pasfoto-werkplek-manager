param([scriptblock]$Preview)
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
. (Join-Path $PSScriptRoot 'Configuratie.ps1')
$path=Join-Path $PSScriptRoot 'config.json'
$c=Read-WorkConfig $path
$body=@'
<Border Style="{StaticResource Card}" BorderBrush="#DA232C" BorderThickness="4,0,0,0"><StackPanel>
 <TextBlock Name="Installed" FontSize="17" FontWeight="SemiBold"/>
 <TextBlock Name="Status" Style="{StaticResource Hint}"/>
 <WrapPanel Margin="0,10,0,0">
  <Button Name="Check" Content="Controleren"/><Button Name="Apply" Content="Installeren"/>
  <Button Name="History" Content="Updategeschiedenis"/><Button Name="Rollback" Content="Vorige versie"/>
 </WrapPanel>
</StackPanel></Border>
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Text="Automatische updates" Style="{StaticResource Section}"/>
 <Grid>
  <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="18"/><ColumnDefinition/></Grid.ColumnDefinitions>
  <StackPanel><TextBlock Text="Kanaal"/><ComboBox Name="Channel" SelectedValuePath="Tag">
   <ComboBoxItem Tag="stable" Content="Stable · Alleen stabiele versies"/><ComboBoxItem Tag="beta" Content="Beta · Ook testversies"/>
  </ComboBox>
  <TextBlock Text="Controle-interval (1–168 uur)"/><TextBox Name="Interval"/></StackPanel>
  <StackPanel Grid.Column="2"><TextBlock Text="Modus"/><ComboBox Name="Mode" SelectedValuePath="Tag">
   <ComboBoxItem Tag="manual" Content="Manual · Handmatig"/>
   <ComboBoxItem Tag="notify" Content="Notify · Alleen melden"/>
   <ComboBoxItem Tag="idle" Content="Idle · Bij inactiviteit"/>
   <ComboBoxItem Tag="startup" Content="Startup · Bij opstarten"/>
  </ComboBox>
  <TextBlock Text="Inactiviteit voor Idle (1–120 minuten)"/><TextBox Name="Idle"/></StackPanel>
 </Grid>
 <TextBlock Text="Onderhoudsvenster voor Idle (HH:mm-HH:mm, leeg voor elk tijdstip)"/>
 <TextBox Name="WindowTime"/>
 <CheckBox Name="Notify" Content="Windows-melding bij een nieuwe release"/>
</StackPanel></Border>
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Text="GitHub-repository (eigenaar/project)"/>
 <TextBox Name="Repo"/>
 <TextBlock Name="KeyStatus" Style="{StaticResource Hint}"/>
</StackPanel></Border>
'@
$actions='<Button Content="Annuleren" IsCancel="True"/><Button Name="Save" Content="Opslaan" Style="{StaticResource Primary}"/>'
$f=New-ManagerWindow $c 'Software-updates' $body $actions 790 828
$v=(Get-Content (Join-Path $PSScriptRoot 'version.json') -Raw|ConvertFrom-Json).version
$f.FindName('Installed').Text="Geïnstalleerd  ·  $(Get-ManagerVersion)  ·  v$v"
$status=Join-Path $base 'UpdateStatus.json'
$msg='Nog geen updatecontrole.'
if(Test-Path $status){try{$msg=(Get-Content $status -Raw|ConvertFrom-Json).Message}catch{$msg='Status niet beschikbaar.'}}
$f.FindName('Status').Text=$msg
$repo=$f.FindName('Repo')
$repo.Text=$c.UpdateRepo
$channel=$f.FindName('Channel')
$channel.SelectedValue=$c.UpdateChannel
$mode=$f.FindName('Mode')
$mode.SelectedValue=$c.UpdateMode
$interval=$f.FindName('Interval')
$interval.Text=[string]$c.UpdateIntervalHours
$idle=$f.FindName('Idle')
$idle.Text=[string]$c.UpdateIdleMinutes
$window=$f.FindName('WindowTime')
if($c.UpdateWindowStart){$window.Text=$c.UpdateWindowStart+'-'+$c.UpdateWindowEnd}
$notify=$f.FindName('Notify')
$notify.IsChecked=$c.UpdateNotify
$f.FindName('KeyStatus').Text=if(Test-Path "$base\UpdatePublicKey.xml"){'Publieke sleutel aanwezig. Handtekening en SHA256 worden gecontroleerd.'}else{'Geen publieke sleutel. Updates zijn geblokkeerd.'}
function SaveUpdate {
 if(!$channel.SelectedValue -or !$mode.SelectedValue){throw 'Kies een kanaal en een modus.'}
 if($repo.Text -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' -or $repo.Text -match '\.\.') {throw 'Ongeldige repository'}
 $h=0;$m=0;if(![int]::TryParse($interval.Text,[ref]$h) -or $h -lt 1 -or $h -gt 168){throw 'Interval: 1-168 uur'};if(![int]::TryParse($idle.Text,[ref]$m) -or $m -lt 1 -or $m -gt 120){throw 'Inactiviteit: 1-120 minuten'}
 $s='';$e='';if($window.Text){if($window.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$'){throw 'Gebruik HH:mm-HH:mm'};$s=$window.Text.Substring(0,5);$e=$window.Text.Substring(6,5);if($s -eq $e){throw 'Begin en einde mogen niet gelijk zijn'}}
 $c=Read-WorkConfig $path;$c.UpdateRepo=$repo.Text;$c.UpdateChannel=[string]$channel.SelectedValue;$c.UpdateMode=[string]$mode.SelectedValue;$c.UpdateIntervalHours=$h;$c.UpdateIdleMinutes=$m;$c.UpdateWindowStart=$s;$c.UpdateWindowEnd=$e;$c.UpdateNotify=$notify.IsChecked
 Save-WorkConfig $path $c
}
function Go($m){
 try{
  $label=@{Check='Controleren op updates';Apply='Installatie voorbereiden';History='Updategeschiedenis openen';Rollback='Herstel voorbereiden'}
  Show-ManagerActivity $f ($label[$m]+'…')
  SaveUpdate
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -WorkingDirectory $base -ArgumentList ('//B //NoLogo "'+(Join-Path $base 'UpdateHost.vbs')+'" '+$m)
  $f.Close()
 }catch{Show-ManagerError $f $_.Exception.Message}
}
$f.FindName('Save').Add_Click({try{SaveUpdate;$f.Close()}catch{Show-ManagerError $f $_.Exception.Message}})
$f.FindName('Check').Add_Click({Go 'Check'})
$f.FindName('Apply').Add_Click({Go 'Apply'})
$f.FindName('History').Add_Click({Go 'History'})
$f.FindName('Rollback').Add_Click({Go 'Rollback'})
if($Preview){& $Preview $f}else{[void]$f.ShowDialog()}
