param([scriptblock]$Preview,[scriptblock]$TestPicker)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
$path=Join-Path $PSScriptRoot 'config.json'
$c=MergeConfig (Get-Content -LiteralPath $path -Raw|ConvertFrom-Json)
$numbers=[ordered]@{
 InitialWait='Wachttijd bij start (sec.)'
 MaxAppWait='Wachten per programma (sec.)'
 MinStable='Stabiele werking (sec.)'
 RetryCount='Nieuwe startpogingen'
 CloseSeconds='Scherm sluiten na (sec.)'
 UnlockWait='Ontgrendeling (sec.)'
 MonitorSeconds='Controle-interval (sec.)'
 LogDays='Logboeken bewaren (dagen)'
 LowGB='Waarschuwing onder (GB)'
 CriticalGB='Kritiek onder (GB)'
 LowPercent='Waarschuwing onder (%)'
}
$checks=[ordered]@{
 DonationEnabled='Donatiemelding van digiCamControl sluiten'
 TrayEnabled='Systeemvak inschakelen'
 AutoRecoverMissing='Ontbrekende programma''s automatisch starten'
}
$rows=@(foreach($name in $numbers.Keys){
 '<DockPanel Margin="0,1"><TextBox Name="'+$name+'" DockPanel.Dock="Right" Width="78" Margin="8,3,0,3" HorizontalContentAlignment="Right"/><TextBlock VerticalAlignment="Center" Text="'+$numbers[$name]+'"/></DockPanel>'
})
$body=@"
<TabControl Name="Tabs" Background="Transparent" BorderThickness="0" Padding="0">
 <TabItem Header="Algemeen"><StackPanel>
  <Grid><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
   <Border Style="{StaticResource Card}"><StackPanel><TextBlock Text="Opstarten" Style="{StaticResource Section}"/>
    $($rows[0..5] -join '')
   </StackPanel></Border>
   <Border Grid.Column="2" Style="{StaticResource Card}"><StackPanel><TextBlock Text="Bewaking en opslag" Style="{StaticResource Section}"/>
    $($rows[6..10] -join '')
   </StackPanel></Border>
  </Grid>
  <Border Style="{StaticResource Card}"><StackPanel><TextBlock Text="Gedrag" Style="{StaticResource Section}"/>
   <CheckBox Name="DonationEnabled"/><CheckBox Name="TrayEnabled"/><CheckBox Name="AutoRecoverMissing"/>
  </StackPanel></Border>
 </StackPanel></TabItem>
 <TabItem Header="Programma's"><StackPanel><Border Style="{StaticResource Card}"><StackPanel>
  <DockPanel>
   <Button Name="AddExe" Content="Programma toevoegen…" DockPanel.Dock="Right" Style="{StaticResource Primary}"/>
   <TextBlock Text="Opstartvolgorde" Style="{StaticResource Section}" VerticalAlignment="Center"/>
  </DockPanel>
  <TextBlock Text="De lijst start van boven naar beneden. Dubbelklik om te wijzigen of selecteer een rij en druk op Delete om te verwijderen." Style="{StaticResource Hint}"/>
  <StackPanel><StackPanel.Resources>
   <Style x:Key="CellText" TargetType="TextBlock">
    <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="Margin" Value="6,0"/>
    <Setter Property="TextTrimming" Value="CharacterEllipsis"/>
    <Setter Property="ToolTip" Value="{Binding Text,RelativeSource={RelativeSource Self}}"/>
   </Style>
  </StackPanel.Resources>
  <DataGrid Name="Programs"  Margin="0,14" Height="184" Background="White" RowHeaderWidth="18" AutoGenerateColumns="False" CanUserAddRows="True" CanUserDeleteRows="True" CanUserSortColumns="False"
   CanUserReorderColumns="False" SelectionMode="Single" AlternatingRowBackground="#F6F6F6" GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="#EEEEEE" BorderBrush="#DDDDDD" RowHeight="36" ColumnHeaderHeight="34">
   <DataGrid.Resources>
    <Style TargetType="DataGridColumnHeader"><Setter Property="Background" Value="#EEEEEE"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="6,0"/></Style>
    <Style TargetType="DataGridCell"><Setter Property="VerticalContentAlignment" Value="Center"/><Setter Property="Padding" Value="5,0"/></Style>
   </DataGrid.Resources>
   <DataGrid.Columns>
    <DataGridTextColumn ElementStyle="{StaticResource CellText}" Header="Naam" Binding="{Binding Name}" MinWidth="190" Width="245"/>
    <DataGridTextColumn ElementStyle="{StaticResource CellText}" Header="EXE-pad" Binding="{Binding Path}" MinWidth="205" Width="425"/>
    <DataGridCheckBoxColumn Header="Actief" Binding="{Binding Enabled}" Width="64"/>
   </DataGrid.Columns>
  </DataGrid></StackPanel>
  <WrapPanel>
   <Button Name="Up" Content="Omhoog"/><Button Name="Down" Content="Omlaag"/>
   <Button Name="ChangeExe" Content="EXE wijzigen…"/>
  </WrapPanel>
 </StackPanel></Border>
 <Border Style="{StaticResource Card}"><StackPanel>
  <TextBlock Name="RequiresTitle" Style="{StaticResource Section}"/>
  <TextBlock Name="RequiresHint" TextWrapping="Wrap"/>
  <WrapPanel Name="Requirements" Margin="0,6,0,0"/>
 </StackPanel></Border></StackPanel></TabItem>
 <TabItem Header="Hardware en NAS"><StackPanel>
  <Border Style="{StaticResource Card}"><StackPanel>
   <DockPanel><Button Name="USB" Content="USB-lijst tonen" DockPanel.Dock="Right"/><TextBlock Text="Camera en USB" Style="{StaticResource Section}"/></DockPanel>
   <TextBlock Text="Eén apparaatnaam of zoekpatroon met * per regel."/>
   <TextBox Name="Camera" AcceptsReturn="True" Height="64" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
  </StackPanel></Border>
  <Border Style="{StaticResource Card}"><StackPanel>
   <DockPanel><Button Name="PrintList" Content="Printerlijst tonen" DockPanel.Dock="Right"/><TextBlock Text="Printers" Style="{StaticResource Section}"/></DockPanel>
   <TextBlock Text="Eén exacte Windows-printernaam per regel."/>
   <TextBox Name="Printers" AcceptsReturn="True" Height="64" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
  </StackPanel></Border>
  <Border Style="{StaticResource Card}"><StackPanel>
   <TextBlock Text="Netwerkstations" Style="{StaticResource Section}"/>
   <TextBlock Text="Eén koppeling per regel, bijvoorbeeld U:|\\server\share"/>
   <TextBox Name="Shares" AcceptsReturn="True" Height="64" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
  </StackPanel></Border>
 </StackPanel></TabItem>
 <TabItem Header="Huisstijl"><Border Style="{StaticResource Card}"><StackPanel>
  <TextBlock Text="Bedrijfsgegevens" Style="{StaticResource Section}"/>
  <TextBlock Text="Bedrijfsnaam"/><TextBox Name="Company" MaxLength="100"/>
  <TextBlock Text="Logo (PNG of JPG)"/><DockPanel><Button Name="Browse" DockPanel.Dock="Right" Content="Bladeren…" Margin="8,4,0,7"/><TextBox Name="LogoPath"/></DockPanel>
  <TextBlock Style="{StaticResource Hint}" Text="Naam en logo blijven lokaal. De wijzigingen zijn zichtbaar wanneer je een venster opnieuw opent."/>
 </StackPanel></Border></TabItem>
