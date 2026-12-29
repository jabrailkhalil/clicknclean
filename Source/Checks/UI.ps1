# Windows PowerShell -STA. Render the real shell with an isolated cache catalog.
# The one cleanup click is gated on an exact allowlist of one temporary .tmp file.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Exe,[Parameter(Mandatory=$true)][string]$Images)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName WindowsBase,PresentationCore,PresentationFramework,System.Xaml
$exePath=(Resolve-Path -LiteralPath $Exe).ProviderPath
$a=[Reflection.Assembly]::LoadFrom($exePath)
$imagesPath=[IO.Directory]::CreateDirectory($Images).FullName
$stat=[Reflection.BindingFlags]'Static,NonPublic'
$inst=[Reflection.BindingFlags]'Instance,NonPublic,DeclaredOnly'
$ct=[Threading.CancellationToken]::None
$cache=$a.GetType('Clicknwin.CacheSweep',$true)
$shell=$a.GetType('Clicknwin.Shell',$true)
$tree=[IO.Path]::Combine([IO.Path]::GetTempPath(),('clicknclean-ui-'+[Guid]::NewGuid().ToString('N')))
if([IO.Directory]::Exists($tree)){throw 'Fixture path already exists'}
$local=[IO.Path]::Combine($tree,'Local')
$roaming=[IO.Path]::Combine($tree,'Roaming')
$downloads=[IO.Path]::Combine($tree,'Downloads')
$settings=[IO.Path]::Combine($tree,'Settings')
$files=[Collections.Generic.List[string]]::new()
function Add-Sample([string]$name,[int]$bytes,[int]$days){
    $p=[IO.Path]::GetFullPath([IO.Path]::Combine($tree,$name))
    if(!$p.StartsWith($tree+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Invalid fixture root'}
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p))
    $stream=[IO.File]::Open($p,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try{$files.Add($p);$stream.SetLength($bytes)}finally{$stream.Dispose()}
    $stamp=[DateTime]::UtcNow.AddDays(-$days)
    [IO.File]::SetCreationTimeUtc($p,$stamp)
    [IO.File]::SetLastWriteTimeUtc($p,$stamp)
    return $p
}
function Pump([int]$ms=60){
    $frame=[Windows.Threading.DispatcherFrame]::new()
    $timer=[Windows.Threading.DispatcherTimer]::new()
    $timer.Interval=[TimeSpan]::FromMilliseconds($ms)
    $timer.add_Tick({$frame.Continue=$false;$timer.Stop()}.GetNewClosure())
    $timer.Start();[Windows.Threading.Dispatcher]::PushFrame($frame)
}
function Save-View($visual,[string]$name,[double]$scale=1.5){
    $visual.UpdateLayout()
    $width=[int][Math]::Ceiling($visual.ActualWidth*$scale)
    $height=[int][Math]::Ceiling($visual.ActualHeight*$scale)
    if($width -lt 3 -or $height -lt 3){throw ('Invisible view '+$name)}
    $rt=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96*$scale,96*$scale,[Windows.Media.PixelFormats]::Pbgra32)
    $rt.Render($visual)
    $enc=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rt))
    $stream=[IO.File]::Create((Join-Path $imagesPath ($name+'.png')))
    try{$enc.Save($stream)}finally{$stream.Dispose()}
}
function Find-Node($root,[string]$id){
    if($root -isnot [Windows.DependencyObject]){return}
    if([Windows.Automation.AutomationProperties]::GetAutomationId($root) -eq $id){return $root}
    foreach($child in [Windows.LogicalTreeHelper]::GetChildren($root)){
        $result=Find-Node $child $id
        if($result){return $result}
    }
}
function Control([string]$id){
    $obj=Find-Node $window.Content $id
    if(!$obj){throw ('Missing control '+$id)}
    return $obj
}
function Click-Control([string]$id){
    $button=Control $id
    if(!$button.IsEnabled){throw ('Disabled control '+$id)}
    [void]$button.GetType().GetMethod('OnClick',[Reflection.BindingFlags]'Instance,NonPublic').Invoke($button,$null)
    Pump
}
function Read-Field([string]$name){return $shell.GetField($name,$inst).GetValue($window)}
function Field($item,[string]$name){return $cache.GetField($name,$inst).GetValue($item)}
function Render-Test(){
    [void]$shell.GetMethod('Render',$inst).Invoke($window,$null)
    Pump
}
function Set-Samples([bool]$personal){
    $rows=$cache.GetMethod('Inspect',$stat).Invoke($null,@($local,$roaming,$ct))
    foreach($item in $rows){
        if((Field $item 'sourceLocal') -ne $local -or (Field $item 'sourceRoaming') -ne $roaming -or (Field $item 'AdminScan') -or (Field $item 'Nvidia')){throw 'Wrong cache scope'}
        foreach($file in $cache.GetField('Files',$inst).GetValue($item)){
            if(!$files.Contains($file.Path)){throw 'Unknown file surfaced'}
        }
    }
    if($personal){
        $scan=$cache.GetMethod('ScanDownloads',$stat).Invoke($null,@($downloads,$ct))
        if((Field $scan 'DownloadRoot') -ne $downloads -or $cache.GetField('Files',$inst).GetValue($scan).Count -ne 2){throw 'Wrong download candidates'}
        $rows+=@($scan)
    }
    $typed=[Array]::CreateInstance($cache,$rows.Length)
    for($i=0;$i -lt $rows.Length;$i++){$typed[$i]=$rows[$i]}
    $shell.GetField('caches',$inst).SetValue($window,$typed)
}
function Check-Review(){
    $sample=(Read-Field 'caches'|Where-Object {(Field $_ 'Id') -eq 'downloads'})
    $review=$shell.GetMethod('ReviewPersonal',$inst)
    $typed=[Array]::CreateInstance($cache,1);$typed[0]=$sample
    $chosen=[Activator]::CreateInstance($review.GetParameters()[1].ParameterType)
    $dialogTimer=[Windows.Threading.DispatcherTimer]::new()
    $dialogTimer.Interval=[TimeSpan]::FromMilliseconds(150)
    $dialogTimer.add_Tick({
        $dialogTimer.Stop()
        $sheet=$window.OwnedWindows[0]
        if(!$sheet){throw 'Review did not open'}
        try{
            if(!(Find-Node $sheet.Content 'review-confirm')){throw 'Missing confirmation'}
            if($chosen.Count -ne 1 -or ($chosen|Select-Object -First 1).Path -ne $oldDownload){throw 'Wrong default in review'}
            Save-View $sheet.Content 'downloads'
        }finally{$sheet.Close()}
    })
    $dialogTimer.Start()
    if($review.Invoke($window,@($typed,$chosen))){throw 'Review accepted without approval'}
    if(![IO.File]::Exists($oldDownload)){throw 'Downloads must never change'}
}
function Check-Report(){
    $reportTimer=[Windows.Threading.DispatcherTimer]::new()
    $reportTimer.Interval=[TimeSpan]::FromMilliseconds(150)
    $reportTimer.add_Tick({
        $reportTimer.Stop()
        $sheet=$window.OwnedWindows[0]
        if(!$sheet){throw 'Report did not open'}
        try{
            $rows=$sheet.GetType().GetField('Body',$inst).GetValue($sheet).Children
            $text=($rows|Where-Object {$_ -is [Windows.Controls.TextBox]}|Select-Object -Last 1).Text
            if($text -notmatch 'Temporary files' -or $text -notmatch 'Deleted 1'){throw 'Missing cleanup counters in report'}
            Save-View $sheet.Content 'report'
        }finally{$sheet.Close()}
    })
    $reportTimer.Start()
    Click-Control 'report'
}
try{
    $ready=Add-Sample 'Local\Temp\installer.tmp' 1536640 14
    $keep=Add-Sample 'Local\Temp\readme.txt' 4096 51
    $recent=Add-Sample 'Local\Temp\recent.tmp' 20480 1
    $crash=Add-Sample 'Local\CrashDumps\demo.dmp' 354624 21
    $shaders=Add-Sample 'Local\D3DSCache\demo.bin' 3200000 5
    $oldDownload=Add-Sample 'Downloads\sample.zip' 4789120 45
    $freshDownload=Add-Sample 'Downloads\new.pdf' 541260 1
    [void](Add-Sample 'Downloads\active.crdownload' 10 40)
    [void](Add-Sample 'Downloads\folder\ignored.txt' 32 41)
    $platform=$a.GetType('Clicknwin.Platform',$true)
    $platform.GetField('UserStore',$stat).SetValue($null,$settings)
    if($platform.GetField('UserStore',$stat).GetValue($null) -ne $settings){throw 'Cannot isolate settings'}
    $app=[Windows.Application]::new()
    $lang=$a.GetType('Clicknwin.L',$true)
    $skin=$a.GetType('Clicknwin.Skin',$true)
    $skin.GetMethod('Apply',$stat).Invoke($null,$null)
    $bytes=$a.GetManifestResourceStream('theme.xaml')
    $app.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Load($bytes));$bytes.Dispose()
    $window=$shell.GetConstructors($inst)[0].Invoke($null)
    $window.ShowActivated=$false;$window.ShowInTaskbar=$false
    [Threading.SynchronizationContext]::SetSynchronizationContext([Windows.Threading.DispatcherSynchronizationContext]::new($window.Dispatcher))
    Set-Samples $true
    $window.Show();Pump
    if((Control 'cache-discovery').IsChecked -ne $false){throw 'Additional discovery must start disabled'}
    if((Read-Field 'inspection') -or (Control 'cache-clean').IsEnabled -or (Control 'report').IsEnabled){throw 'Unexpected action at startup'}
    Check-Review
    foreach($language in 'ru','en','de','fr','es','zh'){
        $lang.GetMethod('Select',$stat).Invoke($null,@($language))
        Set-Samples $true
        foreach($mode in 'light','dark'){
            $skin.GetMethod('SetMode',$stat).Invoke($null,@($mode))
            $shell.GetMethod('BuildTools',$inst).Invoke($window,$null)
            $window.Width=if($mode -eq 'light'){575}else{795}
            $window.Height=if($mode -eq 'light'){530}else{723}
            Render-Test
            Save-View $window.Content ($language+'-'+$mode)
            if(!(Control 'cache-all').IsEnabled -or (Control 'cache-clean').IsEnabled){throw 'Unsafe selection'}
            Click-Control 'cache-recommended'
            if((Control 'cache-discovery').IsChecked -ne $false){throw 'Recommended jumped into opt-in discovery'}
            if(!(Control 'cache-temp').IsChecked -or !(Control 'cache-shader').IsChecked -or (Control 'cache-downloads').IsChecked -or (Control 'cache-dumps').IsChecked){throw 'Preset scope'}
            $right=(Control 'cache-clean').TranslatePoint([Windows.Point]::new((Control 'cache-clean').ActualWidth,0),$window.Content).X
            if($right -gt $window.Content.ActualWidth-18){throw ('Toolbar overflow in '+$language)}
            if($mode -eq 'light'){Save-View $window.Content ($language+'-selected') 1.25}
            if($mode -eq 'dark' -and $language -eq 'en'){
                $window.Height=845;Pump
                Save-View $window.Content 'preview' 1.25
                $window.Height=723;Pump
            }
            Click-Control 'cache-reset'
            Click-Control 'cache-all'
            if(!(Control 'cache-temp').IsChecked -or (Control 'cache-dumps').IsChecked -or (Control 'cache-downloads').IsChecked){throw 'Master scope'}
            Click-Control 'cache-reset'
        }
    }
    'PASS six languages, narrow and default window, two themes, review canceled, manual categories protected'
    $lang.GetMethod('Select',$stat).Invoke($null,@('en'))
    $shell.GetMethod('BuildTools',$inst).Invoke($window,$null)
    # Remove personal entries before exercising cleanup. Refresh must remain in this fake profile.
    Set-Samples $false
    Render-Test
    Click-Control 'cache-temp'
    $selected=@(Read-Field 'caches' | Where-Object {$cache.GetProperty('Available',$inst).GetValue($_) -and (Control ('cache-'+(Field $_ 'Id'))).IsChecked -eq $true})
    if($selected.Count -ne 1 -or (Field $selected[0] 'Id') -ne 'temp'){throw 'Not an isolated selection'}
    $targets=$cache.GetField('Files',$inst).GetValue($selected[0])
    if($targets.Count -ne 1 -or $targets[0].Path -ne $ready -or !$ready.StartsWith($tree+'\')){throw 'Unreviewed target'}
    Click-Control 'cache-clean'
    for($i=0;(Read-Field 'busy') -and $i -lt 120;$i++){Pump 100}
    if((Read-Field 'busy') -or [IO.File]::Exists($ready) -or !(Control 'report').IsEnabled){throw 'Cleanup did not finish'}
    foreach($file in $files){if($file -ne $ready -and ![IO.File]::Exists($file)){throw 'Unexpected deletion'}}
    Save-View $window.Content 'result'
    Check-Report
    'PASS cleanup button removed only the reviewed temporary file, rechecked the fixture and produced a report'
    $window.Close()
}finally{
    if([IO.Path]::GetDirectoryName($tree) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($tree) -match '^clicknclean-ui-[a-f0-9]{32}$'){
        foreach($name in 'language.txt','theme.txt','clean-selection.txt'){$files.Add([IO.Path]::Combine($settings,$name))}
        foreach($file in $files){
            if($file.StartsWith($tree+'\',[StringComparison]::OrdinalIgnoreCase)){[IO.File]::Delete($file)}
        }
        foreach($dir in [IO.Directory]::GetDirectories($tree,'*','AllDirectories')|Sort-Object Length -Descending){
            if($dir.StartsWith($tree+'\',[StringComparison]::OrdinalIgnoreCase)){[IO.Directory]::Delete($dir)}
        }
        [IO.Directory]::Delete($tree)
    }
}
