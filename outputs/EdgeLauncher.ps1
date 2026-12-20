param([switch]$EnableStartup)

$appVersion = [version]'1.5.0'

$startupDirectory = [Environment]::GetFolderPath([Environment+SpecialFolder]::Startup)
$startupShortcut = Join-Path $startupDirectory 'EdgeLauncher.lnk'
$installedDirectory = Join-Path $env:LOCALAPPDATA 'EdgeLauncher\Startup'
$installedLauncher = Join-Path $installedDirectory 'EdgeLauncher.exe'
$sourceScript = $PSCommandPath

function Copy-StartupFile($source, $destination) {
    if ($source -eq $destination) { return }
    if ((Test-Path -LiteralPath $destination) -and
        (Get-FileHash -LiteralPath $source -ErrorAction Stop).Hash -eq (Get-FileHash -LiteralPath $destination -ErrorAction Stop).Hash) {
        return
    }

    $temp = $destination + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::Copy($source, $temp)
        if ([IO.File]::Exists($destination)) {
            [IO.File]::Replace($temp, $destination, [NullString]::Value)
        }
        else { [IO.File]::Move($temp, $destination) }
    }
    finally { [IO.File]::Delete($temp) }
}

function Set-LauncherStartup([bool]$enabled) {
    if (!$enabled) {
        [IO.File]::Delete($startupShortcut)
        return
    }

    [IO.Directory]::CreateDirectory($installedDirectory) | Out-Null
    Copy-StartupFile (Join-Path $PSScriptRoot 'EdgeLauncher.exe') $installedLauncher
    Copy-StartupFile $sourceScript (Join-Path $installedDirectory 'EdgeLauncher.ps1')

    $shell = New-Object -ComObject WScript.Shell -ErrorAction Stop
    if ([IO.File]::Exists($startupShortcut)) {
        $existing = $shell.CreateShortcut($startupShortcut)
        if ($existing.TargetPath -eq $installedLauncher -and !$existing.Arguments -and $existing.WorkingDirectory -eq $installedDirectory -and $existing.IconLocation -eq "$installedLauncher,0") { return }
    }

    [IO.Directory]::CreateDirectory($startupDirectory) | Out-Null
    $temp = Join-Path $startupDirectory ([guid]::NewGuid().ToString('N') + '.lnk')
    try {
        $shortcut = $shell.CreateShortcut($temp)
        $shortcut.TargetPath = $installedLauncher
        $shortcut.WorkingDirectory = $installedDirectory
        $shortcut.Description = 'EdgeLauncher'
        $shortcut.IconLocation = "$installedLauncher,0"
        $shortcut.Save()
        if ([IO.File]::Exists($startupShortcut)) {
            [IO.File]::Replace($temp, $startupShortcut, [NullString]::Value)
        }
        else { [IO.File]::Move($temp, $startupShortcut) }
    }
    finally { [IO.File]::Delete($temp) }
}

if ($EnableStartup) {
    Set-LauncherStartup $true
    return
}

