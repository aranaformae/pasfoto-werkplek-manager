# Local events accept only identifiers from the dictionaries below and numeric data.
$script:eventGroups=[ordered]@{
 Startup='Opstarten';App='Software';USB='Camera en USB';Print='Printer';Queue='Wachtrij'
 NAS='Netwerk';Disk='Opslag';Folders='Mapcontrole';Updates='Updates';System='Systeem';Maintenance='Onderhoud'
}
$script:eventLabels=@{
 Ready='Beschikbaar';Restored='Weer beschikbaar';Missing='Niet gevonden';Unknown='Controle niet beschikbaar'
 Disabled='Uitgeschakeld';Fault='Storing';Offline='Offline';PaperLow='Papier bijna op';PaperOut='Papier op'
 InkLow='Inkt of toner bijna op';InkOut='Inkt of toner op';Open='Klep open';Jam='Papier vastgelopen'
 Service='Onderhoud vereist';Bin='Uitvoerlade vol';Paper='Papierprobleem';Attention='Controle nodig'
 Paused='Gepauzeerd';Blocked='Geblokkeerd';Stalled='Mogelijk vastgelopen';Started='Werkplek opgestart'
 Incomplete='Opstarten onvolledig';Limit='Limiet overschreden';Cleanup='Ronde afgerond'
 Available='Update beschikbaar';Installed='Update geïnstalleerd';Current='Controle afgerond'
 Unconfigured='Niet ingesteld';Error='Fout';Resumed='Hervat';Connected='Opnieuw aangesloten'
}
$script:eventLevels=@('In orde','Waarschuwing','Storing','Hersteld','Onbekend')
function Sync-WorkHistory([string]$line,[switch]$Read){
 $file=Join-Path $base 'Werkplekhistorie.tsv'
 $guard=[Threading.Mutex]::new($false,'Local\PasfotoWerkplek-history')
 $held=$false
 try{
  try{$held=$guard.WaitOne(2000)}catch [Threading.AbandonedMutexException]{$held=$true}
  if(!$held){throw 'Historie in gebruik.'}
  $now=[datetime]::UtcNow
  $cutoff=$now.AddDays(-30).Ticks
  if([IO.File]::Exists($file) -and ($Read -or !$script:lastTrim -or $script:lastTrim -lt $now.AddHours(-1))){
   $entries=[Collections.Generic.List[string]]::new()
   $dirty=$false
   foreach($raw in [IO.File]::ReadLines($file)){
    $fields=$raw.Split([char]9)
    if($fields.Count -ne 6 -or $fields[0] -notmatch '^\d{18}$' -or [long]$fields[0] -lt $cutoff -or
      !$script:eventGroups.Contains($fields[1]) -or !$script:eventLabels.ContainsKey($fields[2]) -or
      $fields[3] -notmatch '^[0-4]$' -or $fields[4] -notmatch '^\d{1,9}$' -or $fields[5] -notmatch '^\d{1,10}$'){
     $dirty=$true;continue
    }
    $entries.Add($raw)
   }
   if($dirty){
    $tmp=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    [IO.File]::WriteAllLines($tmp,$entries.ToArray())
    [IO.File]::Replace($tmp,$file,[System.Management.Automation.Language.NullString]::Value)
   }
   $script:lastTrim=$now
   if($Read){$entries.Reverse();return $entries.ToArray()}
  }
  if($line){[IO.File]::AppendAllText($file,$line+[Environment]::NewLine)}
 }finally{if($held){$guard.ReleaseMutex()};$guard.Dispose()}
}
function Write-WorkEvent([string]$group,[string]$code,[int]$level,[int]$number=0,[int]$count=0){
 if(!$script:eventGroups.Contains($group) -or !$script:eventLabels.ContainsKey($code) -or $level -notin 0,1,2,3,4 -or $number -lt 0 -or $count -lt 0){return}
 try{
  $parts=@([datetime]::UtcNow.Ticks,$group,$code,$level,$number,$count)
  Sync-WorkHistory ($parts -join [char]9)
 }catch{Write-Verbose 'Werkplekhistorie niet beschikbaar.'}
}
function Read-WorkEvents {
 foreach($raw in (Sync-WorkHistory -Read)){
  $f=$raw.Split([char]9)
  $stamp=[datetime]::new([long]$f[0],[DateTimeKind]::Utc).ToLocalTime()
  $text=$script:eventLabels[$f[2]]
  if($f[4] -ne '0'){$text='#'+$f[4]+'   ·   '+$text}
  if($f[1] -eq 'Folders'){$text+='   ·   '+$f[5]+' verwijderd'}
  [pscustomobject]@{Time=$stamp.ToString('dd-MM HH:mm:ss');Category=$script:eventGroups[$f[1]];Description=$text;Status=$script:eventLevels[[int]$f[3]]}
 }
}
function Save-ObservedChanges($rows,$update,[datetime]$now){
 if(!$script:observed){$script:observed=@{}}
 if(!$script:unknown){$script:unknown=@{}}
 if(!$script:lastTrim -or $script:lastTrim -lt [datetime]::UtcNow.AddHours(-1)){
  Sync-WorkHistory
  $script:lastTrim=[datetime]::UtcNow
 }
 $index=0
 $lookup=@{}
 foreach($row in $rows){
  $group=$row.Kind
  $number=[int]$row.Number
  if(!$group){
   if($row.Key -like 'App/*'){$index++;$group='App';$number=$index}
   elseif($row.Key -in 'NAS','Disk'){$group=$row.Key}
   elseif($row.Key -in 'Load','Restart','Encryption','Defender','SmartAppControl'){$group='System';$number=1+@('Load','Restart','Encryption','Defender','SmartAppControl').IndexOf($row.Key)}
   else{continue}
  }
  $lookup[$row.Key]=@{Group=$group;Number=$number;Code=$row.Code}
  if(!$row.Kind){continue}
  if($row.Level -lt 0){
   if(!$script:unknown[$row.Key]){Write-WorkEvent $group Unknown 4 $number}
   $script:unknown[$row.Key]=$true
  }elseif($script:unknown[$row.Key]){
   if(!$row.Level -and !$script:observed[$row.Key].Sent){Write-WorkEvent $group Ready 0 $number}
   $script:unknown.Remove($row.Key)
  }
 }
 foreach($change in (Get-StatusChanges $script:observed $rows $now $false)){
  $meta=$lookup[$change.Key]
  if(!$meta){continue}
  if(!$change.Level){
   $reason=if($meta.Group -eq 'USB' -and $change.Previous -eq 'Missing'){'Connected'}else{'Restored'}
   Write-WorkEvent $meta.Group $reason 3 $meta.Number
  }else{
   $reason=if($meta.Code){$meta.Code}else{'Attention'}
   Write-WorkEvent $meta.Group $reason $change.Level $meta.Number
  }
 }
 if($update.Status -and $update.Status -ne $script:lastHistoryUpdate){
  $severity=if($update.Status -in 'Error','Blocked'){1}else{0}
  Write-WorkEvent Updates $update.Status $severity
  $script:lastHistoryUpdate=$update.Status
 }
}
function Show-WorkHistory([scriptblock]$Inspect){
 $body=@'
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Text="Afgelopen 30 dagen" Style="{StaticResource Section}"/>
 <Grid><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
  <StackPanel><TextBlock Text="Categorie"/><ComboBox Name="Category"/></StackPanel>
  <StackPanel Grid.Column="2"><TextBlock Text="Status"/><ComboBox Name="Severity"/></StackPanel>
 </Grid>
 <TextBlock Name="Total" Style="{StaticResource Hint}"/>
 <ListView Name="Events" Margin="0,10,0,0" Height="300" BorderThickness="0" AlternationCount="2" ScrollViewer.HorizontalScrollBarVisibility="Auto">
  <ListView.Resources>
   <Style TargetType="GridViewColumnHeader">
    <Setter Property="HorizontalContentAlignment" Value="Left"/><Setter Property="Padding" Value="6,5"/>
    <Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Background" Value="#EEEEEE"/>
   </Style>
  </ListView.Resources>
  <ListView.ItemContainerStyle><Style TargetType="ListViewItem">
   <Setter Property="Foreground" Value="#242424"/><Setter Property="MinHeight" Value="29"/>
   <Style.Triggers><Trigger Property="ItemsControl.AlternationIndex" Value="1"><Setter Property="Background" Value="#F6F6F6"/></Trigger></Style.Triggers>
  </Style></ListView.ItemContainerStyle>
  <ListView.View><GridView AllowsColumnReorder="False">
   <GridViewColumn Header="Tijdstip" Width="140" DisplayMemberBinding="{Binding Time}"/>
   <GridViewColumn Header="Categorie" Width="134" DisplayMemberBinding="{Binding Category}"/>
   <GridViewColumn Header="Gebeurtenis" Width="330" DisplayMemberBinding="{Binding Description}"/>
   <GridViewColumn Header="Status" Width="125"><GridViewColumn.CellTemplate><DataTemplate>
    <TextBlock Text="{Binding Status}" FontWeight="SemiBold"><TextBlock.Style><Style TargetType="TextBlock">
     <Setter Property="Foreground" Value="#606060"/>
     <Style.Triggers>
      <DataTrigger Binding="{Binding Status}" Value="In orde"><Setter Property="Foreground" Value="#197141"/></DataTrigger>
      <DataTrigger Binding="{Binding Status}" Value="Hersteld"><Setter Property="Foreground" Value="#197141"/></DataTrigger>
      <DataTrigger Binding="{Binding Status}" Value="Waarschuwing"><Setter Property="Foreground" Value="#9B4A00"/></DataTrigger>
      <DataTrigger Binding="{Binding Status}" Value="Storing"><Setter Property="Foreground" Value="#B51923"/></DataTrigger>
     </Style.Triggers>
    </Style></TextBlock.Style></TextBlock>
   </DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
  </GridView></ListView.View>
 </ListView>
 <TextBlock Style="{StaticResource Hint}" Text="Nummers volgen de volgorde in Instellingen op het moment van de controle."/>
</StackPanel></Border>
'@
 $buttons='<Button Content="Sluiten" IsCancel="True"/><Button Name="Refresh" Content="Vernieuwen" Style="{StaticResource Primary}"/>'
 $panel=New-ManagerWindow $c 'Werkplekhistorie' $body $buttons 900 760
 $category=$panel.FindName('Category')
 $severity=$panel.FindName('Severity')
 $data=@{Events=@()}
 [void]$category.Items.Add('Alle categorieën')
 foreach($item in $script:eventGroups.Values){[void]$category.Items.Add($item)}
 [void]$severity.Items.Add('Alle statussen')
 foreach($item in $script:eventLevels){[void]$severity.Items.Add($item)}
 $category.SelectedIndex=0
 $severity.SelectedIndex=0
 function Update-EventList {
  $selected=@($data.Events|Where-Object {(!$category.SelectedIndex -or $_.Category -eq $category.SelectedItem) -and (!$severity.SelectedIndex -or $_.Status -eq $severity.SelectedItem)})
  $panel.FindName('Events').ItemsSource=$selected
  $panel.FindName('Total').Text=if($selected.Count -eq 1){'1 gebeurtenis'}elseif($selected.Count){"$($selected.Count) gebeurtenissen · nieuwste bovenaan"}else{'Geen gebeurtenissen voor deze selectie.'}
 }
 function Read-EventList {
  try{$data.Events=@(Read-WorkEvents);Update-EventList;$panel.FindName('Feedback').Visibility='Collapsed'}
  catch{Show-ManagerError $panel 'De lokale historie is niet leesbaar.'}
 }
 $category.Add_SelectionChanged({Update-EventList})
 $severity.Add_SelectionChanged({Update-EventList})
 $panel.FindName('Refresh').Add_Click({Read-EventList})
 Read-EventList
 if($Inspect){& $Inspect $panel}else{[void]$panel.ShowDialog()}
}
