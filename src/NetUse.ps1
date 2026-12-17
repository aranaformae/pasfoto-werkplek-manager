param([scriptblock]$Preview)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
$file=Join-Path $PSScriptRoot 'config.json'
$c=Read-WorkConfig $file
$body=@'
<StackPanel Name="Editor">
 <Border Style="{StaticResource Card}"><StackPanel>
  <DockPanel><Button Name="Refresh" Content="Vernieuwen" DockPanel.Dock="Right"/><TextBlock Text="Verbindingen in deze Windows-sessie" Style="{StaticResource Section}" VerticalAlignment="Center"/></DockPanel>
  <ListView Name="Entries" Height="119" BorderThickness="0" Margin="0,6,0,6" HorizontalContentAlignment="Stretch">
   <ListView.View><GridView>
    <GridViewColumn Header="Station" Width="85" DisplayMemberBinding="{Binding Letter}"/>
    <GridViewColumn Header="Netwerkmap" Width="368" DisplayMemberBinding="{Binding Path}"/>
    <GridViewColumn Header="Windows" Width="145" DisplayMemberBinding="{Binding Status}"/>
    <GridViewColumn Header="Beheer" Width="178" DisplayMemberBinding="{Binding Policy}"/>
   </GridView></ListView.View>
  </ListView>
  <TextBlock Name="Overview" Style="{StaticResource Hint}"/>
  <WrapPanel Margin="0,9,0,0"><Button Name="New" Content="Nieuw"/><Button Name="Open" Content="Map openen"/><Button Name="Disconnect" Content="Ontkoppelen…"/><Button Name="Remove" Content="Uit beheer halen…"/></WrapPanel>
 </StackPanel></Border>
 <Border Style="{StaticResource Card}"><StackPanel>
  <TextBlock Name="Heading" Text="Nieuwe verbinding" Style="{StaticResource Section}"/>
  <Grid>
   <Grid.ColumnDefinitions><ColumnDefinition Width="160"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
   <StackPanel><TextBlock Text="Stationsletter"/><ComboBox Name="Letter" Margin="0,4,12,4"/></StackPanel>
   <StackPanel Grid.Column="1"><TextBlock Text="Netwerkpad of servernaam"/><ComboBox Name="Remote" IsEditable="True" IsTextSearchEnabled="False" ToolTip="Bijvoorbeeld \\server\map" Margin="0,4,10,4"/></StackPanel>
   <Button Name="Browse" Grid.Column="2" Content="Mappen ophalen" VerticalAlignment="Bottom"/>
  </Grid>
  <TextBlock Text="Vul \\server\map in of zoek op servernaam. Toegang testen wijst geen letter toe." Style="{StaticResource Hint}"/>
  <WrapPanel Margin="0,8,0,0"><CheckBox Name="Automatic" Content="Automatisch verbinden en bewaken" Margin="0,4,22,4"/><CheckBox Name="Counted" Content="Meetellen voor werkplekstatus"/></WrapPanel>
  <TextBlock Name="PolicyHint" Style="{StaticResource Hint}"/>
  <WrapPanel Margin="0,12,0,0"><Button Name="Test" Content="Toegang testen"/><Button Name="Connect" Content="Verbinden"/><Button Name="Credentials" Content="Referentiebeheer"/></WrapPanel>
  <TextBlock Text="Verbinden geldt voor Windows. Opslaan bewaart de regel in de manager. Gebruik Referentiebeheer voor een apart NAS-account." Style="{StaticResource Hint}"/>
 </StackPanel></Border>