# A manual launch and Windows sign-in can occur at nearly the same time.
$createdNew = $false
$instance = [Threading.Mutex]::new($true, 'Local\EdgeLauncher.' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value, [ref]$createdNew)
if (!$createdNew) {
    $instance.Dispose()
    return
}
if ([IO.File]::Exists($startupShortcut)) {
    try { Set-LauncherStartup $true }
    catch { Write-Warning "Не удалось обновить копию для автозапуска: $_" }
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$folder = Join-Path $env:LOCALAPPDATA 'EdgeLauncher'
$file = Join-Path $folder 'panels.json'
$state = [pscustomobject]@{
    Groups = @(
        [pscustomobject]@{ Name = 'Программы'; Paths = @() }
        [pscustomobject]@{ Name = 'Игры'; Paths = @() }
    )
}
if (Test-Path -LiteralPath $file) {
    try { $state = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop }
    catch {
        [Windows.Forms.MessageBox]::Show("Не удалось прочитать настройки.`n$file") | Out-Null
        exit 1
    }
}

if (!$state.PSObject.Properties['Display']) { $state | Add-Member NoteProperty Display '' }
if (!$state.PSObject.Properties['Edge']) { $state | Add-Member NoteProperty Edge 'Left' }

if (!$state.PSObject.Properties['Theme']) { $state | Add-Member NoteProperty Theme 'Graphite' }


if (!$state.PSObject.Properties['Language']) { $state | Add-Member NoteProperty Language 'ru' }
$localizedText = @{
    ru = @{
        Settings='Настройки'; Language='Язык'; Search='Поиск по всем разделам'; ClearSearch='Очистить поиск'
        Empty='Перетащи сюда ярлык или папку'; EmptyGroups='Создай раздел, чтобы добавить ярлыки'; NoResults='Ничего не найдено'
        Theme='Оформление'; Monitor='Монитор'; Edge='Край экрана'; Startup='Запускать при входе в Windows'; Apply='Применить'
        Updates='Обновления'; Check='Проверить'; CopyLink='Скопировать ссылку'; Exit='Выход'; AddShortcut='+ Ярлык'; AddFolder='+ Папка'; AddGroup='+ Раздел'
        Graphite='Графит'; Aurora='Северное сияние'; Sunset='Закат'; Porcelain='Фарфор'; Left='Слева'; Right='Справа'; Top='Сверху'; Bottom='Снизу'
        RemoveTile='Убрать из панели'; MoveLeft='Передвинуть влево'; MoveRight='Передвинуть вправо'; DeleteGroup='Удалить раздел'
        DeleteTitle='Удалить раздел?'; DeleteMessage='Раздел «{0}» и его карточки будут удалены из панели.'; KeepFiles='Файлы и папки сохранятся на компьютере.'; Cancel='Отмена'; Delete='Удалить'
        ShortcutFilter='Программы и ярлыки'; FolderPrompt='Выбери папку для панели EdgeLauncher'; NewGroup='Новый раздел'; GroupName='Название раздела'; Create='Создать'
        OpenError='Не удалось открыть: {0}'; SaveError='Не удалось сохранить изменения. {0}'; StartupError='Не удалось изменить автозапуск: {0}'
        MonitorNumber='Монитор {0}'; Primary=' (основной)'; CurrentVersion='Текущая версия {0}'; Checking='Версия {0} · проверяем обновления…'; UpToDate='Версия {0} · актуальная версия'
        Available='Версия {0} · доступна v{1}'; UpdateTooltip='Настройки · доступно обновление v{0}'; NoInstaller='Доступна v{0}, установщик пока отсутствует.'
        UpdateError='Версия {0} · не удалось проверить обновления. Попробуй ещё раз.'; LinkCopied='Доступна v{0} · ссылка на релиз скопирована'; CopyError='Не удалось скопировать ссылку.'
    }
    en = @{
        Settings='Settings'; Language='Language'; Search='Search all categories'; ClearSearch='Clear search'
        Empty='Drop a shortcut or folder here'; EmptyGroups='Create a category to add shortcuts'; NoResults='No results found'
        Theme='Appearance'; Monitor='Monitor'; Edge='Screen edge'; Startup='Start with Windows'; Apply='Apply'
        Updates='Updates'; Check='Check'; CopyLink='Copy link'; Exit='Exit'; AddShortcut='+ Shortcut'; AddFolder='+ Folder'; AddGroup='+ Category'
        Graphite='Graphite'; Aurora='Northern Lights'; Sunset='Sunset'; Porcelain='Porcelain'; Left='Left'; Right='Right'; Top='Top'; Bottom='Bottom'
        RemoveTile='Remove from panel'; MoveLeft='Move left'; MoveRight='Move right'; DeleteGroup='Delete category'
        DeleteTitle='Delete category?'; DeleteMessage='The “{0}” category and its cards will be removed from the panel.'; KeepFiles='Files and folders will remain on your computer.'; Cancel='Cancel'; Delete='Delete'
        ShortcutFilter='Applications and shortcuts'; FolderPrompt='Choose a folder for the EdgeLauncher panel'; NewGroup='New category'; GroupName='Category name'; Create='Create'
        OpenError='Could not open: {0}'; SaveError='Could not save changes. {0}'; StartupError='Could not change startup settings: {0}'
        MonitorNumber='Monitor {0}'; Primary=' (primary)'; CurrentVersion='Current version {0}'; Checking='Version {0} · checking for updates…'; UpToDate='Version {0} · up to date'
        Available='Version {0} · v{1} available'; UpdateTooltip='Settings · update v{0} is available'; NoInstaller='v{0} is available, but the installer is not available yet.'
        UpdateError='Version {0} · could not check for updates. Try again.'; LinkCopied='v{0} available · release link copied'; CopyError='Could not copy the link.'
    }
}
if (!$localizedText.ContainsKey([string]$state.Language)) { $state.Language = 'ru' }
$languageKeys = @('ru','en')
function Get-Text([string]$key,[object[]]$values = @()) {
    $text = $localizedText[$state.Language][$key]
    if ($values.Count) { return ($text -f $values) }
    return $text
}

function Save-Panels {
    try {
        [IO.Directory]::CreateDirectory($folder) | Out-Null
        [IO.File]::WriteAllText("$file.tmp", ($state | ConvertTo-Json -Depth 5))
        if ([IO.File]::Exists($file)) { [IO.File]::Replace("$file.tmp", $file, [NullString]::Value) }
        else { [IO.File]::Move("$file.tmp", $file) }
        return $true
    }
    catch { [Windows.Forms.MessageBox]::Show((Get-Text 'SaveError' @($_))) | Out-Null
        return $false }
}


[xml]$markup = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="EdgeLauncher"
 Width="468" Height="460" WindowStyle="None" ResizeMode="NoResize" AllowsTransparency="True"
 Background="Transparent" Topmost="True" ShowInTaskbar="False" WindowStartupLocation="Manual"
 UseLayoutRounding="True" FontFamily="Segoe UI" Foreground="{DynamicResource TextBrush}">
 <Window.Resources>
  <Style x:Key="Action" TargetType="Button">
   <Setter Property="Background" Value="{DynamicResource ControlBrush}"/>
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="BorderThickness" Value="1"/>
   <Setter Property="BorderBrush" Value="Transparent"/>
   <Setter Property="Padding" Value="13,7"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="Button">
      <Border x:Name="Plate" CornerRadius="11" Background="{TemplateBinding Background}" BorderThickness="{TemplateBinding BorderThickness}" BorderBrush="{TemplateBinding BorderBrush}" Padding="{TemplateBinding Padding}">
       <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Plate" Property="BorderBrush" Value="{DynamicResource HoverBrush}"/></Trigger>
       <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Plate" Property="BorderBrush" Value="{DynamicResource FocusBrush}"/></Trigger>
       <Trigger Property="IsPressed" Value="True"><Setter TargetName="Plate" Property="Opacity" Value="0.72"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="ScrollPage" TargetType="RepeatButton">
   <Setter Property="Focusable" Value="False"/>
   <Setter Property="Template">
    <Setter.Value><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="PanelScrollBar" TargetType="ScrollBar">
   <Setter Property="Width" Value="10"/><Setter Property="MinWidth" Value="0"/>
   <Setter Property="Margin" Value="0,3,2,3"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ScrollBar">
      <Border Background="{DynamicResource PanelBrush}" CornerRadius="5">
       <Track x:Name="PART_Track" Orientation="Vertical" IsDirectionReversed="True">
        <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Style="{StaticResource ScrollPage}"/></Track.DecreaseRepeatButton>
        <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Style="{StaticResource ScrollPage}"/></Track.IncreaseRepeatButton>
        <Track.Thumb>
         <Thumb>
          <Thumb.Template>
           <ControlTemplate TargetType="Thumb">
            <Border x:Name="Grip" Background="{DynamicResource MutedBrush}" CornerRadius="4" Margin="2,0" Opacity="0.52"/>
            <ControlTemplate.Triggers>
             <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Grip" Property="Opacity" Value="0.85"/></Trigger>
             <Trigger Property="IsDragging" Value="True"><Setter TargetName="Grip" Property="Opacity" Value="1"/></Trigger>
            </ControlTemplate.Triggers>
           </ControlTemplate>
          </Thumb.Template>
         </Thumb>
        </Track.Thumb>
       </Track>
      </Border>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="PanelScrollViewer" TargetType="ScrollViewer">
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ScrollViewer">
      <Grid Background="{TemplateBinding Background}">
       <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
       <ScrollContentPresenter x:Name="PART_ScrollContentPresenter" Margin="{TemplateBinding Padding}"
                               Content="{TemplateBinding Content}" CanContentScroll="{TemplateBinding CanContentScroll}"/>
       <ScrollBar x:Name="PART_VerticalScrollBar" Grid.Column="1" Orientation="Vertical" Style="{StaticResource PanelScrollBar}"
                  Visibility="{TemplateBinding ComputedVerticalScrollBarVisibility}"
                  Maximum="{TemplateBinding ScrollableHeight}" ViewportSize="{TemplateBinding ViewportHeight}"
                  Value="{Binding VerticalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}"/>
      </Grid>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="SettingsChoice" TargetType="ComboBoxItem">
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="Padding" Value="10,7"/>
   <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ComboBoxItem">
      <Border x:Name="Choice" CornerRadius="7" Margin="1" Padding="{TemplateBinding Padding}" Background="Transparent">
       <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Choice" Property="Background" Value="{DynamicResource ControlBrush}"/></Trigger>
       <Trigger Property="IsSelected" Value="True"><Setter TargetName="Choice" Property="Background" Value="{DynamicResource AccentBrush}"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="SettingsCombo" TargetType="ComboBox">
   <Setter Property="Background" Value="{DynamicResource ControlBrush}"/>
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="BorderBrush" Value="{DynamicResource PanelBorderBrush}"/>
   <Setter Property="BorderThickness" Value="1"/>
   <Setter Property="FontSize" Value="13"/>
   <Setter Property="Height" Value="34"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
   <Setter Property="MaxDropDownHeight" Value="190"/>
   <Setter Property="ItemContainerStyle" Value="{StaticResource SettingsChoice}"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ComboBox">
      <Grid>
       <Border x:Name="Field" CornerRadius="9" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}"/>
       <ToggleButton x:Name="DropButton" Focusable="False" IsTabStop="False" ClickMode="Press"
                     IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
        <ToggleButton.Template>
         <ControlTemplate TargetType="ToggleButton"><Border Background="Transparent"/></ControlTemplate>
        </ToggleButton.Template>
       </ToggleButton>
       <Grid Margin="11,0,12,0" IsHitTestVisible="False">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <ContentPresenter Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                          ContentTemplateSelector="{TemplateBinding ItemTemplateSelector}" VerticalAlignment="Center" Margin="0,0,10,0"/>
        <Path Grid.Column="1" Data="M 0,0 L 4,4 L 8,0" Stroke="{DynamicResource MutedBrush}" StrokeThickness="1.5"
              StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" VerticalAlignment="Center"/>
       </Grid>
       <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False"
              IsOpen="{TemplateBinding IsDropDownOpen}" PopupAnimation="Fade">
        <Border x:Name="DropSurface" CornerRadius="10" Margin="0,4,0,0" Padding="4" Background="{DynamicResource CardBrush}"
                BorderBrush="{DynamicResource FrameBrush}" BorderThickness="1" MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}"
                MaxHeight="{TemplateBinding MaxDropDownHeight}">
         <ScrollViewer Style="{StaticResource PanelScrollViewer}" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" CanContentScroll="True">
          <ItemsPresenter KeyboardNavigation.DirectionalNavigation="Contained"/>
         </ScrollViewer>
        </Border>
       </Popup>
      </Grid>
      <ControlTemplate.Triggers>
       <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="{DynamicResource HoverBrush}"/></Trigger>
       <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="{DynamicResource FocusBrush}"/></Trigger>
       <Trigger Property="IsDropDownOpen" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="{DynamicResource FocusBrush}"/></Trigger>
       <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Field" Property="Opacity" Value="0.5"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="SettingsCheck" TargetType="CheckBox">
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="FontSize" Value="13"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="CheckBox">
      <Grid Background="Transparent">
       <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
       <Border x:Name="CheckPlate" Width="19" Height="19" CornerRadius="5" Background="{DynamicResource ControlBrush}"
               BorderBrush="{DynamicResource FrameBrush}" BorderThickness="1" VerticalAlignment="Center">
        <Path x:Name="Tick" Data="M 0,4 L 3,7 L 9,0" Stroke="{DynamicResource MarkBrush}" StrokeThickness="1.8" Stretch="None"
              StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" VerticalAlignment="Center" HorizontalAlignment="Center" Visibility="Collapsed"/>
       </Border>
       <ContentPresenter Grid.Column="1" Margin="9,0,0,0" VerticalAlignment="Center" RecognizesAccessKey="True"/>
      </Grid>
      <ControlTemplate.Triggers>
       <Trigger Property="IsChecked" Value="True">
        <Setter TargetName="CheckPlate" Property="Background" Value="{DynamicResource AccentBrush}"/>
        <Setter TargetName="CheckPlate" Property="BorderBrush" Value="{DynamicResource AccentBrush}"/>
        <Setter TargetName="Tick" Property="Visibility" Value="Visible"/>
       </Trigger>
       <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="CheckPlate" Property="BorderBrush" Value="{DynamicResource HoverBrush}"/></Trigger>
       <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="CheckPlate" Property="BorderBrush" Value="{DynamicResource FocusBrush}"/></Trigger>
       <Trigger Property="IsEnabled" Value="False"><Setter TargetName="CheckPlate" Property="Opacity" Value="0.5"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="SearchInput" TargetType="TextBox">
   <Setter Property="Background" Value="{DynamicResource ControlBrush}"/>
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="CaretBrush" Value="{DynamicResource TextBrush}"/>
   <Setter Property="SelectionBrush" Value="{DynamicResource AccentBrush}"/>
   <Setter Property="BorderBrush" Value="{DynamicResource PanelBorderBrush}"/>
   <Setter Property="BorderThickness" Value="1"/>
   <Setter Property="Padding" Value="32,7,30,7"/>
   <Setter Property="FontSize" Value="13"/>
   <Setter Property="VerticalContentAlignment" Value="Center"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="TextBox">
      <Border x:Name="Field" CornerRadius="10" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
       <ScrollViewer x:Name="PART_ContentHost" Focusable="False" HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Hidden"/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Field" Property="BorderBrush" Value="{DynamicResource FocusBrush}"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="PanelMenu" TargetType="ContextMenu">
   <Setter Property="Background" Value="{DynamicResource CardBrush}"/>
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="BorderBrush" Value="{DynamicResource FrameBrush}"/>
   <Setter Property="BorderThickness" Value="1"/>
   <Setter Property="FontFamily" Value="Segoe UI"/>
   <Setter Property="FontSize" Value="13"/>
   <Setter Property="MinWidth" Value="190"/>
   <Setter Property="Padding" Value="5"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ContextMenu">
      <Border x:Name="MenuPlate" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="11" Padding="{TemplateBinding Padding}">
       <ItemsPresenter KeyboardNavigation.DirectionalNavigation="Cycle"/>
      </Border>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="PanelMenuItem" TargetType="MenuItem">
   <Setter Property="Foreground" Value="{DynamicResource TextBrush}"/>
   <Setter Property="Background" Value="Transparent"/>
   <Setter Property="Padding" Value="11,7"/>
   <Setter Property="MinHeight" Value="32"/>
   <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
   <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="MenuItem">
      <Border x:Name="MenuRow" CornerRadius="7" Margin="1" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
       <ContentPresenter ContentSource="Header" RecognizesAccessKey="True" VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="MenuRow" Property="Background" Value="{DynamicResource AccentBrush}"/></Trigger>
       <Trigger Property="IsEnabled" Value="False"><Setter TargetName="MenuRow" Property="Opacity" Value="0.45"/></Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="PanelMenuSeparator" TargetType="Separator">
   <Setter Property="Margin" Value="6,4"/>
   <Setter Property="Template">
    <Setter.Value><ControlTemplate TargetType="Separator"><Border Height="1" Background="{DynamicResource PanelBorderBrush}"/></ControlTemplate></Setter.Value>
   </Setter>
  </Style>
 </Window.Resources>
 <Border x:Name="Surface" CornerRadius="27" Background="{DynamicResource SurfaceBrush}" BorderBrush="{DynamicResource FrameBrush}" BorderThickness="1" Opacity="0">
  <Border.RenderTransform>
   <TransformGroup>
    <ScaleTransform x:Name="Zoom"/>
    <TranslateTransform x:Name="Slide"/>
   </TransformGroup>
  </Border.RenderTransform>
  <Grid Margin="18,13,18,15">
   <Grid.RowDefinitions><RowDefinition Height="39"/><RowDefinition Height="46"/><RowDefinition Height="*"/><RowDefinition Height="45"/></Grid.RowDefinitions>
   <DockPanel>
    <Grid DockPanel.Dock="Right" Width="37" Height="32">
     <Button x:Name="Settings" Content="⚙" Width="37" Height="32" Padding="0"
      FontSize="18" ToolTip="{DynamicResource L.Settings}" AutomationProperties.Name="{DynamicResource L.Settings}" Style="{StaticResource Action}"/>
     <Border x:Name="UpdateBadge" Width="9" Height="9" CornerRadius="5" Background="{DynamicResource MarkBrush}" BorderBrush="{DynamicResource SurfaceBrush}"
             BorderThickness="1" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,1,1,0" IsHitTestVisible="False" Visibility="Collapsed"/>
    </Grid>
    <Border Width="29" Height="29" CornerRadius="9" Background="{DynamicResource AccentBrush}" Margin="0,0,9,0">
     <TextBlock Text="↗" FontSize="17" Foreground="{DynamicResource MarkBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
    <TextBlock Text="EdgeLauncher" FontSize="17" FontWeight="SemiBold" VerticalAlignment="Center"/>
   </DockPanel>
   <ScrollViewer x:Name="Nav" Grid.Row="1" Background="Transparent" HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Disabled" VerticalAlignment="Center">
    <StackPanel x:Name="Categories" Orientation="Horizontal"/>
   </ScrollViewer>
   <Border Grid.Row="2" Background="{DynamicResource PanelBrush}" BorderBrush="{DynamicResource PanelBorderBrush}" BorderThickness="1" CornerRadius="18">
    <Grid>
     <Grid x:Name="Browse">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <Grid Margin="13,12,13,3" Height="36">
       <TextBox x:Name="Search" Style="{StaticResource SearchInput}" AutomationProperties.Name="{DynamicResource L.Search}"/>
       <Canvas Width="16" Height="16" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="11,0,0,0" IsHitTestVisible="False">
        <Ellipse Width="11" Height="11" Canvas.Left="1" Canvas.Top="1" Stroke="{DynamicResource MutedBrush}" StrokeThickness="1.5"/>
        <Line X1="10" Y1="10" X2="15" Y2="15" Stroke="{DynamicResource MutedBrush}" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
       </Canvas>
       <TextBlock x:Name="SearchHint" Text="{DynamicResource L.Search}" Foreground="{DynamicResource MutedBrush}" FontSize="13"
                  Margin="33,0,33,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
       <Button x:Name="SearchClear" Content="×" Style="{StaticResource Action}" Visibility="Collapsed" Width="25" Height="26"
               Padding="0" Margin="0,0,5,0" HorizontalAlignment="Right" Background="Transparent" ToolTip="{DynamicResource L.ClearSearch}" AutomationProperties.Name="{DynamicResource L.ClearSearch}"/>
      </Grid>
      <ScrollViewer x:Name="Apps" Grid.Row="1" Style="{StaticResource PanelScrollViewer}" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" AllowDrop="True" Background="Transparent" Padding="8">
       <WrapPanel x:Name="Tiles" ItemWidth="132"/>
      </ScrollViewer>
      <TextBlock x:Name="Empty" Grid.Row="1" Text="{DynamicResource L.Empty}" Foreground="{DynamicResource MutedBrush}" FontSize="14"
       HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False"/>
     </Grid>
     <ScrollViewer x:Name="Options" Style="{StaticResource PanelScrollViewer}" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
      <StackPanel Margin="14">
       <TextBlock Text="{DynamicResource L.Settings}" FontSize="19" FontWeight="SemiBold" Margin="0,0,0,9"/>
       <TextBlock Text="{DynamicResource L.Language}" Foreground="{DynamicResource MutedBrush}" Margin="0,0,0,5"/>
       <ComboBox x:Name="Language" AutomationProperties.Name="{DynamicResource L.Language}" Style="{StaticResource SettingsCombo}" Margin="0,0,0,12"/>
       <TextBlock Text="{DynamicResource L.Theme}" Foreground="{DynamicResource MutedBrush}" Margin="0,0,0,5"/>
       <ComboBox x:Name="Theme" AutomationProperties.Name="{DynamicResource L.Theme}" Style="{StaticResource SettingsCombo}" Margin="0,0,0,12"/>
       <TextBlock Text="{DynamicResource L.Monitor}" Foreground="{DynamicResource MutedBrush}" Margin="0,0,0,5"/>
       <ComboBox x:Name="Monitor" AutomationProperties.Name="{DynamicResource L.Monitor}" Style="{StaticResource SettingsCombo}" Margin="0,0,0,12"/>
       <TextBlock Text="{DynamicResource L.Edge}" Foreground="{DynamicResource MutedBrush}" Margin="0,0,0,5"/>
       <ComboBox x:Name="Edge" AutomationProperties.Name="{DynamicResource L.Edge}" Style="{StaticResource SettingsCombo}" Margin="0,0,0,15"/>
       <CheckBox x:Name="Startup" Content="{DynamicResource L.Startup}"
                 Style="{StaticResource SettingsCheck}" Margin="0,0,0,15"/>
       <Button x:Name="Apply" Content="{DynamicResource L.Apply}" HorizontalAlignment="Left" Background="{DynamicResource AccentBrush}" Style="{StaticResource Action}"/>
       <Border Height="1" Background="{DynamicResource PanelBorderBrush}" Margin="0,18,0,13"/>
       <TextBlock Text="{DynamicResource L.Updates}" FontSize="16" FontWeight="SemiBold" Margin="0,0,0,7"/>
       <TextBlock x:Name="UpdateStatus" Foreground="{DynamicResource MutedBrush}" TextWrapping="Wrap" Margin="0,0,0,9"/>
       <StackPanel Orientation="Horizontal">
        <Button x:Name="UpdateCheck" Content="{DynamicResource L.Check}" Style="{StaticResource Action}" Margin="0,0,7,0"/>
        <Button x:Name="UpdateInstall" Content="{DynamicResource L.CopyLink}" Background="{DynamicResource AccentBrush}" Style="{StaticResource Action}" Visibility="Collapsed"/>
       </StackPanel>
      </StackPanel>
     </ScrollViewer>
    </Grid>
   </Border>
   <DockPanel Grid.Row="3" VerticalAlignment="Bottom">
    <Button x:Name="Exit" DockPanel.Dock="Right" Content="{DynamicResource L.Exit}" Style="{StaticResource Action}"/>
    <StackPanel x:Name="Actions" Orientation="Horizontal">
     <Button x:Name="AddShortcut" Content="{DynamicResource L.AddShortcut}" Background="{DynamicResource AccentBrush}" Margin="0,0,7,0" Style="{StaticResource Action}"/>
     <Button x:Name="AddFolder" Content="{DynamicResource L.AddFolder}" Margin="0,0,7,0" Style="{StaticResource Action}"/>
     <Button x:Name="AddGroup" Content="{DynamicResource L.AddGroup}" Style="{StaticResource Action}"/>
    </StackPanel>
   </DockPanel>
  </Grid>
 </Border>
