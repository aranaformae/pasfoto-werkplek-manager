param([switch]$Automatic,[scriptblock]$Preview)
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'PasfotoWerkplek'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
if($Automatic -and (Get-Maintenance)){return}
# Recheck under the settings mutex, even when launched independently of the tray.
$c=Read-WorkConfig (Join-Path $PSScriptRoot 'config.json')
$ruleFile=Join-Path $base 'Mapcontrole.json'
$reportFile=Join-Path $base 'Mapcontrole-status.json'
. (Join-Path $PSScriptRoot 'Mapregels.ps1')
$minutes=Get-FolderInterval $ruleFile
$historyFile=Join-Path $base 'Mapcontrole-historie.json'
$rules=[Collections.ArrayList]::new()
foreach($saved in (Read-FolderRules $ruleFile)){[void]$rules.Add($saved)}

if($Automatic){
 $totals=[ordered]@{Paused=$false;Time=(Get-Date).ToString('yyyy-MM-dd HH:mm');Active=0;Blocked=0;Minutes=$minutes;Found=0;Removed=0;Skipped=0;Errors=0}
 foreach($saved in $rules){
  if((Get-Maintenance)){$totals.Paused=$true;break}
  if(!$saved.Enabled){continue}
  $totals.Active++
  # Check the complete set before deleting from either side of a conflict.
  $conflict=$false
  foreach($other in $rules){
   if(!$other.Enabled -or [object]::ReferenceEquals($saved,$other)){continue}
   if(Test-FolderOverlap $saved.Path $other.Path){$conflict=$true;break}
  }
  if($conflict){$totals.Errors++;continue}
  try{
   $run=Invoke-FolderRule $saved -Automatic
   foreach($key in 'Blocked','Found','Removed','Skipped','Errors'){$totals[$key]+=$run.$key}
  }catch{$totals.Errors++}
 }
 if((Get-Maintenance)){$totals.Paused=$true}
 $totals|ConvertTo-Json|Set-Content -LiteralPath $reportFile -Encoding UTF8
 if($totals.Active){
  $reason=if($totals.Blocked){'Limit'}elseif($totals.Errors){'Error'}elseif($totals.Paused){'Paused'}else{'Cleanup'}
  $level=if($totals.Blocked -or $totals.Errors){1}else{0}
  Write-WorkEvent Folders $reason $level 0 $totals.Removed
 }
 $previous=@()
 if(Test-Path -LiteralPath $historyFile){
  try{$previous=@((Get-Content -LiteralPath $historyFile -Raw|ConvertFrom-Json).Rounds|Select-Object -First 49)}catch{$previous=@()}
 }
 @{Rounds=(@($totals)+$previous)}|ConvertTo-Json -Depth 4|Set-Content -LiteralPath $historyFile -Encoding UTF8
 return
}

Add-Type -AssemblyName System.Windows.Forms
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
$body=@'
<Border Style="{StaticResource Card}"><StackPanel>
 <DockPanel>
  <WrapPanel DockPanel.Dock="Right"><Button Name="NewRule" Content="Nieuwe map"/><Button Name="Disable" Content="Pauzeren"/><Button Name="Forget" Content="Regel verwijderen"/></WrapPanel>
  <TextBlock Text="Opgeslagen mappen" Style="{StaticResource Section}"/>
 </DockPanel>
 <ListBox Name="RuleList" MaxHeight="120" MinHeight="42" Margin="0,6" BorderBrush="#DDDDDD"/>
 <DockPanel><Button Name="History" Content="Historie" DockPanel.Dock="Right"/>
  <ComboBox Name="Interval" Width="100" DockPanel.Dock="Right"/>
  <TextBlock Text="Interval in minuten voor alle mappen" VerticalAlignment="Center"/></DockPanel>
 <TextBlock Name="LastRun" Style="{StaticResource Hint}"/>