</StackPanel>
'@
$actions='<Button Name="CancelRequest" Content="Controle stoppen" Visibility="Collapsed"/><Button Name="Close" Content="Sluiten" IsCancel="True"/><Button Name="Save" Content="Opslaan" Style="{StaticResource Primary}"/>'
$win=New-ManagerWindow $c 'Net Use-toolbox' $body $actions 950 850
$ui=@{}
foreach($key in 'Editor','Entries','Refresh','Overview','New','Open','Disconnect','Remove','Heading','Letter','Remote','Browse','Automatic','Counted','PolicyHint','Test','Connect','Credentials','CancelRequest','Close','Save','Feedback'){$ui[$key]=$win.FindName($key)}
$state=@{Saved=@(Get-NetworkEntries $c);Live=@();Used=@();Slot=@{};Selected=$null;Busy=$false}
$timer=[Windows.Threading.DispatcherTimer]::new()
$timer.Interval=[TimeSpan]::FromMilliseconds(100)
function Set-ToolBusy($busy){
 $state.Busy=$busy
 $ui.Editor.IsEnabled=!$busy
 $ui.Save.IsEnabled=!$busy
 $ui.CancelRequest.Visibility=if($busy -and $state.Op -in 'List','Test','Browse'){'Visible'}else{'Collapsed'}
}
function Set-NetworkForm($row){
 $state.Selected=$row
 $ui.Heading.Text=if(!$row){'Nieuwe verbinding'}elseif($row.Managed){'Verbinding bewerken'}else{'Windows-verbinding toevoegen aan beheer'}
 $ui.Letter.Items.Clear()
 [void]$ui.Letter.Items.Add('Zonder letter')
 foreach($i in 90..65){
  $d=([string][char]$i)+':'
  if($row.Drive -eq $d -or ($d -notin $state.Used -and $d -notin $state.Saved.Drive -and $d -notin $state.Live.Drive)){[void]$ui.Letter.Items.Add($d)}
 }
 $ui.Letter.SelectedIndex=0
 if($row.Drive){$ui.Letter.SelectedItem=$row.Drive}
 $ui.Remote.Items.Clear()
 $ui.Remote.Text=[string]$row.Path
 $ui.Automatic.IsChecked=($row.Managed -and !$row.Entry.ManualOnly)
 $ui.Counted.IsChecked=($row.Entry.IncludeStatus -ne $false)
 $ui.Counted.IsEnabled=$ui.Automatic.IsChecked
 $ui.Remove.IsEnabled=[bool]$row.Managed
 $ui.Disconnect.IsEnabled=[bool]$row
 $ui.PolicyHint.Text=if($c.RepairShares){'Periodiek herstel is ingeschakeld voor automatische stations.'}else{'Periodiek stationsherstel staat uit bij Hardware en netwerk.'}
}
function Show-NetworkRows($selection,$draft=$null){
 $ui.Entries.Items.Clear()
 $seen=@{}
 foreach($entry in $state.Saved){
  if(!(Test-NetworkEntry $entry)){throw 'Ongeldige netwerkregel. Controleer de instellingen.'}
  $key=Get-NetworkKey $entry
  $seen[$key]=$true
  $mapping=$state.Live|Where-Object {(Get-NetworkKey $_) -eq $key}|Select-Object -First 1
  $status=if(!$mapping){'Niet gemeld'}elseif($mapping.Path.TrimEnd('\') -ne $entry.Path.TrimEnd('\')){'Ander doel'}else{$mapping.State}
  $policy=if($entry.ManualOnly){'Handmatig'}elseif($entry.IncludeStatus -eq $false){'Automatisch · info'}else{'Automatisch'}
  $letter=if($entry.Drive){$entry.Drive}else{'UNC'}
  [void]$ui.Entries.Items.Add([pscustomobject]@{Letter=$letter;Drive=$entry.Drive;Path=$entry.Path;Status=$status;Policy=$policy;Managed=$true;Entry=$entry})
 }
 foreach($entry in $state.Live){
  if($seen[(Get-NetworkKey $entry)] -and !$entry.Drive){continue}
  if(@($state.Saved|Where-Object {$_.Drive -eq $entry.Drive -and $_.Path.TrimEnd('\') -eq $entry.Path.TrimEnd('\')}).Count){continue}
  $letter=if($entry.Drive){$entry.Drive}else{'UNC'}
  [void]$ui.Entries.Items.Add([pscustomobject]@{Letter=$letter;Drive=$entry.Drive;Path=$entry.Path;Status=$entry.State;Policy='Alleen Windows';Managed=$false;Entry=$entry})
 }
 $ui.Overview.Text="$($state.Saved.Count) in beheer · $($state.Live.Count) door Windows gemeld. Een UNC-pad kan bereikbaar zijn zonder vermelding."
 Set-NetworkForm $null
 if($selection){
  foreach($row in $ui.Entries.Items){
   if($row.Drive -eq $selection.Drive -and $row.Path -eq $selection.Path){$ui.Entries.SelectedItem=$row;break}
  }
 }
 if($draft){
  # Windows may omit a deviceless connection. Preserve the draft independently of the live list.
  if($draft.Drive){
   if(!$ui.Letter.Items.Contains($draft.Drive)){[void]$ui.Letter.Items.Add($draft.Drive)}
   $ui.Letter.SelectedItem=$draft.Drive
  }else{$ui.Letter.SelectedIndex=0}
  $ui.Remote.Text=$draft.Path
  $ui.Automatic.IsChecked=!$draft.ManualOnly
  $ui.Counted.IsChecked=$draft.IncludeStatus
  $ui.Counted.IsEnabled=$ui.Automatic.IsChecked
 }
}
function Read-NetworkForm {
 $drive=if($ui.Letter.SelectedIndex -gt 0){[string]$ui.Letter.SelectedItem}else{''}
 $entry=[pscustomobject]@{Drive=$drive;Path=$ui.Remote.Text.Trim();ManualOnly=(!$ui.Automatic.IsChecked);IncludeStatus=[bool]$ui.Counted.IsChecked}
 if(!(Test-NetworkEntry $entry)){throw 'Vul een geldig netwerkpad in, bijvoorbeeld \\server\map.'}
 $entry.Path=$entry.Path.TrimEnd('\')
 return $entry
}
function Save-NetworkForm($entry){
 $old=$state.Selected
 $next=@(foreach($record in $state.Saved){
  if($old.Managed -and $record.Drive -eq $old.Drive -and $record.Path -eq $old.Path){continue}
  $record
 })
 if($entry){$next+=$entry}
 Save-NetworkEntries $file $c $next
 $state.Saved=$next
 Show-NetworkRows $entry
}
function Start-ToolAction($op,$entry){
 if($state.Busy){return}
 $request=@{Operation=$op;Drive=$entry.Drive;Path=$entry.Path;Server=$entry.Server}
 $state.Draft=if($op -eq 'List' -and $state.Op -eq 'Connect'){$entry}else{$null}
 $state.Op=$op
 $state.Entry=$entry
 Set-ToolBusy $true
 $progressText=@{List='Verbindingen vernieuwen…';Browse='Gedeelde mappen ophalen…';Test='Leestoegang testen…';Connect='Verbinding maken…';Disconnect='Verbinding verbreken…'}
 Show-ManagerActivity $win $progressText[$op]
 try{
  Start-Probe $state.Slot NetUse 14 $request
  $timer.Start()
 }catch{Set-ToolBusy $false;Show-ManagerError $win 'De netwerkcontrole kon niet starten.'}
}
function Receive-ToolAction {
 $result=Receive-Probe $state.Slot
 if(!$result){return}
 $timer.Stop()
 Set-ToolBusy $false
 if($result.Failure){Show-ManagerError $win ($result.Failure+'. Vernieuw de lijst om de actuele status te zien.');return}
 $data=$result.Scan
 if($state.Op -eq 'List'){
  $state.Used=@($data.Used)
  $state.Live=@($data.Items)
  $selection=if($state.Draft -and $state.Selected.Managed){$state.Selected}else{$state.Entry}
  Show-NetworkRows $selection $state.Draft
  Show-ManagerActivity $win $state.Notice
  return
 }
 if($state.Op -eq 'Browse'){
  if($data.Code){Show-ManagerError $win $data.Message;return}
  $ui.Remote.Items.Clear()
  foreach($remote in @($data.Items|Sort-Object)){[void]$ui.Remote.Items.Add($remote)}
  $ui.Remote.IsDropDownOpen=($ui.Remote.Items.Count -gt 0)
  Show-ManagerActivity $win "$($ui.Remote.Items.Count) gedeelde mappen gevonden. Kies een map of vul zelf een pad in."
  return
 }
 if($data.Code){Show-ManagerError $win "$($data.Message) · Windows $($data.Code)";return}
 $state.Notice="$($data.Message) · $($data.Milliseconds) ms"
 if($state.Op -eq 'Test'){Show-ManagerActivity $win $state.Notice;return}
 Start-ToolAction List $state.Entry
}
$timer.Add_Tick({try{Receive-ToolAction}catch{$timer.Stop();Set-ToolBusy $false;Show-ManagerError $win 'Controle onderbroken. Vernieuw de lijst.'}})
$ui.Entries.Add_SelectionChanged({if($ui.Entries.SelectedItem){Set-NetworkForm $ui.Entries.SelectedItem}})
$ui.Automatic.Add_Click({$ui.Counted.IsEnabled=$ui.Automatic.IsChecked})
$ui.New.Add_Click({$ui.Entries.SelectedIndex=-1;Set-NetworkForm $null;$ui.Credentials.BringIntoView();$ui.Feedback.Visibility='Collapsed';[void]$ui.Remote.Focus()})
$ui.Refresh.Add_Click({$state.Notice='Overzicht vernieuwd.';Start-ToolAction List $state.Selected})
$ui.Credentials.Add_Click({
 try{Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\control.exe') -ArgumentList '/name Microsoft.CredentialManager' -ErrorAction Stop}
 catch{Show-ManagerError $win 'Open Referentiebeheer via Windows.'}
})
$ui.Browse.Add_Click({
 $server=($ui.Remote.Text.Trim().TrimStart('\') -split '\\')[0]
 if($server -notmatch '^[a-zA-Z0-9_][a-zA-Z0-9._-]{0,252}$'){Show-ManagerError $win 'Vul eerst één servernaam in.';return}
 Start-ToolAction Browse @{Server=$server}
})
$ui.Save.Add_Click({
 try{$entry=Read-NetworkForm;Save-NetworkForm $entry;Show-ManagerActivity $win 'Opgeslagen. Bestaande Windows-koppelingen blijven intact.'}
 catch{Show-ManagerError $win $_.Exception.Message}
})
$ui.Test.Add_Click({try{Start-ToolAction Test (Read-NetworkForm)}catch{Show-ManagerError $win $_.Exception.Message}})
$ui.Connect.Add_Click({try{Start-ToolAction Connect (Read-NetworkForm)}catch{Show-ManagerError $win $_.Exception.Message}})
$ui.Open.Add_Click({
 try{$entry=Read-NetworkForm;(New-Object -ComObject Shell.Application).Explore($entry.Path)}
 catch{Show-ManagerError $win 'Controleer het pad en de toegang tot deze map.'}
})
$ui.Remove.Add_Click({
 if([Windows.MessageBox]::Show($win,'Deze regel uit beheer halen? Windows blijft verbonden.','Net Use','YesNo','Question','No') -eq 'Yes'){
  try{Save-NetworkForm $null;Show-ManagerActivity $win 'Regel verwijderd.'}catch{Show-ManagerError $win $_.Exception.Message}
 }
})
$ui.Disconnect.Add_Click({
 try{
  $entry=Read-NetworkForm
  $row=$state.Selected
  if(!$row -or $entry.Drive -ne $row.Drive -or $entry.Path -ne $row.Path.TrimEnd('\')){throw 'Selecteer eerst de ongewijzigde verbinding in het overzicht.'}
  if(!$entry.Drive -and $entry.Path.Split('\').Length -ne 4){throw 'Ontkoppel alleen de gedeelde hoofdmap.'}
  $warning=if($entry.Drive){"$($entry.Drive) ontkoppelen en de Windows-koppeling vergeten?"}else{"Alle verbindingen zonder letter naar $($entry.Path) ontkoppelen?"}
  if($row.Managed -and !$row.Entry.ManualOnly){$warning+=' De manager zet deze regel eerst op handmatig, ook als ontkoppelen mislukt.'}
  if([Windows.MessageBox]::Show($win,$warning,'Net Use','YesNo','Warning','No') -ne 'Yes'){return}
  if($row.Managed -and !$row.Entry.ManualOnly){$entry.ManualOnly=$true;Save-NetworkForm $entry}
  Start-ToolAction Disconnect $entry
 }catch{Show-ManagerError $win $_.Exception.Message}
})
$ui.CancelRequest.Add_Click({$timer.Stop();Close-Probe $state.Slot;Set-ToolBusy $false;Show-ManagerActivity $win 'Controle gestopt.'})
$win.Add_Closing({param($sender,$eventArgs)
 if($state.Busy -and $state.Op -in 'Connect','Disconnect'){$eventArgs.Cancel=$true;Show-ManagerActivity $win 'Wacht tot de wijziging klaar is.'}
})
$win.Add_Closed({$timer.Stop();Close-Probe $state.Slot})
Show-NetworkRows $null
if($Preview){& $Preview $win}else{
 $win.Add_ContentRendered({$state.Notice='Overzicht vernieuwd.';Start-ToolAction List $null})
 [void]$win.ShowDialog()
}