</Window>
"@
$reader = New-Object System.Xml.XmlNodeReader($markup)
try { $window = [Windows.Markup.XamlReader]::Load($reader) }
finally { $reader.Dispose() }
$ui = @{}
foreach ($name in 'Surface','Slide','Zoom','Settings','UpdateBadge','Nav','Categories','Browse','Search','SearchHint','SearchClear','Apps','Tiles','Empty','Options','Language','UpdateStatus','UpdateCheck','UpdateInstall','Theme','Monitor','Edge','Startup','Apply','Actions','AddShortcut','AddFolder','AddGroup','Exit') {
    $ui[$name] = $window.FindName($name)
}
function Set-LanguageResources {
    foreach ($key in $localizedText[$state.Language].Keys) { $window.Resources['L.' + $key] = Get-Text $key }
}
Set-LanguageResources
$activeGroup = $state.Groups | Select-Object -First 1
$iconCache = @{}
$converter = New-Object Windows.Media.BrushConverter
$themes = [ordered]@{
    Graphite = @{
        Name='Графит'; Top='#21222D'; Bottom='#101116'
        Text='#F2F3F8'; Muted='#AFB2C1'; Frame='#383A48'
        Panel='#111219'; PanelBorder='#2A2C37'; Card='#20222D'; Control='#282A34'
        Accent='#363C68'; Mark='#D0D6FF'; Hover='#8C92C9'; Focus='#CBD0FF'
    }
    Aurora = @{
        Name='Северное сияние'; Top='#17443E'; Bottom='#101B25'
        Text='#EAFFF7'; Muted='#ABD2CB'; Frame='#3A6D66'
        Panel='#0D2124'; PanelBorder='#2B4A4D'; Card='#19373A'; Control='#244649'
        Accent='#246655'; Mark='#C3FFE1'; Hover='#6EE7BE'; Focus='#B9FFE6'
    }
    Sunset = @{
        Name='Закат'; Top='#69344F'; Bottom='#261822'
        Text='#FFF5F0'; Muted='#E1BEC9'; Frame='#905B70'
        Panel='#301D2A'; PanelBorder='#583849'; Card='#4A293C'; Control='#553249'
        Accent='#87445A'; Mark='#FFE6C8'; Hover='#F8AB9D'; Focus='#FFD2BB'
    }
    Porcelain = @{
        Name='Фарфор'; Top='#FAF6EF'; Bottom='#EAE5F3'
        Text='#29243D'; Muted='#5C5670'; Frame='#A7A0BC'
        Panel='#F7F4FA'; PanelBorder='#D5CCE2'; Card='#EAE2F3'; Control='#E6DDED'
        Accent='#D1C3EE'; Mark='#44346B'; Hover='#8F78B2'; Focus='#644996'
    }
}