</TabControl>
"@
$actions='<Button Content="Annuleren" IsCancel="True"/><Button Name="Save" Content="Opslaan" Style="{StaticResource Primary}"/>'
$f=New-ManagerWindow $c 'Instellingen' $body $actions 888 790
foreach($name in $numbers.Keys){$f.FindName($name).Text=[string]$c.$name}
foreach($name in $checks.Keys){$f.FindName($name).Content=$checks[$name];$f.FindName($name).IsChecked=[bool]$c.$name}
$f.FindName('Company').Text=$c.CompanyName
$f.FindName('LogoPath').Text=$c.LogoPath
$f.FindName('Camera').Text=$c.CameraPatterns -join [Environment]::NewLine
$f.FindName('Printers').Text=$c.Printers -join [Environment]::NewLine
$f.FindName('Shares').Text=(@($c.NetworkShares|ForEach-Object {"$($_.Drive)|$($_.Path)"}) -join [Environment]::NewLine)
$grid=$f.FindName('Programs')
$table=[Data.DataTable]::new()
foreach($name in 'Name','Path','Dependencies'){[void]$table.Columns.Add($name,[string])}
$enabled=$table.Columns.Add('Enabled',[bool])
$enabled.DefaultValue=$true
foreach($app in $c.Apps){[void]$table.Rows.Add($app.Name,$app.Path,($app.Dependencies -join [Environment]::NewLine),[bool]$app.Enabled)}
$grid.ItemsSource=$table.DefaultView
function Commit-Program {
 if(!$grid.CommitEdit([Windows.Controls.DataGridEditingUnit]::Cell,$true) -or !$grid.CommitEdit([Windows.Controls.DataGridEditingUnit]::Row,$true)){throw 'Controleer de gewijzigde rij.'}
}
function Update-Requirements {
 $panel=$f.FindName('Requirements')
 $title=$f.FindName('RequiresTitle')
 $hint=$f.FindName('RequiresHint')
 $panel.Children.Clear()
 $index=$grid.SelectedIndex
 $valid=$index -ge 0 -and $index -lt $table.DefaultView.Count
 $f.FindName('Up').IsEnabled=$valid -and $index -gt 0
 $f.FindName('Down').IsEnabled=$valid -and $index -lt ($table.DefaultView.Count-1)
 $f.FindName('ChangeExe').IsEnabled=$valid
 if(!$valid){
  $title.Text='Startvoorwaarden'
  $hint.Text='Selecteer een programma om te kiezen wat er al moet draaien.'
  return
 }
 $row=$table.DefaultView[$index]
 $title.Text="Startvoorwaarden voor $($row['Name'])"
 $hint.Text="Dit programma start alleen als alle aangevinkte programma's al draaien. Laat alles uit voor alleen de lijstvolgorde."
 $selected=@(([string]$row['Dependencies'] -split '\r?\n')|Where-Object {$_})
 $available=@(for($i=0;$i -lt $index;$i++){
  $other=$table.DefaultView[$i]
  if($other['Enabled'] -eq $true -and [string]$other['Name']){[string]$other['Name']}
 })
 # Keep invalidated choices visible after a move, rename or deletion.
 $choices=@($available)+@($selected|Where-Object {$_ -notin $available})
 if(!$choices.Count){$hint.Text='Er staat geen actief programma boven deze rij. Dit programma heeft geen startvoorwaarden.'}
 foreach($option in ($choices|Select-Object -Unique)){
  $check=[Windows.Controls.CheckBox]::new()
  $check.Tag=$option
  $check.IsChecked=$option -in $selected
  $check.Margin='0,4,22,4'
  $check.Content=$option
  if($option -notin $available){
   $check.Content="$option (niet actief of niet eerder in de lijst)"
   $check.Foreground='#B51923'
  }
  $check.Add_Click({
   $item=$grid.SelectedItem
   if($item -isnot [Data.DataRowView]){return}
   $names=@(foreach($box in $f.FindName('Requirements').Children){if($box.IsChecked){$box.Tag}})
   $item['Dependencies']=$names -join [Environment]::NewLine
  })
  [void]$panel.Children.Add($check)
 }
}
function Choose-Program([bool]$add){
 try{
  Commit-Program
  $current=$grid.SelectedItem
  if(!$add -and $current -isnot [Data.DataRowView]){return}
  $picker=[Microsoft.Win32.OpenFileDialog]::new()
  $picker.Title=if($add){'Programma toevoegen'}else{'Programmabestand wijzigen'}
  $picker.Filter='Programma (*.exe)|*.exe'
  $picker.CheckFileExists=$true
  $picker.Multiselect=$false
  $picker.RestoreDirectory=$true
  if(!$add){
   $oldPath=[string]$current['Path']
   if($oldPath -and (Test-Path -LiteralPath $oldPath -PathType Leaf)){
    $picker.InitialDirectory=[IO.Path]::GetDirectoryName($oldPath)
   }
  }
  if($Preview -and $TestPicker){$file=& $TestPicker $picker}
  elseif($picker.ShowDialog($f)){$file=$picker.FileName}
  else{return}
  if(!$file){return}
  if([IO.Path]::GetExtension($file) -ine '.exe' -or !(Test-Path -LiteralPath $file -PathType Leaf)){throw 'Kies een bestaand .exe-bestand.'}
  if($add){
   $stem=[IO.Path]::GetFileNameWithoutExtension($file)
   $label=$stem
   $suffix=2
   while($label -in @($table.DefaultView|ForEach-Object {$_['Name']})){
    $label="$stem ($suffix)"
    $suffix++
   }
   [void]$table.Rows.Add($label,$file,'',$true)
   $grid.SelectedIndex=$table.DefaultView.Count-1
  }else{
   $current['Path']=$file
   if(![string]$current['Name']){$current['Name']=[IO.Path]::GetFileNameWithoutExtension($file)}
  }
  $grid.ScrollIntoView($grid.SelectedItem)
  Update-Requirements
 }catch{Show-ManagerError $f $_.Exception.Message}
}
$f.FindName('AddExe').Add_Click({Choose-Program $true})
$f.FindName('ChangeExe').Add_Click({Choose-Program $false})
$grid.Add_SelectionChanged({Update-Requirements})
$grid.Add_RowEditEnding({
 [void]$grid.Dispatcher.BeginInvoke([Action]{Update-Requirements},[Windows.Threading.DispatcherPriority]::Background)
})
$grid.SelectedIndex=0
Update-Requirements
function Move-Program($delta){
 try{
  Commit-Program
  $i=$grid.SelectedIndex
  $j=$i+$delta
  if($i -lt 0 -or $i -ge $table.Rows.Count -or $j -lt 0 -or $j -ge $table.Rows.Count){return}
  $copy=$table.Rows[$i].ItemArray
  $table.Rows[$i].ItemArray=$table.Rows[$j].ItemArray
  $table.Rows[$j].ItemArray=$copy
  $grid.SelectedIndex=$j
  $grid.ScrollIntoView($grid.SelectedItem)
  Update-Requirements
 }catch{Show-ManagerError $f $_.Exception.Message}
}
$f.FindName('Up').Add_Click({Move-Program -1})
$f.FindName('Down').Add_Click({Move-Program 1})
$f.FindName('Browse').Add_Click({
 $picker=[Microsoft.Win32.OpenFileDialog]::new()
 $picker.Filter='Afbeeldingen|*.png;*.jpg;*.jpeg'
 if($picker.ShowDialog($f)){$f.FindName('LogoPath').Text=$picker.FileName}
})
$f.FindName('USB').Add_Click({
 try{Show-ManagerReport $c 'USB-apparaten' @(Get-PnpDevice -PresentOnly|Where-Object {$_.InstanceId -like 'USB*'}|Select-Object -ExpandProperty FriendlyName)}catch{Show-ManagerError $f $_.Exception.Message}
})
$f.FindName('PrintList').Add_Click({
 try{Show-ManagerReport $c 'Printers' @(Get-CimInstance Win32_Printer|Select-Object -ExpandProperty Name)}catch{Show-ManagerError $f $_.Exception.Message}
})
function Read-Lines($name){
 $f.FindName($name).Text -split '\r?\n'|Where-Object {$_}
}
$f.FindName('Save').Add_Click({
 try{
  Commit-Program
  $apps=@(foreach($row in $table.DefaultView){
   $name=[string]$row['Name']
   $exe=[string]$row['Path']
   if(!$name -or !$exe -or ![IO.Path]::IsPathRooted($exe)){throw 'Elk programma heeft een naam en een volledig EXE-pad nodig.'}
   $deps=@(([string]$row['Dependencies'] -split '\r?\n')|ForEach-Object {$_.Trim()}|Where-Object {$_})
   [pscustomobject]@{Name=$name;Path=$exe;Enabled=[bool]$row['Enabled'];Dependencies=$deps}
  })
  if(!$apps.Count -or @($apps.Name|Sort-Object -Unique).Count -ne $apps.Count){throw 'Gebruik unieke namen en minimaal één programma.'}
  $seen=@()
  foreach($app in $apps){
   if(!$app.Enabled){continue}
   foreach($dep in $app.Dependencies){if($dep -notin $seen){throw "Zet $dep actief boven $($app.Name) of verwijder het vinkje bij de startvoorwaarden van $($app.Name)."}}
   $seen+=$app.Name
  }
  foreach($name in $numbers.Keys){
   $value=0
   if(![int]::TryParse($f.FindName($name).Text,[ref]$value) -or $value -lt 0 -or $value -gt 10000){throw "Vul bij '$($numbers[$name])' een geheel getal van 0 tot 10000 in."}
   $c.$name=$value
  }
  foreach($name in $checks.Keys){$c.$name=[bool]$f.FindName($name).IsChecked}
  if($c.MaxAppWait -lt 1 -or $c.MinStable -gt $c.MaxAppWait -or $c.CriticalGB -gt $c.LowGB -or $c.LowPercent -gt 100){throw 'Controleer de wachttijden en schijfgrenzen.'}
  $c.Apps=$apps
  $c.CompanyName=$f.FindName('Company').Text.Trim()
  if(!$c.CompanyName){$c.CompanyName='Pasfoto Werkplek'}
  $c.LogoPath=$f.FindName('LogoPath').Text
  $c.CameraPatterns=@(Read-Lines 'Camera')
  $c.Printers=@(Read-Lines 'Printers')
  $c.NetworkShares=@(foreach($line in (Read-Lines 'Shares')){
   $parts=$line -split '\|',2
   if($parts.Count -ne 2 -or $parts[0] -notmatch '^[A-Za-z]:$' -or $parts[1] -notmatch '^\\\\'){throw 'NAS-regel ongeldig.'}
   [pscustomobject]@{Drive=$parts[0];Path=$parts[1]}
  })
  $tmp=$path+'.tmp'
  $c|ConvertTo-Json -Depth 20|Set-Content -LiteralPath $tmp -Encoding UTF8
  [IO.File]::Replace($tmp,$path,($path+'.bak'))
  $f.Close()
 }catch{Show-ManagerError $f $_.Exception.Message}
})
if($Preview){& $Preview $f}else{[void]$f.ShowDialog()}