</StackPanel></Border>
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Name="EditTitle" Style="{StaticResource Section}"/>
 <TextBlock Text="Lokale map of netwerkmap"/>
 <DockPanel><Button Name="Browse" DockPanel.Dock="Right" Content="Bladeren…" Margin="8,4,0,7"/><TextBox Name="Folder"/></DockPanel>
 <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="180"/><ColumnDefinition Width="16"/><ColumnDefinition/></Grid.ColumnDefinitions>
  <StackPanel><TextBlock Text="Bewaartermijn (dagen)"/><TextBox Name="Days"/></StackPanel>
  <StackPanel Grid.Column="2"><TextBlock Text="Bestandsfilters (bijvoorbeeld *.jpg;*.png of * voor alles)"/><TextBox Name="Filters"/></StackPanel>
 </Grid>
 <TextBlock Text="De laatste wijziging telt. Ook een pas gekopieerd bestand kan al oud genoeg zijn." Style="{StaticResource Hint}"/>
 <DockPanel><TextBox Name="Limit" DockPanel.Dock="Right" Width="92"/><TextBlock VerticalAlignment="Center" Text="Maximum per ronde (bij meer blijft de hele map staan)"/></DockPanel>
 <TextBlock Text="Bestanden uitsluiten (bijv. bewaar*;*.bak)"/><TextBox Name="Exclude"/>
 <TextBlock Text="Submappen uitsluiten op naam (bijv. Archief;Privé*)"/><TextBox Name="ExcludeDirs"/>
 <CheckBox Name="Recursive" Content="Ook bestanden in submappen controleren"/>
 <CheckBox Name="Enabled" Foreground="#AD1922" FontWeight="SemiBold" Content="Automatisch definitief verwijderen, zonder prullenbak"/>
 <TextBlock Text="Alleen zolang het systeemvak draait. Een rollback herstelt geen bestanden." Style="{StaticResource Hint}"/>