function Set-LauncherTheme($key) {
    $theme = $themes[$key]
    $gradient = New-Object Windows.Media.LinearGradientBrush
    $gradient.StartPoint = [Windows.Point]::new(0, 0)
    $gradient.EndPoint = [Windows.Point]::new(0.85, 1)
    $gradient.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.ColorConverter]::ConvertFromString($theme.Top), 0))
    $gradient.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.ColorConverter]::ConvertFromString($theme.Bottom), 0.9))
    $gradient.Freeze()
    $window.Resources['SurfaceBrush'] = $gradient.PSObject.BaseObject
    foreach ($name in 'Text','Muted','Frame','Panel','PanelBorder','Card','Control','Accent','Mark','Hover','Focus') {
        $brush = $converter.ConvertFromString($theme[$name])
        $brush.Freeze()
        $window.Resources[$name + 'Brush'] = $brush.PSObject.BaseObject
    }
}

if (!$themes.Contains($state.Theme)) { $state.Theme = 'Graphite' }
$themeKeys = @($themes.Keys)
Set-LauncherTheme $state.Theme

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class EdgeLauncherIcons
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct ShellFileInfo
    {
        public IntPtr Icon;
        public int IconIndex;
        public uint Attributes;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string DisplayName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string TypeName;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SHDefExtractIcon(string path, int index, uint flags,
        out IntPtr largeIcon, IntPtr smallIcon, uint iconSize);

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SHGetFileInfo(string path, uint attributes,
        out ShellFileInfo info, uint size, uint flags);

    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr icon);

    public static IntPtr Extract(string path, int index)
    {
        IntPtr icon;
        if (SHDefExtractIcon(path, index, 0, out icon, IntPtr.Zero, 64) == 0)
            return icon;
        if (icon != IntPtr.Zero) DestroyIcon(icon);
        return IntPtr.Zero;
    }

    public static IntPtr GetShellIcon(string path)
    {
        ShellFileInfo info;
        const uint getIcon = 0x100;
        SHGetFileInfo(path, 0, out info, (uint)Marshal.SizeOf(typeof(ShellFileInfo)), getIcon);
        return info.Icon;
    }
}
"@

