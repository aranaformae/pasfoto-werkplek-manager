Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Data


function Open-NetworkCredentials($window){
 try{
  Show-ManagerActivity $window 'Kies Windows-referenties en voeg de servernaam, gebruikersnaam en het wachtwoord toe.'
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\control.exe') -ArgumentList '/name Microsoft.CredentialManager' -ErrorAction Stop
 }catch{Show-ManagerError $window 'Open Referentiebeheer via het Windows-startmenu.'}
}

function New-ManagerWindow($settings,$title,$body,$actions,[int]$width=800,[int]$height=720,[string]$navigation=''){
    $version=Get-ManagerVersion
    # Only program-owned markup is parsed. User values are assigned as text below.
    [xml]$xml=@"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 WindowStartupLocation="CenterScreen" Background="#F4F4F4" FontFamily="Segoe UI" FontSize="14" Foreground="#242424"
 UseLayoutRounding="True" TextOptions.TextFormattingMode="Display" MinWidth="640" MinHeight="320">
 <Window.Resources>
  <Style TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/></Style>
  <Style x:Key="Headline" TargetType="TextBlock"><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="FontSize" Value="24"/><Setter Property="Margin" Value="0,0,0,14"/></Style>
  <Style x:Key="Section" TargetType="TextBlock"><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="FontSize" Value="17"/><Setter Property="Margin" Value="0,0,0,10"/></Style>
  <Style x:Key="Hint" TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="Foreground" Value="#626262"/><Setter Property="FontSize" Value="13"/><Setter Property="Margin" Value="0,5,0,0"/></Style>
  <Style x:Key="Card" TargetType="Border"><Setter Property="Background" Value="White"/><Setter Property="CornerRadius" Value="6"/><Setter Property="Padding" Value="18,15"/><Setter Property="Margin" Value="0,0,0,12"/></Style>
  <Style TargetType="TextBox">
   <Setter Property="BorderBrush" Value="#BCBFC2"/><Setter Property="Padding" Value="8,5"/><Setter Property="MinHeight" Value="32"/>
   <Setter Property="VerticalContentAlignment" Value="Center"/><Setter Property="Margin" Value="0,4,0,7"/>
   <Style.Triggers><Trigger Property="IsKeyboardFocused" Value="True"><Setter Property="BorderBrush" Value="#DA232C"/></Trigger></Style.Triggers>
  </Style>
  <Style TargetType="ComboBox"><Setter Property="MinHeight" Value="32"/><Setter Property="Padding" Value="8,5"/><Setter Property="Margin" Value="0,4,0,7"/>
   <Setter Property="Background" Value="White"/><Setter Property="BorderBrush" Value="#BCBFC2"/></Style>
  <Style TargetType="CheckBox"><Setter Property="VerticalContentAlignment" Value="Center"/><Setter Property="Margin" Value="0,5,0,5"/></Style>
  <Style TargetType="Button">
   <Setter Property="Background" Value="#EAEAEA"/><Setter Property="Foreground" Value="#202020"/><Setter Property="Padding" Value="16,8"/>
   <Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Margin" Value="0,2,8,2"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="Surface" Background="{TemplateBinding Background}" CornerRadius="4" Padding="{TemplateBinding Padding}">
     <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" RecognizesAccessKey="True"/>
    </Border>
    <ControlTemplate.Triggers>
     <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#343434"/><Setter Property="Foreground" Value="White"/></Trigger>
     <Trigger Property="IsPressed" Value="True"><Setter Property="Foreground" Value="White"/><Setter TargetName="Surface" Property="Background" Value="#A61721"/></Trigger>
     <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Surface" Property="Opacity" Value=".55"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="Background" Value="#DA232C"/><Setter Property="Foreground" Value="White"/></Style>
  <Style TargetType="TabItem"><Setter Property="Foreground" Value="#606060"/><Setter Property="FontWeight" Value="SemiBold"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem">
    <Border x:Name="Line" BorderBrush="Transparent" BorderThickness="0,0,0,3" Padding="12,7" Margin="0,0,8,12" Background="Transparent">
     <ContentPresenter ContentSource="Header"/>
    </Border>
    <ControlTemplate.Triggers>
     <Trigger Property="IsSelected" Value="True"><Setter TargetName="Line" Property="BorderBrush" Value="#DA232C"/><Setter Property="Foreground" Value="#181818"/></Trigger>
     <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#BB1921"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
 </Window.Resources>
 <Grid Name="Page" Background="#F4F4F4">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <Border Background="#181818" BorderBrush="#DA232C" BorderThickness="0,0,0,5" Padding="26,14">
   <DockPanel>
    <Image Name="Logo" Visibility="Collapsed" DockPanel.Dock="Right" Width="128" Height="73" Stretch="Uniform" Margin="15,0,0,0"/>
    <StackPanel>
     <TextBlock Text="WERKPLEKBEHEER" Foreground="White" FontSize="13"/>
     <TextBlock Name="CompanyName" Foreground="White" FontWeight="Bold" FontSize="26" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
     <TextBlock Name="Trail" FontSize="13" Foreground="#BBBBBB"/>
    </StackPanel>
   </DockPanel>
  </Border>
  $navigation
  <ScrollViewer Name="Scroller" Grid.Row="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="24,16,24,4">
   <StackPanel MinWidth="560"><TextBlock Name="Headline" Style="{StaticResource Headline}"/>$body</StackPanel>
  </ScrollViewer>
  <Border Grid.Row="3" Background="White" Padding="24,12,16,12" BorderBrush="#E1E1E1" BorderThickness="0,1,0,0">
   <StackPanel><TextBlock Name="Feedback" Foreground="#B51923" Margin="0,0,0,8" Visibility="Collapsed"/>
    <DockPanel><TextBlock DockPanel.Dock="Left" VerticalAlignment="Center" Foreground="#707070" FontSize="12" Text="v$version" Margin="0,0,14,0"/>
     <WrapPanel HorizontalAlignment="Right">$actions</WrapPanel>
    </DockPanel>
   </StackPanel>
  </Border>
 </Grid>
</Window>
"@
    $reader=[System.Xml.XmlNodeReader]::new($xml)
    try{$win=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    $work=[Windows.SystemParameters]::WorkArea
    if($work.Width -lt 640){$win.MinWidth=$work.Width;$win.FindName('Scroller').HorizontalScrollBarVisibility='Auto'}
    $win.Width=[Math]::Min([double]$width,$work.Width)
    $win.Height=[Math]::Min([double]$height,$work.Height)
    $win.Title="Werkplek Manager | $title"
    $win.FindName('Headline').Text=$title
    $win.FindName('Trail').Text="Werkplek Manager  /  $title"
    $win.FindName('CompanyName').Text=if($settings.CompanyName){$settings.CompanyName}else{'Werkplek Manager'}
    if($settings.LogoPath){
        try{
            $image=[Windows.Media.Imaging.BitmapImage]::new()
            $image.BeginInit()
            $image.CacheOption='OnLoad'
            $image.DecodePixelWidth=300
            $image.UriSource=[Uri]::new([IO.Path]::GetFullPath($settings.LogoPath))
            $image.EndInit()
            $win.FindName('Logo').Source=$image
            $win.FindName('Logo').Visibility='Visible'
        }catch{Write-Verbose 'Lokaal logo niet beschikbaar'}
    }
    return $win
}

function Show-ManagerActivity($dialog,$message){
 $feedback=$dialog.FindName('Feedback')
 $feedback.Text=$message
 $feedback.Foreground='#525252'
 $feedback.Visibility='Visible'
 [void]$dialog.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Render)
}
function Show-ManagerError($dialog,$message){
    $dialog.FindName('Feedback').Foreground='#B51923'
    $feedback=$dialog.FindName('Feedback')
    $feedback.Text=$message
    $feedback.Visibility='Visible'
}

