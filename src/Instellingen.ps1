param([scriptblock]$Preview,[scriptblock]$TestPicker,[scriptblock]$TestDevices)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Beheer.ps1')
. (Join-Path $PSScriptRoot 'ManagerUI.ps1')
$path=Join-Path $PSScriptRoot 'config.json'
. (Join-Path $PSScriptRoot 'Configuratie.ps1')
try{$c=Read-WorkConfig $path}catch{
 $null=Show-ConfigArchive $path $Preview
 return
}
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
   <WrapPanel><TextBlock VerticalAlignment="Center" Text="Stille periode voor meldingen van "/><TextBox Name="QuietStart" Width="76"/><TextBlock Text=" tot " VerticalAlignment="Center"/><TextBox Name="QuietEnd" Width="76"/></WrapPanel>
   <TextBlock Text="Gebruik 24-uursnotatie (bijv. 22:00 tot 07:00). Laat beide tijden leeg voor altijd melden." Style="{StaticResource Hint}"/>
   <CheckBox Name="DonationEnabled"/><CheckBox Name="TrayEnabled"/><CheckBox Name="AutoRecoverMissing"/>
  </StackPanel></Border>
 </StackPanel></TabItem>
 <TabItem Header="Programma's"><StackPanel><Border Style="{StaticResource Card}"><StackPanel>
  <WrapPanel>
   <Button Name="AddExe" Content="Programma toevoegen…" Style="{StaticResource Primary}"/>
   <Button Name="ChangeExe" Content="EXE wijzigen…"/>
   <Button Name="Up" Content="Omhoog"/><Button Name="Down" Content="Omlaag"/>
  </WrapPanel>
  <TextBlock Text="Opstartvolgorde van boven naar beneden. Dubbelklik om te wijzigen of selecteer een rij en druk op Delete." Style="{StaticResource Hint}"/>
  <StackPanel><StackPanel.Resources>
   <Style x:Key="CellText" TargetType="TextBlock">
    <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="Margin" Value="6,0"/>
    <Setter Property="TextTrimming" Value="CharacterEllipsis"/>
    <Setter Property="ToolTip" Value="{Binding Text,RelativeSource={RelativeSource Self}}"/>
   </Style>
  </StackPanel.Resources>
  <DataGrid Name="Programs" Margin="0,8,0,0" Height="166" Background="White" RowHeaderWidth="18" AutoGenerateColumns="False" CanUserAddRows="True" CanUserDeleteRows="True" CanUserSortColumns="False"
   CanUserReorderColumns="False" SelectionMode="Single" AlternatingRowBackground="#F6F6F6" GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="#EEEEEE" BorderBrush="#DDDDDD" RowHeight="32" ColumnHeaderHeight="32">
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
 </StackPanel></Border>
 <Border Style="{StaticResource Card}"><StackPanel>
  <TextBlock Name="RequiresTitle" Style="{StaticResource Section}"/>
  <TextBlock Name="RequiresHint" TextWrapping="Wrap"/>
  <WrapPanel Name="Requirements" Margin="0,6,0,0"/>
 </StackPanel></Border></StackPanel></TabItem>
 <TabItem Header="Hardware en NAS"><StackPanel>
  <Border Style="{StaticResource Card}" Padding="16,10" Margin="0,0,0,8"><StackPanel>
   <DockPanel><Button Name="USB" Content="Apparaten kiezen…" DockPanel.Dock="Right"/><StackPanel><TextBlock Text="Camera en USB" Style="{StaticResource Section}" Margin="0,0,0,2"/><TextBlock Text="Kies uit de lijst of typ een apparaatnaam of zoekpatroon met * per regel."/></StackPanel></DockPanel>
   <TextBox Name="Camera" AcceptsReturn="True" Margin="0,6,0,0" Height="53" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
  </StackPanel></Border>
  <Border Style="{StaticResource Card}" Padding="16,10" Margin="0,0,0,8"><StackPanel>
   <DockPanel><Button Name="PrintList" Content="Printers kiezen…" DockPanel.Dock="Right"/><StackPanel><TextBlock Text="Printers" Style="{StaticResource Section}" Margin="0,0,0,2"/><TextBlock Text="Kies uit de lijst of typ één exacte Windows-printernaam per regel."/></StackPanel></DockPanel>
   <TextBox Name="Printers" AcceptsReturn="True" Margin="0,6,0,0" Height="53" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
  </StackPanel></Border>
  <Border Style="{StaticResource Card}" Padding="16,10" Margin="0,0,0,8"><StackPanel>
   <DockPanel><Button Name="DriveList" Content="Stations kiezen…" DockPanel.Dock="Right"/><StackPanel><TextBlock Text="Netwerkstations" Style="{StaticResource Section}" Margin="0,0,0,2"/><TextBlock Text="Kies een gekoppeld station of typ per regel bijvoorbeeld U:|\\server\share"/></StackPanel></DockPanel>
   <TextBox Name="Shares" AcceptsReturn="True" Margin="0,6,0,0" Height="53" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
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
$actions='<Button Name="Archive" Content="Back-ups en herstel"/><Button Content="Annuleren" IsCancel="True"/><Button Name="Save" Content="Opslaan" Style="{StaticResource Primary}"/>'
$f=New-ManagerWindow $c 'Instellingen' $body $actions 888 790
foreach($name in $numbers.Keys){$f.FindName($name).Text=[string]$c.$name}
foreach($name in $checks.Keys){$f.FindName($name).Content=$checks[$name];$f.FindName($name).IsChecked=[bool]$c.$name}
foreach($field in 'QuietStart','QuietEnd'){$f.FindName($field).Text=[string]$c.$field}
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
 $hint.Text="Vink aan wat al moet draaien. Laat alles uit als alleen de volgorde telt."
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
function Get-DeviceChoices($kind){
 switch($kind){
  'Camera' {
   $devices=@(Get-PnpDevice -PresentOnly -ErrorAction Stop|Where-Object {
    $_.InstanceId -like 'USB\*' -or $_.Class -in 'Camera','Image','USB','USBDevice'
   })
   foreach($device in $devices){
    $label=[string]$device.FriendlyName
    # Prefer the same FriendlyName matching used by existing installations.
    $value=[Management.Automation.WildcardPattern]::Escape($label)
    $info="$($device.Class) · $($device.Status)"
    if(!$label -or @($devices|Where-Object FriendlyName -eq $label).Count -gt 1){
     if(!$device.InstanceId){continue}
     if(!$label){$label='USB-apparaat'}
     $value='id:'+$device.InstanceId
     $info+=" · $($device.InstanceId)"
    }
    [pscustomobject]@{Label=$label;Info=$info;Value=$value}
   }
  }
  'Printers' {
   foreach($printer in (Get-CimInstance Win32_Printer -ErrorAction Stop)){
    if(!$printer.Name){continue}
    $description=if($printer.WorkOffline){'Offline'}elseif($printer.Default){'Standaardprinter'}else{'Geïnstalleerd'}
    [pscustomobject]@{Label=$printer.Name;Info=$description;Value=$printer.Name}
   }
  }
  'Shares' {
   $paths=@{}
   foreach($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction Stop)){
    if($drive.Name -notmatch '^[A-Za-z]$'){continue}
    $remote=if($drive.DisplayRoot){$drive.DisplayRoot}else{$drive.Root}
    if($remote -like '\\*'){$paths[$drive.Name+':']=$remote}
   }
   try{
    foreach($disk in (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=4' -ErrorAction Stop)){
     if($disk.DeviceID -match '^[A-Za-z]:$' -and $disk.ProviderName -like '\\*'){$paths[$disk.DeviceID]=$disk.ProviderName}
    }
   }catch{if(!$paths.Count){throw}}
   foreach($drive in $paths.Keys){
    $remote=$paths[$drive]
    [pscustomobject]@{Label="$drive  $remote";Info='Gekoppeld netwerkstation';Value="$drive|$remote"}
   }
  }
 }
}
function Show-DeviceChoices($kind,$title){
 try{
  $field=$f.FindName($kind)
  $choices=@(Get-DeviceChoices $kind|Sort-Object Label,Value -Unique)
  $layout=@'
<Border Style="{StaticResource Card}"><StackPanel>
 <TextBlock Text="Vink aan wat je wilt toevoegen. Bestaande regels blijven staan."/>
 <TextBlock Text="Zoeken op naam of pad" Margin="0,10,0,0"/>
 <TextBox Name="Search" ToolTip="Zoeken op naam of pad" Margin="0,3,0,8"/>
 <TextBlock Name="Empty" Style="{StaticResource Hint}" Visibility="Collapsed"/>
 <StackPanel Name="Choices"/>
</StackPanel></Border>
'@
  $buttons='<Button Content="Annuleren" IsCancel="True"/><Button Name="Append" Content="Toevoegen" Style="{StaticResource Primary}" IsEnabled="False"/>'
  $dialog=New-ManagerWindow $c $title $layout $buttons 735 640
  $dialog.Owner=$f
  $list=$dialog.FindName('Choices')
  $search=$dialog.FindName('Search')
  $existing=@(Read-Lines $kind)
  foreach($choice in $choices){
   $box=[Windows.Controls.CheckBox]::new()
   $box.Tag=$choice
   $caption=[Windows.Controls.TextBlock]::new()
   $caption.Text=$choice.Label
   $caption.TextWrapping='Wrap'
   $caption.FontWeight='SemiBold'
   $detail=[Windows.Controls.TextBlock]::new()
   $detail.Text=$choice.Info
   $detail.TextWrapping='Wrap'
   $detail.Foreground='#626262'
   $detail.FontSize=12
   $stack=[Windows.Controls.StackPanel]::new()
   [void]$stack.Children.Add($caption)
   [void]$stack.Children.Add($detail)
   $box.Content=$stack
   if($choice.Value -in $existing){$box.IsChecked=$true;$box.IsEnabled=$false;$detail.Text+=' · Al toegevoegd'}
   $box.Add_Click({
    $picked=@($list.Children|Where-Object {$_.IsEnabled -and $_.IsChecked})
    $dialog.FindName('Append').IsEnabled=$picked.Count -gt 0
   })
   [void]$list.Children.Add($box)
  }
  $empty=$dialog.FindName('Empty')
  $empty.Text='Geen resultaten. Sluit dit venster om handmatig een regel in te vullen.'
  if(!$choices.Count){$empty.Visibility='Visible'}
  $search.Add_TextChanged({
   $count=0
   foreach($box in $list.Children){
    $text=$box.Tag.Label+' '+$box.Tag.Info
    if($text.IndexOf($search.Text,[StringComparison]::OrdinalIgnoreCase) -ge 0){$box.Visibility='Visible';$count++}else{$box.Visibility='Collapsed'}
   }
   $empty.Visibility=if($count){'Collapsed'}else{'Visible'}
  })
  $dialog.FindName('Append').Add_Click({
   $lines=@($existing)
   foreach($box in $list.Children){
    if(!$box.IsEnabled -or !$box.IsChecked){continue}
    $value=$box.Tag.Value
    if($value -in $lines){continue}
    if($kind -eq 'Shares' -and ($lines|Where-Object {$_.StartsWith($value.Substring(0,3),[StringComparison]::OrdinalIgnoreCase)})){
     Show-ManagerError $dialog "Station $($value.Substring(0,2)) staat al in de lijst met een ander pad. Controleer de bestaande regel."
     return
    }
    $lines+=$value
   }
   $field.Text=$lines -join [Environment]::NewLine
   $dialog.Close()
  })
  if($Preview -and $TestDevices){& $TestDevices $dialog $kind}else{[void]$dialog.ShowDialog()}
 }catch{Show-ManagerError $f "Lijst niet beschikbaar. Handmatig invullen blijft mogelijk. $($_.Exception.Message)"}
}
$f.FindName('USB').Add_Click({Show-DeviceChoices 'Camera' 'Camera of USB-apparaat kiezen'})
$f.FindName('PrintList').Add_Click({Show-DeviceChoices 'Printers' 'Printers kiezen'})
$f.FindName('DriveList').Add_Click({Show-DeviceChoices 'Shares' 'Netwerkstations kiezen'})
function Read-Lines($name){
 $f.FindName($name).Text -split '\r?\n'|Where-Object {$_}
}
$f.FindName('Archive').Add_Click({
 try{if(Show-ConfigArchive $path){$f.Close()}}catch{Show-ManagerError $f 'Herstelvenster niet beschikbaar.'}
})
$f.FindName('Save').Add_Click({
 try{
  Commit-Program
  $qs=$f.FindName('QuietStart').Text.Trim()
  $qe=$f.FindName('QuietEnd').Text.Trim()
  $clock='^([01][0-9]|2[0-3]):[0-5][0-9]$'
  if(($qs -or $qe) -and ($qs -notmatch $clock -or $qe -notmatch $clock -or $qs -eq $qe)){throw 'Vul twee verschillende tijden in (uu:mm) of laat beide leeg.'}
  $c.QuietStart=$qs
  $c.QuietEnd=$qe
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
  Save-WorkConfig $path $c
  $f.Close()
 }catch{Show-ManagerError $f $_.Exception.Message}
})
if($Preview){& $Preview $f}else{[void]$f.ShowDialog()}