function Get-ShortcutIcon($path) {
    $iconFile = ''
    $iconIndex = 0
    switch ([IO.Path]::GetExtension($path)) {
        '.lnk' {
            $shell = New-Object -ComObject WScript.Shell
            $shortcut = $shell.CreateShortcut($path)
            $location = $shortcut.IconLocation
            if ($location -match '^(?<file>.*),\s*(?<index>-?\d+)$') {
                $iconFile = $Matches.file
                [int]::TryParse($Matches.index, [ref]$iconIndex) | Out-Null
            }
            else { $iconFile = $location }
        }
        '.url' {
            foreach ($line in Get-Content -LiteralPath $path -ErrorAction Stop) {
                if ($line -match '^\s*IconFile\s*=\s*(.+)$') { $iconFile = $Matches[1] }
                elseif ($line -match '^\s*IconIndex\s*=\s*(-?\d+)\s*$') {
                    [int]::TryParse($Matches[1], [ref]$iconIndex) | Out-Null
                }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($iconFile)) { return [IntPtr]::Zero }

    $iconFile = [Environment]::ExpandEnvironmentVariables($iconFile.Trim().Trim('"'))
    if (![IO.Path]::IsPathRooted($iconFile)) {
        $iconFile = Join-Path ([IO.Path]::GetDirectoryName($path)) $iconFile
    }
    if ([IO.File]::Exists($iconFile)) { return [EdgeLauncherIcons]::Extract($iconFile, $iconIndex) }
    return [IntPtr]::Zero
}

function Get-AppImage($path) {
    if ($iconCache.ContainsKey($path)) { return $iconCache[$path] }
    $icon = [IntPtr]::Zero
    if ([IO.File]::Exists($path)) {
        try { $icon = Get-ShortcutIcon $path } catch {}
        if ($icon -eq [IntPtr]::Zero) { $icon = [EdgeLauncherIcons]::GetShellIcon($path) }
    }
    elseif ([IO.Directory]::Exists($path)) {
        $icon = [EdgeLauncherIcons]::GetShellIcon($path)
    }
    $handle = if ($icon -eq [IntPtr]::Zero) { [Drawing.SystemIcons]::Application.Handle } else { $icon }
    try {
        $image = [Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon(
            $handle, [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        $image.Freeze()
        $iconCache[$path] = $image
        return $image
    }
    finally {
        if ($icon -ne [IntPtr]::Zero) { [EdgeLauncherIcons]::DestroyIcon($icon) | Out-Null }
    }
}
function Set-PanelMenuTheme($menu) {
    foreach ($key in 'TextBrush','FrameBrush','CardBrush','AccentBrush','PanelBorderBrush') {
        $menu.Resources[$key] = $window.Resources[$key]
    }
}

function Initialize-PanelMenu($menu) {
    $menu.Style = $window.Resources['PanelMenu']
    foreach ($item in $menu.Items) {
        $key = if ($item -is [Windows.Controls.Separator]) { 'PanelMenuSeparator' } else { 'PanelMenuItem' }
        $item.Style = $window.Resources[$key]
    }
    Set-PanelMenuTheme $menu
    $menu.Add_Opened({
        param($sender, $eventArgs)
        Set-PanelMenuTheme $sender
        $script:menuOpen = $true
    })
    $menu.Add_Closed({ $script:menuOpen = $false })
}

function Update-Tiles {
    $ui.Tiles.Children.Clear()
    $query = $ui.Search.Text.Trim()
    $searching = $query.Length -gt 0
    $groups = if ($searching) { @($state.Groups) } elseif ($activeGroup) { @($activeGroup) } else { @() }
    foreach ($group in $groups) {
        foreach ($path in $group.Paths) {
            $name = if ([IO.Directory]::Exists($path)) {
                [IO.DirectoryInfo]::new($path).Name
            } else {
                [IO.Path]::GetFileNameWithoutExtension($path)
            }
            if ($searching -and $name.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -lt 0 -and $group.Name.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            $tile = New-Object Windows.Controls.Button
            $tile.Style = $window.Resources['Action']
            $tile.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, "CardBrush")
            $tile.Height = if ($searching) { 106 } else { 86 }
            $tile.Margin = New-Object Windows.Thickness(5)
            $tile.Padding = New-Object Windows.Thickness(4)
            $tile.Tag = $path
            $tile.ToolTip = if ($searching) { "$name · $($group.Name)" } else { $name }
            $tile.Add_Click({
                param($sender, $eventArgs)
                try {
                    $info = New-Object Diagnostics.ProcessStartInfo
                    $info.FileName = $sender.Tag
                    $info.UseShellExecute = $true
                    [Diagnostics.Process]::Start($info) | Out-Null
                    Close-Launcher
                }
                catch {
                    $script:dialogOpen = $true
                    try { [Windows.MessageBox]::Show($window, (Get-Text 'OpenError' @($sender.Tag)), 'EdgeLauncher') | Out-Null }
                    finally { $script:dialogOpen = $false }
                }
            })
            $content = New-Object Windows.Controls.StackPanel
            $image = New-Object Windows.Controls.Image
            $image.Width = 36
            $image.Height = 36
            $image.Source = Get-AppImage $path
            $content.Children.Add($image) | Out-Null
            $label = New-Object Windows.Controls.TextBlock
            $label.Text = $name
            $label.Width = 107
            $label.TextAlignment = 'Center'
            $label.TextTrimming = 'CharacterEllipsis'
            $label.Margin = New-Object Windows.Thickness(0,7,0,0)
            $content.Children.Add($label) | Out-Null
            if ($searching) {
                $groupLabel = New-Object Windows.Controls.TextBlock
                $groupLabel.Text = $group.Name
                $groupLabel.Width = 107
                $groupLabel.FontSize = 11
                $groupLabel.TextAlignment = 'Center'
                $groupLabel.TextTrimming = 'CharacterEllipsis'
                $groupLabel.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
                $content.Children.Add($groupLabel) | Out-Null
            }
            $tile.Content = $content
            [Windows.Automation.AutomationProperties]::SetName($tile, $name)

            $context = New-Object Windows.Controls.ContextMenu
            $remove = New-Object Windows.Controls.MenuItem
            $remove.Header = Get-Text 'RemoveTile'
            $remove.Tag = @{ Path = $path; Group = $group }
            $remove.Add_Click({
                param($sender, $eventArgs)
                $owner = $sender.Tag.Group
                $previous = @($owner.Paths)
                $owner.Paths = @($previous | Where-Object { $_ -ne $sender.Tag.Path })
                if (!(Save-Panels)) { $owner.Paths = $previous }
                else { $iconCache.Remove($sender.Tag.Path) }
                Update-Tiles
            })
            $context.Items.Add($remove) | Out-Null
            Initialize-PanelMenu $context
            $tile.ContextMenu = $context
            $ui.Tiles.Children.Add($tile) | Out-Null
        }
    }
    $ui.Empty.Text = if (!$activeGroup) { Get-Text 'EmptyGroups' } elseif ($searching) { Get-Text 'NoResults' } else { Get-Text 'Empty' }
    $ui.Empty.Visibility = if ($ui.Tiles.Children.Count) { 'Collapsed' } else { 'Visible' }
}

function Select-Group($group) {
    $script:activeGroup = $group
    $hasGroup = $null -ne $group
    $ui.AddShortcut.IsEnabled = $hasGroup
    $ui.AddFolder.IsEnabled = $hasGroup
    $ui.Search.IsEnabled = $hasGroup
    foreach ($button in $ui.Categories.Children) {
        $brushKey = if ([object]::ReferenceEquals($button.Tag, $group)) { "AccentBrush" } else { "ControlBrush" }
        $button.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, $brushKey)
    }
    $ui.Settings.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, "ControlBrush")
    $ui.Options.Visibility = 'Collapsed'
    $ui.Browse.Visibility = 'Visible'
    $ui.Actions.Visibility = 'Visible'
    if ($ui.Search.Text.Length) { $ui.Search.Clear() } else { Update-Tiles }
    $ui.Apps.ScrollToTop()
}


$categoryDrag = @{ Button = $null; Start = $null; Moving = $false; Marker = $null; Index = -1 }

function Get-CategoryInsertionIndex([double]$x) {
    for ($index = 0; $index -lt $ui.Categories.Children.Count; $index++) {
        $button = $ui.Categories.Children[$index]
        $left = $button.TranslatePoint([Windows.Point]::new(0,0), $ui.Categories).X
        if ($x -lt ($left + $button.ActualWidth / 2)) { return $index }
    }
    return $ui.Categories.Children.Count
}

function Set-CategoryDropMarker([int]$index) {
    if ($categoryDrag.Index -eq $index) { return }
    if ($categoryDrag.Marker) {
        $categoryDrag.Marker.ClearValue([Windows.Controls.Control]::BorderBrushProperty)
        $categoryDrag.Marker.ClearValue([Windows.Controls.Control]::BorderThicknessProperty)
        $categoryDrag.Marker = $null
    }
    $categoryDrag.Index = $index
    if ($index -lt 0) { return }

    $count = $ui.Categories.Children.Count
    $marker = $ui.Categories.Children[[Math]::Min($index, $count - 1)]
    $marker.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, 'FocusBrush')
    $marker.BorderThickness = if ($index -eq $count) {
        [Windows.Thickness]::new(1,1,3,1)
    } else {
        [Windows.Thickness]::new(3,1,1,1)
    }
    $categoryDrag.Marker = $marker
}

function Move-Category($button, [int]$insertionIndex) {
    $children = $ui.Categories.Children
    $from = $children.IndexOf($button)
    if ($from -lt 0 -or $insertionIndex -lt 0 -or $insertionIndex -gt $children.Count) { return }
    $to = $insertionIndex
    if ($to -gt $from) { $to-- }
    if ($to -eq $from) { return }

    $previous = $state.Groups
    $groups = [Collections.Generic.List[object]]::new([object[]]$previous)
    $group = $groups[$from]
    $groups.RemoveAt($from)
    $groups.Insert($to, $group)
    $state.Groups = $groups.ToArray()
    if (!(Save-Panels)) {
        $state.Groups = $previous
        return
    }

    $children.RemoveAt($from)
    $children.Insert($to, $button)
    $button.BringIntoView()
}

function Reset-CategoryDrag {
    $button = $categoryDrag.Button
    $categoryDrag.Button = $null
    $categoryDrag.Moving = $false
    Set-CategoryDropMarker -1
    if ($button) {
        $button.Opacity = 1
        if ($button.IsMouseCaptured) { $button.ReleaseMouseCapture() }
    }
}

function Update-CategoryDrag([Windows.Point]$point) {
    $button = $categoryDrag.Button
    if (!$button) { return }
    if (!$categoryDrag.Moving) {
        if ([Math]::Abs($point.X - $categoryDrag.Start.X) -lt [Windows.SystemParameters]::MinimumHorizontalDragDistance -and
                [Math]::Abs($point.Y - $categoryDrag.Start.Y) -lt [Windows.SystemParameters]::MinimumVerticalDragDistance) { return }
        $categoryDrag.Moving = $true
        $button.Opacity = 0.6
    }
    if ($point.X -lt -12 -or $point.X -gt ($ui.Nav.ActualWidth + 12) -or
            $point.Y -lt -12 -or $point.Y -gt ($ui.Nav.ActualHeight + 12)) {
        Set-CategoryDropMarker -1
        return
    }
    if ($point.X -lt 24 -and $ui.Nav.HorizontalOffset -gt 0) {
        $ui.Nav.ScrollToHorizontalOffset($ui.Nav.HorizontalOffset - 14)
        $ui.Nav.UpdateLayout()
    }
    elseif ($point.X -gt ($ui.Nav.ViewportWidth - 24) -and $ui.Nav.HorizontalOffset -lt $ui.Nav.ScrollableWidth) {
        $ui.Nav.ScrollToHorizontalOffset($ui.Nav.HorizontalOffset + 14)
        $ui.Nav.UpdateLayout()
    }
    $inStrip = $ui.Nav.TranslatePoint($point, $ui.Categories)
    Set-CategoryDropMarker (Get-CategoryInsertionIndex $inStrip.X)
}

function Show-CategoryRemovalDialog($group) {
    [xml]$dialogMarkup = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="{DynamicResource L.DeleteGroup}"
        Width="372" SizeToContent="Height" WindowStyle="None" ResizeMode="NoResize" AllowsTransparency="True"
        Background="Transparent" ShowInTaskbar="False" Topmost="True" WindowStartupLocation="CenterOwner"
        FontFamily="Segoe UI" Foreground="{DynamicResource TextBrush}" UseLayoutRounding="True">
 <Border Background="{DynamicResource CardBrush}" BorderBrush="{DynamicResource FrameBrush}" BorderThickness="1" CornerRadius="19" Padding="20">
  <StackPanel>
   <DockPanel Margin="0,0,0,13" LastChildFill="True">
    <Border DockPanel.Dock="Left" Width="33" Height="33" CornerRadius="11" Background="{DynamicResource AccentBrush}" Margin="0,0,12,0">
     <TextBlock Text="!" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource MarkBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
    <TextBlock Text="{DynamicResource L.DeleteTitle}" FontSize="19" FontWeight="SemiBold" VerticalAlignment="Center"/>
   </DockPanel>
   <TextBlock x:Name="Message" TextWrapping="Wrap" FontSize="14" Foreground="{DynamicResource TextBrush}" Margin="0,0,0,6"/>
   <TextBlock Text="{DynamicResource L.KeepFiles}" TextWrapping="Wrap" FontSize="13" Foreground="{DynamicResource MutedBrush}" Margin="0,0,0,19"/>
   <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
    <Button x:Name="CancelButton" Content="{DynamicResource L.Cancel}" IsDefault="True" IsCancel="True" MinWidth="94" Style="{DynamicResource Action}" Margin="0,0,8,0"/>
    <Button x:Name="DeleteButton" Content="{DynamicResource L.Delete}" MinWidth="94" Background="{DynamicResource AccentBrush}" Style="{DynamicResource Action}"/>
   </StackPanel>
  </StackPanel>
 </Border>
</Window>
"@
    $reader = New-Object System.Xml.XmlNodeReader($dialogMarkup)
    try { $dialog = [Windows.Markup.XamlReader]::Load($reader) }
    finally { $reader.Dispose() }
    foreach ($key in 'Action','TextBrush','MutedBrush','CardBrush','FrameBrush','ControlBrush','AccentBrush','MarkBrush','HoverBrush','FocusBrush') {
        $dialog.Resources[$key] = $window.Resources[$key]
    }
    foreach ($key in $localizedText[$state.Language].Keys) { $dialog.Resources['L.' + $key] = Get-Text $key }
    $dialog.Owner = $window
    $dialog.FindName('Message').Text = Get-Text 'DeleteMessage' @($group.Name)
    $dialog.FindName('CancelButton').Add_Click({
        param($sender, $eventArgs)
        $owner = [Windows.Window]::GetWindow($sender)
        $owner.DialogResult = $false
    })
    $dialog.FindName('DeleteButton').Add_Click({
        param($sender, $eventArgs)
        $owner = [Windows.Window]::GetWindow($sender)
        $owner.DialogResult = $true
    })
    $dialog.Add_ContentRendered({
        param($sender, $eventArgs)
        $sender.FindName('CancelButton').Focus() | Out-Null
    })
    return ($dialog.ShowDialog() -eq $true)
}

function Remove-Category($button) {
    $children = $ui.Categories.Children
    $index = $children.IndexOf($button)
    if ($index -lt 0 -or $index -ge $state.Groups.Count -or ![object]::ReferenceEquals($state.Groups[$index], $button.Tag)) { return }
    $previous = $state.Groups
    $groups = [Collections.Generic.List[object]]::new([object[]]$previous)
    $groups.RemoveAt($index)
    $state.Groups = $groups.ToArray()
    if (!(Save-Panels)) {
        $state.Groups = $previous
        return
    }
    $children.RemoveAt($index)
    if ([object]::ReferenceEquals($activeGroup, $button.Tag)) {
        $next = if ($groups.Count) { $groups[[Math]::Min($index, $groups.Count - 1)] } else { $null }
        Select-Group $next
    }
    else { Update-Tiles }
}

function Add-Category($group) {
    $button = New-Object Windows.Controls.Button
    $button.Style = $window.Resources['Action']
    $button.Content = $group.Name
    $button.Tag = $group
    $button.MaxWidth = 240
    $button.ToolTip = $group.Name
    $button.Margin = New-Object Windows.Thickness(0,0,7,0)
    $button.Add_Click({ param($sender, $eventArgs) Select-Group $sender.Tag })
    $button.Add_PreviewMouseLeftButtonDown({
        param($sender, $eventArgs)
        $sender.Focus() | Out-Null
        if (!$sender.CaptureMouse()) { return }
        $categoryDrag.Button = $sender
        $categoryDrag.Start = $eventArgs.GetPosition($ui.Nav)
        $eventArgs.Handled = $true
    })
    $button.Add_PreviewMouseMove({
        param($sender, $eventArgs)
        if (![object]::ReferenceEquals($categoryDrag.Button, $sender) -or $eventArgs.LeftButton -ne 'Pressed') { return }
        Update-CategoryDrag ($eventArgs.GetPosition($ui.Nav))
        $eventArgs.Handled = $categoryDrag.Moving
    })
    $button.Add_PreviewMouseLeftButtonUp({
        param($sender, $eventArgs)
        if (![object]::ReferenceEquals($categoryDrag.Button, $sender)) { return }
        $eventArgs.Handled = $true
        Update-CategoryDrag ($eventArgs.GetPosition($ui.Nav))
        $moving = $categoryDrag.Moving
        $index = $categoryDrag.Index
        $point = $eventArgs.GetPosition($sender)
        Reset-CategoryDrag
        if ($moving) { Move-Category $sender $index }
        elseif ($point.X -ge 0 -and $point.X -lt $sender.ActualWidth -and $point.Y -ge 0 -and $point.Y -lt $sender.ActualHeight) {
            Select-Group $sender.Tag
        }
    })
    $button.Add_LostMouseCapture({
        param($sender, $eventArgs)
        if ([object]::ReferenceEquals($categoryDrag.Button, $sender)) { Reset-CategoryDrag }
    })
    $context = New-Object Windows.Controls.ContextMenu
    $left = New-Object Windows.Controls.MenuItem
    $left.Header = Get-Text 'MoveLeft'
    $left.Tag = $button
    $left.Add_Click({
        param($sender, $eventArgs)
        $from = $ui.Categories.Children.IndexOf($sender.Tag)
        Move-Category $sender.Tag ($from - 1)
    })
    $right = New-Object Windows.Controls.MenuItem
    $right.Header = Get-Text 'MoveRight'
    $right.Tag = $button
    $right.Add_Click({
        param($sender, $eventArgs)
        $from = $ui.Categories.Children.IndexOf($sender.Tag)
        Move-Category $sender.Tag ($from + 2)
    })
    $context.Items.Add($left) | Out-Null
    $context.Items.Add($right) | Out-Null
    $context.Items.Add((New-Object Windows.Controls.Separator)) | Out-Null
    $delete = New-Object Windows.Controls.MenuItem
    $delete.Header = Get-Text 'DeleteGroup'
    $delete.Tag = $button
    $delete.Add_Click({
        param($sender, $eventArgs)
        $target = $sender.Tag
        $script:dialogOpen = $true
        try {
            if (Show-CategoryRemovalDialog $target.Tag) { Remove-Category $target }
        }
        finally { $script:dialogOpen = $false }
    })
    $context.Items.Add($delete) | Out-Null
    Initialize-PanelMenu $context
    $context.Add_Opened({
        param($sender, $eventArgs)
        $sender.Items[0].Header = Get-Text 'MoveLeft'
        $sender.Items[1].Header = Get-Text 'MoveRight'
        $sender.Items[3].Header = Get-Text 'DeleteGroup'
        $from = $ui.Categories.Children.IndexOf($sender.Items[0].Tag)
        $sender.Items[0].IsEnabled = $from -gt 0
        $sender.Items[1].IsEnabled = $from -ge 0 -and $from -lt ($ui.Categories.Children.Count - 1)
    })
    $button.ContextMenu = $context
    $ui.Categories.Children.Add($button) | Out-Null
}

function Add-Paths($paths) {
    if (!$activeGroup) { return }
    $previous = @($activeGroup.Paths)
    foreach ($path in $paths) {
        $isFolder = [IO.Directory]::Exists($path)
        $isShortcut = [IO.File]::Exists($path) -and [IO.Path]::GetExtension($path) -in '.exe', '.lnk', '.url', '.appref-ms'
        if (($isFolder -or $isShortcut) -and $path -notin $activeGroup.Paths) {
            $activeGroup.Paths = @($activeGroup.Paths) + $path
        }
    }
    if ($activeGroup.Paths.Count -eq $previous.Count) { return }
    if (!(Save-Panels)) { $activeGroup.Paths = $previous }
    Update-Tiles
}

foreach ($group in $state.Groups) { Add-Category $group }
Select-Group $activeGroup
$ui.Search.Add_TextChanged({
    $hasQuery = $ui.Search.Text.Length -gt 0
    $ui.SearchHint.Visibility = if ($hasQuery) { 'Collapsed' } else { 'Visible' }
    $ui.SearchClear.Visibility = if ($hasQuery) { 'Visible' } else { 'Collapsed' }
    Update-Tiles
    $ui.Apps.ScrollToTop()
})
$ui.SearchClear.Add_Click({ $ui.Search.Clear(); $ui.Search.Focus() | Out-Null })
$ui.Nav.Add_PreviewMouseWheel({
    param($sender, $eventArgs)
    if ($sender.ScrollableWidth -gt 0) {
        $sender.ScrollToHorizontalOffset($sender.HorizontalOffset - $eventArgs.Delta)
        $eventArgs.Handled = $true
    }
})
$ui.Apps.Add_PreviewDragOver({
    param($sender, $eventArgs)
    $eventArgs.Effects = if ($activeGroup -and $eventArgs.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) { 'Copy' } else { 'None' }
    $eventArgs.Handled = $true
})
$ui.Apps.Add_PreviewDrop({
    param($sender, $eventArgs)
    if ($eventArgs.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
        Add-Paths ($eventArgs.Data.GetData([Windows.DataFormats]::FileDrop))
        $eventArgs.Handled = $true
    }
})
$ui.AddShortcut.Add_Click({
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Multiselect = $true
    $dialog.Filter = (Get-Text 'ShortcutFilter') + '|*.exe;*.lnk;*.url;*.appref-ms'
    $script:dialogOpen = $true
    try { if ($dialog.ShowDialog($window)) { Add-Paths $dialog.FileNames } }
    finally { $script:dialogOpen = $false }
})
$ui.AddFolder.Add_Click({
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = Get-Text 'FolderPrompt'
    $dialog.SelectedPath = [Environment]::GetFolderPath('DesktopDirectory')
    $dialog.ShowNewFolderButton = $false
    $script:dialogOpen = $true
    try {
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
            Add-Paths @($dialog.SelectedPath)
        }
    }
    finally {
        $dialog.Dispose()
        $script:dialogOpen = $false
    }
})
$ui.AddGroup.Add_Click({
    $dialog = New-Object Windows.Window
    $dialog.Title = Get-Text 'NewGroup'
    $dialog.Owner = $window
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.ResizeMode = 'NoResize'
    $dialog.SizeToContent = 'Height'
    $dialog.ShowInTaskbar = $false
    $dialog.Width = 310
    $dialog.Background = $window.Resources["CardBrush"]
    foreach ($key in "ControlBrush", "TextBrush", "HoverBrush", "FocusBrush") {
        $dialog.Resources[$key] = $window.Resources[$key]
    }
    $body = New-Object Windows.Controls.StackPanel
    $body.Margin = New-Object Windows.Thickness(16)
    $inputBox = New-Object Windows.Controls.TextBox
    $inputBox.FontSize = 14
    $inputBox.MaxLength = 48
    $inputBox.Padding = New-Object Windows.Thickness(7)
    [Windows.Automation.AutomationProperties]::SetName($inputBox, (Get-Text 'GroupName'))
    $button = New-Object Windows.Controls.Button
    $button.Content = Get-Text 'Create'
    $button.IsDefault = $true
    $button.Margin = New-Object Windows.Thickness(0,12,0,0)
    $button.Style = $window.Resources['Action']
    $button.Add_Click({ if ($inputBox.Text.Trim()) { $dialog.DialogResult = $true } })
    $body.Children.Add($inputBox) | Out-Null
    $body.Children.Add($button) | Out-Null
    $dialog.Content = $body
    $dialog.Add_ContentRendered({ $inputBox.Focus() | Out-Null })
    $script:dialogOpen = $true
    try {
        if ($dialog.ShowDialog()) {
            $group = [pscustomobject]@{ Name = $inputBox.Text.Trim(); Paths = @() }
            $previous = @($state.Groups)
            $state.Groups = $previous + $group
            if (Save-Panels) {
                Add-Category $group
                Select-Group $group
                $ui.Nav.ScrollToRightEnd()
            }
            else { $state.Groups = $previous }
        }
    }
    finally { $script:dialogOpen = $false }
})

function Get-LauncherScreen {
    $screens = [Windows.Forms.Screen]::AllScreens
    foreach ($display in $screens) {
        if ($display.DeviceName -eq $state.Display) { return $display }
    }
    foreach ($display in $screens) {
        if ($display.DeviceName -like '*DISPLAY1') { return $display }
    }
    return [Windows.Forms.Screen]::PrimaryScreen
}

$edgeKeys = @('Left','Right','Top','Bottom')
foreach ($label in 'Русский','English') { $ui.Language.Items.Add($label) | Out-Null }
function Set-LocalizedChoices {
    $ui.Theme.Items.Clear()
    foreach ($key in $themeKeys) { $ui.Theme.Items.Add((Get-Text $key)) | Out-Null }
    $ui.Edge.Items.Clear()
    foreach ($key in $edgeKeys) { $ui.Edge.Items.Add((Get-Text $key)) | Out-Null }
}
Set-LocalizedChoices

# Check public release metadata asynchronously; never run code returned by the service.
Add-Type -ReferencedAssemblies 'System.Web.Extensions.dll' -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Net;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

public sealed class EdgeLauncherRelease
{
    public string Version { get; set; }
    public bool HasInstaller { get; set; }
}

public static class EdgeLauncherReleaseCheck
{
    private sealed class ReleaseClient : WebClient
    {
        protected override WebRequest GetWebRequest(Uri address)
        {
            WebRequest request = base.GetWebRequest(address);
            request.Timeout = 20000;
            return request;
        }
    }
    public static Task<EdgeLauncherRelease> Check()
    {
        return Task.Factory.StartNew(() => {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            using (var client = new ReleaseClient())
            {
                client.Headers[HttpRequestHeader.UserAgent] = "EdgeLauncher";
                client.Headers[HttpRequestHeader.Accept] = "application/vnd.github+json";
                var json = client.DownloadString("https://api.github.com/repos/Ghost-jpg-exe/EdgeLauncher/releases/latest");
                var release = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json);
                string tag = (string)release["tag_name"];
                Version version;
                if ((bool)release["draft"] || (bool)release["prerelease"] || !tag.StartsWith("v") || !Version.TryParse(tag.Substring(1), out version) || version.Build < 0 || version.Revision >= 0)
                    throw new InvalidOperationException("Invalid release version.");
                bool installer = false;
                foreach (var item in (System.Collections.ArrayList)release["assets"])
                {
                    var asset = (Dictionary<string, object>)item;
                    if ((string)asset["name"] == "EdgeLauncherSetup.exe" && (string)asset["state"] == "uploaded") installer = true;
                }
                return new EdgeLauncherRelease { Version = version.ToString(), HasInstaller = installer };
            }
        });
    }
}
"@
$updateTask = $null
$updateVersion = $null
$lastUpdateCheck = [DateTime]::MinValue
$updateTextKey = 'CurrentVersion'
$updateTextValues = @($appVersion)
function Refresh-UpdateText {
    $ui.UpdateStatus.Text = Get-Text $script:updateTextKey $script:updateTextValues
    $ui.Settings.ToolTip = if ($script:updateVersion) { Get-Text 'UpdateTooltip' @($script:updateVersion) } else { Get-Text 'Settings' }
}
function Set-UpdateText([string]$key, [object[]]$values = @()) {
    $script:updateTextKey = $key
    $script:updateTextValues = $values
    Refresh-UpdateText
}
Refresh-UpdateText