function Show-ManagerReport($settings,$title,$lines,[scriptblock]$Preview){
    $report=New-ManagerWindow $settings $title '<StackPanel Name="Results"/>' '<Button Content="Sluiten" IsCancel="True" Style="{StaticResource Primary}"/>' 720 640
    $entries=@($lines|Where-Object {$_})
    if(!$entries.Count){$entries=@('Geen resultaten.')}
    foreach($line in $entries){
        $card=[Windows.Controls.Border]::new()
        $card.Style=$report.FindResource('Card')
        $card.BorderThickness='4,0,0,0'
        $card.BorderBrush=if($line -like 'WAARSCHUWING*'){'#DA232C'}elseif($line -like 'OK*'){'#21844A'}else{'#BBBBBB'}
        $label=[Windows.Controls.TextBlock]::new()
        $label.Text=$line
        $label.TextWrapping='Wrap'
        $card.Child=$label
        [void]$report.FindName('Results').Children.Add($card)
    }
    if($Preview){& $Preview $report}else{[void]$report.ShowDialog()}
}

function Set-ManagerMenu($menu,$settings){
 if(!('ManagerMenuRenderer' -as [type])){
  Add-Type -ReferencedAssemblies System.Drawing,System.Windows.Forms -TypeDefinition @'
using System;
using System.Drawing;
using System.Windows.Forms;
public sealed class ManagerMenuRenderer : ToolStripSystemRenderer {
 public string Company,Version;
 [System.Runtime.InteropServices.DllImport("user32.dll")]
 static extern bool DestroyIcon(IntPtr handle);
 public static Icon CreateHealthyIcon(){
  using(var bitmap=new Bitmap(32,32))
  using(var graphics=Graphics.FromImage(bitmap))
  using(var green=new SolidBrush(Color.FromArgb(16,157,87)))
  using(var check=new Pen(Color.White,3.8f)){
   graphics.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
   graphics.FillEllipse(green,1,1,30,30);
   check.StartCap=check.EndCap=System.Drawing.Drawing2D.LineCap.Round;
   check.LineJoin=System.Drawing.Drawing2D.LineJoin.Round;
   graphics.DrawLines(check,new Point[]{new Point(8,16),new Point(14,22),new Point(24,10)});
   IntPtr handle=bitmap.GetHicon();
   try{using(var icon=Icon.FromHandle(handle)){return (Icon)icon.Clone();}}
   finally{DestroyIcon(handle);}
  }
 }
 static Color Red=Color.FromArgb(218,35,44), Ink=Color.FromArgb(24,24,24);
 protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e){e.Graphics.Clear(Color.White);}
 protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e){
  e.Graphics.DrawRectangle(Pens.LightGray,0,0,e.ToolStrip.Width-1,e.ToolStrip.Height-1);
 }
 protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e){
  e.Graphics.DrawLine(Pens.Gainsboro,14,e.Item.Height/2,e.Item.Width-14,e.Item.Height/2);
 }
 protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e){
  int w=e.Item.Width,h=e.Item.Height;
  if(e.Item.Name=="Brand"){
   using(var b=new SolidBrush(Ink))e.Graphics.FillRectangle(b,0,0,w,h);
   using(var b=new SolidBrush(Red))e.Graphics.FillRectangle(b,0,h-4,w,4);
   var flags=TextFormatFlags.NoPrefix|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.SingleLine;
   using(var small=new Font("Segoe UI",8f))
   using(var large=new Font("Segoe UI",13f,FontStyle.Bold)){
    TextRenderer.DrawText(e.Graphics,"WERKPLEKBEHEER",small,new Rectangle(13,5,w-26,19),Color.White,flags);
    TextRenderer.DrawText(e.Graphics,Company,large,new Rectangle(12,21,w-24,28),Color.White,flags);
    TextRenderer.DrawText(e.Graphics,"Werkplek Manager  /  v"+Version,small,new Rectangle(13,48,w-26,18),Color.Silver,flags);
   }
  }else if(e.Item.Selected){
   using(var b=new SolidBrush(Color.FromArgb(248,242,242)))e.Graphics.FillRectangle(b,0,0,w,h);
   using(var b=new SolidBrush(Red))e.Graphics.FillRectangle(b,0,0,4,h);
  }
 }
 protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e){
  if(e.Item.Name=="Brand")return;
  var flags=TextFormatFlags.NoPrefix|TextFormatFlags.VerticalCenter|TextFormatFlags.SingleLine;
  using(var icon=new Font("Segoe MDL2 Assets",11f))
   TextRenderer.DrawText(e.Graphics,(string)e.Item.Tag,icon,new Rectangle(14,0,26,e.Item.Height),e.Item.Selected?Red:Color.DimGray,flags);
  TextRenderer.DrawText(e.Graphics,e.Text,e.TextFont,new Rectangle(44,0,e.Item.Width-48,e.Item.Height),Ink,flags);
 }
}
'@
 }
 $renderer=New-Object ManagerMenuRenderer
 $renderer.Company=$settings.CompanyName
 $renderer.Version=Get-ManagerVersion
 $menu.Renderer=$renderer
 $menu.ShowImageMargin=$false
 $menu.ShowCheckMargin=$false
 $menu.Font=[Drawing.Font]::new('Segoe UI',10)
 $menu.Padding=[Windows.Forms.Padding]::new(1)
 $header=$menu.Items.Add('Werkplekbeheer')
 $header.Name='Brand'
 $header.Enabled=$false
 $header.AutoSize=$false
 $header.Size=[Drawing.Size]::new(342,76)
}