</StackPanel></Border>
'@
$actions='<Button Name="Check" Content="Proefcontrole"/><Button Content="Sluiten" IsCancel="True"/><Button Name="Save" Content="Regel opslaan" Style="{StaticResource Primary}"/>'
$f=New-ManagerWindow $c 'Mapcontrole' $body $actions 825 845
$list=$f.FindName('RuleList')
$folder=$f.FindName('Folder')
$days=$f.FindName('Days')
$filters=$f.FindName('Filters')
$recursive=$f.FindName('Recursive')
$enabled=$f.FindName('Enabled')
$feedback=$f.FindName('Feedback')
$intervalBox=$f.FindName('Interval')
foreach($n in 15,30,60,180,360,720,1440){[void]$intervalBox.Items.Add($n)}
$intervalBox.SelectedItem=$minutes
$f.FindName('History').Add_Click({
 try{
  $lines=@('Laatste 50 rondes · alle mappen samen')
  if(Test-Path -LiteralPath $historyFile){
   foreach($item in (Get-Content -LiteralPath $historyFile -Raw|ConvertFrom-Json).Rounds){
    if($item.Paused){$lines+='Onderbroken door onderhoud'}
    $lines+="$($item.Time)   ·   $($item.Removed) verwijderd   ·   $($item.Blocked) boven limiet   ·   $($item.Errors) fouten"
   }
  }
  Show-ManagerReport $c 'Maphistorie' $lines
 }catch{Show-ManagerError $f 'Historie niet leesbaar.'}
})
$last='Nog geen automatische controle uitgevoerd.'
if(Test-Path -LiteralPath $reportFile){
 try{
  $r=Get-Content -LiteralPath $reportFile -Raw|ConvertFrom-Json
  $last="Laatste controle  ·  $($r.Time)  ·  $($r.Removed) verwijderd  ·  $($r.Skipped) overgeslagen  ·  $($r.Errors) fouten"
  if($r.Paused){$last+=' · Onderbroken door onderhoud'}
  if($r.Blocked){$last+=" · Limiet overschreden bij $($r.Blocked) map(pen), niets verwijderd in die mappen."}
 }catch{$last='Resultaat van laatste controle niet leesbaar.'}
}
$f.FindName('LastRun').Text=$last
function Set-Editor {
 $feedback.Visibility='Collapsed'
 $i=$list.SelectedIndex
 $f.FindName('Forget').IsEnabled=$i -ge 0
 $f.FindName('Disable').IsEnabled=$i -ge 0 -and $rules[$i].Enabled
 if($i -lt 0){
  $f.FindName('EditTitle').Text='Nieuwe map'
  $folder.Text=''
  $days.Text='30'
  $f.FindName('Limit').Text='100'
  $f.FindName('Exclude').Text=''
  $f.FindName('ExcludeDirs').Text=''
  $filters.Text='*.jpg;*.jpeg'
  $recursive.IsChecked=$false
  $enabled.IsChecked=$false
 }else{
  $entry=$rules[$i]
  $f.FindName('EditTitle').Text='Mapregel bewerken'
  $folder.Text=$entry.Path
  $days.Text=[string]$entry.Days
  foreach($field in 'Limit','Exclude','ExcludeDirs'){$f.FindName($field).Text=[string]$entry.$field}
  $filters.Text=$entry.Filters
  $recursive.IsChecked=$entry.Recursive
  $enabled.IsChecked=$entry.Enabled
 }
}
function Show-Rules([int]$index){
 $list.Items.Clear()
 foreach($entry in $rules){
  $state=if($entry.Enabled){'Actief'}else{'Uit'}
  $line=[Windows.Controls.TextBlock]::new()
  $line.Text="$state   ·   $($entry.Days) dagen   ·   max. $($entry.Limit)   ·   $($entry.Filters)   ·   $($entry.Path)"
  $line.ToolTip=$line.Text
  $line.Margin='4,3'
  [void]$list.Items.Add($line)
 }
 $list.SelectedIndex=$index
 Set-Editor
}
function Read-Editor {
 New-FolderRule $folder.Text $days.Text $filters.Text ([bool]$recursive.IsChecked) ([bool]$enabled.IsChecked) ($f.FindName('Limit').Text) ($f.FindName('Exclude').Text) ($f.FindName('ExcludeDirs').Text)
}
function Save-List($items,$index){
 Save-FolderRules $ruleFile ($items.ToArray()) $intervalBox.SelectedItem
 $rules.Clear()
 $rules.AddRange($items)
 Show-Rules $index
}
$list.Add_SelectionChanged({Set-Editor})
$f.FindName('NewRule').Add_Click({$list.SelectedIndex=-1;Set-Editor;[void]$folder.Focus()})
$f.FindName('Browse').Add_Click({
 $picker=[Windows.Forms.FolderBrowserDialog]::new()
 try{
  $picker.Description='Kies een afzonderlijke werkmap'
  $picker.ShowNewFolderButton=$false
  if($folder.Text){$picker.SelectedPath=$folder.Text}
  if($picker.ShowDialog() -eq 'OK'){$folder.Text=$picker.SelectedPath}
 }finally{$picker.Dispose()}
})
$f.FindName('Check').Add_Click({
 try{
  $request=@{
   Path=$folder.Text;Days=$days.Text;Filters=$filters.Text;Recursive=[bool]$recursive.IsChecked
   Limit=$f.FindName('Limit').Text;Exclude=$f.FindName('Exclude').Text;ExcludeDirs=$f.FindName('ExcludeDirs').Text
  }
  $wait=New-ManagerWindow $c 'Proefcontrole' '<StackPanel><TextBlock Text="Bestanden controleren… Er wordt niets verwijderd."/><ProgressBar Height="5" Margin="0,14" IsIndeterminate="True" Foreground="#DA232C"/></StackPanel>' '<Button Content="Annuleren" IsCancel="True"/>' 650 350
  $wait.Owner=$f
  $slot=@{}
  $poll=[Windows.Threading.DispatcherTimer]::new()
  $poll.Interval=[TimeSpan]::FromMilliseconds(150)
  $poll.Add_Tick({
   $answer=Receive-Probe $slot
   if($answer){$poll.Stop();$wait.Tag=$answer;$wait.Close()}
  })
  try{
   Start-Probe $slot PreviewFolder 120 $request
   $poll.Start()
   [void]$wait.ShowDialog()
  }finally{$poll.Stop();Close-Probe $slot}
  if(!$wait.Tag){return}
  if($wait.Tag.Failure){throw $wait.Tag.Failure}
  $scan=$wait.Tag.Scan
  if(!$scan -or $scan.Removed -ne 0){throw 'Ongeldige proefcontrole.'}
  $lines=@("Geen bestanden verwijderd. Er voldoen $($scan.Found) bestanden aan de regel.",
   "Overgeslagen: $($scan.Skipped)  ·  Fouten: $($scan.Errors)  ·  Maximaal 100 voorbeelden")
  if($scan.Blocked){$lines+='WAARSCHUWING: boven de limiet. De hele map wordt overgeslagen.'}
  if($scan.Errors){$lines+='WAARSCHUWING: de controle was onvolledig. De map wordt overgeslagen.'}
  $lines+=@($scan.Sample)
  if($Preview){$f.Tag=$scan}else{Show-ManagerReport $c 'Proefcontrole' $lines}
 }catch{Show-ManagerError $f $_.Exception.Message}
})
$f.FindName('Save').Add_Click({
 try{
  $rule=Read-Editor
  $i=$list.SelectedIndex
  $items=$rules.Clone()
  for($j=0;$j -lt $items.Count;$j++){
   if($i -eq $j){continue}
   if(Test-FolderOverlap $items[$j].Path $rule.Path){throw 'Deze map overlapt een bestaande regel.'}
  }
  if($rule.Enabled){
   $child=if($rule.Recursive){'Inclusief submappen'}else{'Zonder submappen'}
   $question="Automatisch definitief verwijderen zonder prullenbak?"+[Environment]::NewLine+[Environment]::NewLine+
    "$($rule.Path)"+[Environment]::NewLine+"$($rule.Filters)  ·  $child"+[Environment]::NewLine+
    "Limiet $($rule.Limit) · elke $($intervalBox.SelectedItem) minuten. Uitgesloten bestanden: $($rule.Exclude) · submappen: $($rule.ExcludeDirs)"+[Environment]::NewLine+
    "Vanaf $($rule.Days) dagen sinds de laatste wijziging. Ook op netwerkstations. Dit kan niet ongedaan worden gemaakt."
   if([Windows.MessageBox]::Show($f,$question,'Mapcontrole inschakelen','YesNo','Warning','No') -ne 'Yes'){return}
  }
  if($i -lt 0){$i=$items.Add($rule)}else{$items[$i]=$rule}
  Save-List $items $i
 }catch{Show-ManagerError $f $_.Exception.Message}
})
$f.FindName('Disable').Add_Click({
 try{
  $i=$list.SelectedIndex
  if($i -lt 0){return}
  $items=$rules.Clone()
  $items[$i]=$items[$i].PSObject.Copy()
  $items[$i].Enabled=$false
  Save-List $items $i
 }catch{Show-ManagerError $f $_.Exception.Message}
})
$f.FindName('Forget').Add_Click({
 try{
  $i=$list.SelectedIndex
  if($i -lt 0){return}
  $items=$rules.Clone()
  $items.RemoveAt($i)
  Save-List $items -1
 }catch{Show-ManagerError $f $_.Exception.Message}
})
Show-Rules $(if($rules.Count){0}else{-1})
if($Preview){& $Preview $f}else{[void]$f.ShowDialog()}