function Start-UpdateCheck {
    if ($script:updateTask) { return }
    $script:lastUpdateCheck = [DateTime]::UtcNow
    $script:updateVersion = $null
    $ui.UpdateInstall.Visibility = 'Collapsed'
    $ui.UpdateBadge.Visibility = 'Collapsed'
    Set-UpdateText 'Checking' @($appVersion)
    $ui.UpdateCheck.IsEnabled = $false
    $script:updateTask = [EdgeLauncherReleaseCheck]::Check()
}

function Complete-UpdateCheck {
    if (!$script:updateTask -or !$script:updateTask.IsCompleted) { return }
    $task = $script:updateTask
    $script:updateTask = $null
    try {
        $result = $task.GetAwaiter().GetResult()
        $version = [version]$result.Version
        if ($version -le $appVersion) { Set-UpdateText 'UpToDate' @($appVersion) }
        elseif ($result.HasInstaller) {
            $script:updateVersion = $version
            Set-UpdateText 'Available' @($appVersion,$version)
            $ui.UpdateInstall.Visibility = 'Visible'
            $ui.UpdateBadge.Visibility = 'Visible'

        }
        else { Set-UpdateText 'NoInstaller' @($version) }
    }
    catch { Set-UpdateText 'UpdateError' @($appVersion) }
    finally { $ui.UpdateCheck.IsEnabled = $true }
}

$ui.UpdateCheck.Add_Click({ Start-UpdateCheck })
$ui.UpdateInstall.Add_Click({
    if (!$script:updateVersion) { return }
    try {
        [Windows.Clipboard]::SetText("https://github.com/Ghost-jpg-exe/EdgeLauncher/releases/tag/v$($script:updateVersion)")
        Set-UpdateText 'LinkCopied' @($script:updateVersion)
    }
    catch { Set-UpdateText 'CopyError' }
})
$updateTimer = New-Object Windows.Threading.DispatcherTimer
$updateTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$updateTimer.Add_Tick({
    Complete-UpdateCheck
    if (!$script:updateTask -and !$script:updateVersion -and [DateTime]::UtcNow -gt $script:lastUpdateCheck.AddDays(1)) { Start-UpdateCheck }
})
$ui.Settings.Add_Click({
    $script:displays = @([Windows.Forms.Screen]::AllScreens)
    $selected = Get-LauncherScreen
    $ui.Monitor.Items.Clear()
    foreach ($display in $displays) {
        $number = $display.DeviceName -replace '^.*DISPLAY', ''
        $caption = (Get-Text 'MonitorNumber' @($number))
        if ($display.Primary) { $caption += Get-Text 'Primary' }
        $index = $ui.Monitor.Items.Add($caption)
        if ($display.DeviceName -eq $selected.DeviceName) { $ui.Monitor.SelectedIndex = $index }
    }
    $ui.Startup.IsChecked = [IO.File]::Exists($startupShortcut)
    $ui.Language.SelectedIndex = [Array]::IndexOf($languageKeys, $state.Language)
    $ui.Theme.SelectedIndex = [Array]::IndexOf($themeKeys, $state.Theme)
    $ui.Edge.SelectedIndex = [Math]::Max(0, [Array]::IndexOf($edgeKeys, $state.Edge))
    $ui.Settings.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, "AccentBrush")
    $ui.Options.Visibility = 'Visible'
    $ui.Browse.Visibility = 'Collapsed'
    $ui.Empty.Visibility = 'Collapsed'
    $ui.Actions.Visibility = 'Collapsed'
})
$ui.Apply.Add_Click({
    if ($ui.Monitor.SelectedIndex -lt 0 -or $ui.Edge.SelectedIndex -lt 0 -or $ui.Theme.SelectedIndex -lt 0 -or $ui.Language.SelectedIndex -lt 0) { return }
    $oldDisplay = $state.Display
    $oldEdge = $state.Edge
    $oldTheme = $state.Theme
    $oldLanguage = $state.Language
    $oldScreen = (Get-LauncherScreen).DeviceName
    $state.Display = $displays[$ui.Monitor.SelectedIndex].DeviceName
    $state.Edge = $edgeKeys[$ui.Edge.SelectedIndex]
    $state.Theme = $themeKeys[$ui.Theme.SelectedIndex]
    $state.Language = $languageKeys[$ui.Language.SelectedIndex]
    if (Save-Panels) {
        Set-LanguageResources
        Set-LocalizedChoices
        Refresh-UpdateText
        if ($trayExit) { $trayExit.Text = Get-Text 'Exit' }
        try {
            if ([bool]$ui.Startup.IsChecked -ne [IO.File]::Exists($startupShortcut)) {
                Set-LauncherStartup ([bool]$ui.Startup.IsChecked)
            }
        }
        catch {
            $script:dialogOpen = $true
            try { [Windows.MessageBox]::Show($window, (Get-Text 'StartupError' @($_)), 'EdgeLauncher') | Out-Null }
            finally { $script:dialogOpen = $false }
            $ui.Startup.IsChecked = [IO.File]::Exists($startupShortcut)
        }
        Set-LauncherTheme $state.Theme
        Select-Group $activeGroup
        if ($state.Display -ne $oldScreen -or $state.Edge -ne $oldEdge) { Close-Launcher }
    }
    else {
        $state.Display = $oldDisplay
        $state.Edge = $oldEdge
        $state.Theme = $oldTheme
        $state.Language = $oldLanguage
    }
})
$ui.Exit.Add_Click({ Close-Launcher "Exiting" })
$window.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Key -eq 'Escape' -and $ui.Browse.Visibility -eq 'Visible' -and $ui.Search.Text.Length -gt 0) {
        $ui.Search.Clear()
        $eventArgs.Handled = $true
        return
    }
    if ($eventArgs.Key -eq 'Escape' -and !$menuOpen) {
        Close-Launcher
        $eventArgs.Handled = $true
    }
})
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class EdgeLauncherWindow {
    [StructLayout(LayoutKind.Sequential)]
    public struct Rect { public int Left, Top, Right, Bottom; }

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr handle, out Rect rect);

    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr handle, IntPtr insertAfter,
        int x, int y, int width, int height, uint flags);
}
"@

function Get-WindowBounds {
    $rect = New-Object EdgeLauncherWindow+Rect
    [EdgeLauncherWindow]::GetWindowRect($interop.Handle, [ref]$rect) | Out-Null
    return [Drawing.Rectangle]::FromLTRB($rect.Left, $rect.Top, $rect.Right, $rect.Bottom)
}

$interop = New-Object Windows.Interop.WindowInteropHelper($window)
$window.ShowActivated = $false
$keepOpenUntil = [DateTime]::MinValue
$dialogOpen = $false
$menuOpen = $false
$hoverTicks = 0
$outsideTicks = 0
$armed = $true

function Test-LauncherEdge($screen, [Drawing.Point]$point) {
    $bounds = $screen.Bounds
    if (!$bounds.Contains($point)) { return $false }
    switch ($state.Edge) {
        'Right'  { return $point.X -ge ($bounds.Right - 2) }
        'Top'    { return $point.Y -le ($bounds.Top + 1) }
        'Bottom' { return $point.Y -ge ($bounds.Bottom - 2) }
        default  { return $point.X -le ($bounds.Left + 1) }
    }
}

$motion = @{
    Phase = 'Hidden'
    Generation = 0
    X = 0.0
    Y = 0.0
}

function Start-PanelTransition($phase) {
    $motion.Phase = $phase
    $motion.Generation++
    $generation = $motion.Generation
    $opening = $phase -eq 'Open'
    $milliseconds = if ($opening) { 265 } else { 195 }
    if (![Windows.SystemParameters]::ClientAreaAnimation) { $milliseconds = 0 }
    $duration = [Windows.Duration]::new([TimeSpan]::FromMilliseconds($milliseconds))
    $ease = New-Object Windows.Media.Animation.CubicEase
    $ease.EasingMode = if ($opening) { 'EaseOut' } else { 'EaseIn' }

    $x = if ($opening) { 0.0 } else { $motion.X }
    $y = if ($opening) { 0.0 } else { $motion.Y }
    $zoom = if ($opening) { 1.0 } else { 0.96 }
    $opacity = if ($opening) { 1.0 } else { 0.0 }
    $slideX = [Windows.Media.Animation.DoubleAnimation]::new($ui.Slide.X, $x, $duration)
    $slideY = [Windows.Media.Animation.DoubleAnimation]::new($ui.Slide.Y, $y, $duration)
    $scaleX = [Windows.Media.Animation.DoubleAnimation]::new($ui.Zoom.ScaleX, $zoom, $duration)
    $scaleY = [Windows.Media.Animation.DoubleAnimation]::new($ui.Zoom.ScaleY, $zoom, $duration)
    $fade = [Windows.Media.Animation.DoubleAnimation]::new($ui.Surface.Opacity, $opacity, $duration)
    foreach ($animation in $slideX,$slideY,$scaleX,$scaleY,$fade) { $animation.EasingFunction = $ease }
    if (!$opening) {
        # A reversed close must never hide the newly opened window.
        $fade.Add_Completed({
            if ($motion.Generation -ne $generation) { return }
            $motion.Phase = 'Hidden'
            if ($phase -eq 'Exiting') { $window.Close() }
            else { $window.Hide() }
        }.GetNewClosure())
    }
    $ui.Slide.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $slideX)
    $ui.Slide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $slideY)
    $ui.Zoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $scaleX)
    $ui.Zoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $scaleY)
    $ui.Surface.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
}

function Close-Launcher($phase = 'Closing') {
    if (!$window.IsVisible) {
        if ($phase -eq 'Exiting') { $window.Close() }
        return
    }
    if ($motion.Phase -eq $phase -or $motion.Phase -eq 'Exiting') { return }
    Start-PanelTransition $phase
}

function Show-Launcher($screen, [Drawing.Point]$point) {
    $area = $screen.WorkingArea
    $ui.Surface.BeginAnimation([Windows.UIElement]::OpacityProperty, $null)
    $ui.Surface.Opacity = 0
    $handle = $interop.EnsureHandle()
    # Move the hidden window first so its measured size uses the target display's scaling.
    [EdgeLauncherWindow]::SetWindowPos($handle, [IntPtr]::Zero, $area.Left, $area.Top, 0, 0, 0x15) | Out-Null
    $scale = [Windows.Media.VisualTreeHelper]::GetDpi($window).DpiScaleY
    $availableHeight = [Math]::Floor($area.Height / $scale)
    $window.Height = [Math]::Min($availableHeight, [Math]::Max(540, [Math]::Round($availableHeight * 0.78)))
    $window.Show()
    $bounds = Get-WindowBounds
    $left = [Math]::Max($area.Left, [Math]::Min($area.Right - $bounds.Width, [int]($point.X - $bounds.Width / 2)))
    $top = [Math]::Max($area.Top, [Math]::Min($area.Bottom - $bounds.Height, [int]($point.Y - $bounds.Height / 2)))
    $motion.X = -28.0
    $motion.Y = 0.0
    $origin = [Windows.Point]::new(0, 0.5)
    switch ($state.Edge) {
        'Right' {
            $left = [Math]::Max($area.Left, $area.Right - $bounds.Width)
            $motion.X = 28.0
            $origin = [Windows.Point]::new(1, 0.5)
        }
        'Top' {
            $top = $area.Top
            $motion.X = 0.0
            $motion.Y = -28.0
            $origin = [Windows.Point]::new(0.5, 0)
        }
        'Bottom' {
            $top = [Math]::Max($area.Top, $area.Bottom - $bounds.Height)
            $motion.X = 0.0
            $motion.Y = 28.0
            $origin = [Windows.Point]::new(0.5, 1)
        }
        default { $left = $area.Left }
    }
    [EdgeLauncherWindow]::SetWindowPos($handle, [IntPtr]::Zero, $left, $top, 0, 0, 0x15) | Out-Null
    $ui.Surface.RenderTransformOrigin = $origin
    $ui.Slide.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $null)
    $ui.Slide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $null)
    $ui.Zoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    $ui.Zoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $null)
    $ui.Slide.X = $motion.X
    $ui.Slide.Y = $motion.Y
    $ui.Zoom.ScaleX = 0.96
    $ui.Zoom.ScaleY = 0.96
    Start-PanelTransition 'Open'
    $script:outsideTicks = 0
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(80)
$timer.Add_Tick({
    $point = [Windows.Forms.Cursor]::Position
    $screen = Get-LauncherScreen
    $atEdge = Test-LauncherEdge $screen $point

    if (!$atEdge) { $script:hoverTicks = 0; $script:armed = $true }
    if ($window.IsVisible) {
        if ($categoryDrag.Moving) { Update-CategoryDrag ([Windows.Input.Mouse]::GetPosition($ui.Nav)) }
        if ($motion.Phase -in "Closing","Exiting") { return }
        if ($dialogOpen -or $menuOpen -or $categoryDrag.Button -or $ui.Monitor.IsDropDownOpen -or $ui.Theme.IsDropDownOpen -or $ui.Edge.IsDropDownOpen -or $ui.Language.IsDropDownOpen -or
                [DateTime]::UtcNow -lt $keepOpenUntil -or $atEdge -or (Get-WindowBounds).Contains($point)) {
            $script:outsideTicks = 0
            if ($motion.Phase -eq "HoverClosing") { Start-PanelTransition "Open" }
        }
        elseif ($motion.Phase -ne "HoverClosing") {
            $script:outsideTicks++
            if ($outsideTicks -ge 4) { Close-Launcher "HoverClosing" }
        }
        return
    }
    if (!$atEdge -or !$armed) { return }
    $script:hoverTicks++
    if ($hoverTicks -ge 3) {
        $script:armed = $false
        Show-Launcher $screen $point
    }
})

$tray = New-Object Windows.Forms.NotifyIcon
$launcherIcon = $null
try { $launcherIcon = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $PSScriptRoot 'EdgeLauncher.exe')) } catch { }
$tray.Icon = if ($launcherIcon) { $launcherIcon } else { [Drawing.SystemIcons]::Application }
$tray.Text = 'EdgeLauncher'
$tray.Visible = $true
$trayMenu = New-Object Windows.Forms.ContextMenuStrip
$trayExit = $trayMenu.Items.Add((Get-Text 'Exit'))
$trayExit.Add_Click({ Close-Launcher "Exiting" })
$tray.ContextMenuStrip = $trayMenu
$tray.Add_DoubleClick({
    if (!$window.IsVisible) {
        $screen = Get-LauncherScreen
        $script:keepOpenUntil = [DateTime]::UtcNow.AddSeconds(2)
        $area = $screen.WorkingArea
        $center = [Drawing.Point]::new(($area.Left + [int]($area.Width / 2)), ($area.Top + [int]($area.Height / 2)))
        Show-Launcher $screen $center
    }
    elseif ($motion.Phase -eq "HoverClosing") {
        $script:keepOpenUntil = [DateTime]::UtcNow.AddSeconds(2)
        Start-PanelTransition "Open"
    }
    $window.Activate() | Out-Null
})

$window.Add_Closed({ [Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvokeShutdown('Normal') })
try {
    $timer.Start()
    $updateTimer.Start()
    Start-UpdateCheck
    [Windows.Threading.Dispatcher]::Run()
}
finally {
    $timer.Stop()
    $updateTimer.Stop()
    $tray.Dispose()
    if ($launcherIcon) { $launcherIcon.Dispose() }
    $trayMenu.Dispose()
    $instance.ReleaseMutex()
    $instance.Dispose()
}
