[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$From,[switch]$Check)
# Import source files only. No build, download, or executable is read from the other project.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$origin=(Resolve-Path -LiteralPath $From).ProviderPath
if(!(Test-Path -LiteralPath (Join-Path $origin 'CleanerPage.cs'))){throw "Use the Source directory of a Click’n’Win checkout."}
if($PSVersionTable.PSEdition -eq 'Core'){
    $argsCheck=if($Check){'-Check'}
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -File $PSCommandPath -From $origin $argsCheck
    if($LASTEXITCODE){throw 'Source synchronization failed.'}
    return
}
$dest=Join-Path $PSScriptRoot 'Shared'
if(!$Check){[void][IO.Directory]::CreateDirectory($dest)}
$utf=[Text.UTF8Encoding]::new($false,$true)
$inputMap=@{}
$files=[ordered]@{}
function Read-Source([string]$name){
    if(!$inputMap.ContainsKey($name)){
        $inputMap[$name]=[IO.File]::ReadAllText((Join-Path $origin $name),$utf).Replace("$([char]13)",'')
    }
    return $inputMap[$name]
}
function Part([string]$name,[string]$start,[string]$until=''){
    $value=Read-Source $name
    $i=if($start){$value.IndexOf($start,[StringComparison]::Ordinal)}else{0}
    $j=if($until){$value.IndexOf($until,[StringComparison]::Ordinal)}else{$value.Length}
    if($i -lt 0 -or $j -le $i){throw "Check boundaries of $name ($start / $until)"}
    return $value.Substring($i,$j-$i)
}
function Replace-Once([string]$value,[string]$old,[string]$new){
    if($value.IndexOf($old,[StringComparison]::Ordinal) -lt 0 -or $value.IndexOf($old,[StringComparison]::Ordinal) -ne $value.LastIndexOf($old,[StringComparison]::Ordinal)){
        throw "Expected one match. Check upstream changes near $old"
    }
    return $value.Replace($old,$new)
}
function Source-File([string]$name,[string]$text){
    $files[$name]=[regex]::Replace($text.TrimEnd(),'[ \t]+(?=\n)','')+[char]10
}
# The executable has no project reference or dependency on Click’n’Win.
foreach($name in 'CacheSweep.cs','CacheExclusions.cs','ExtraCaches.cs','SmartCache.cs','CleanupFile.cs','PersonalCleanup.cs','BinSnapshot.cs','NvidiaCleanup.cs','NvidiaVerification.cs','RuntimeInstaller.cs','Choices.cs','WindowsCleanup.cs','MemoryPage.cs','Language.cs','WindowFrame.cs'){
    Source-File $name (Read-Source $name)
}
$endClass="    }$([char]10)}"
# Keep the bounded cache reader selection without importing the disk explorer.
Source-File 'SpaceReaders.cs' ((Part 'SpaceNative.cs' '' '        sealed class DirectoryBuffer')+$endClass)
Source-File 'Scan.cs' ((Part 'Utilities.cs' '' '    internal class PowerPlan')+
    (Part 'Utilities.cs' '    internal static class LockOwners' '        internal static List<Tuple<string,int,long>> Windows(')+
    (Part 'Utilities.cs' '        static Info[] Owners(' '    internal static class ContextMenu')+'}')
Source-File 'MemoryInfo.cs' ((Part 'ComputerDetails.cs' '' '        [DllImport("kernel32.dll")]static extern ulong GetTickCount64')+
    (Part 'ComputerDetails.cs' '        internal static long AvailableBytes' '        internal static ComputerDetails Collect')+$endClass)
Source-File 'TrayBin.cs' ("using System;$([char]10)using System.Runtime.InteropServices;$([char]10)namespace Clicknwin {$([char]10)    internal static class TrayBin {$([char]10)"+
    (Part 'TrayBin.cs' '        [StructLayout' '        [DllImport("user32.dll"')+
    (Part 'TrayBin.cs' '        internal static bool ReadSize' '        internal static bool Active')+$endClass)
Source-File 'Overview.cs' ((Part 'Overview.cs' '' '        static void Metric')+(Part 'Overview.cs' '        static void CacheDetails'))
Source-File 'CleanupReview.cs' ((Read-Source 'CleanupReview.cs').Replace("Click’n’Win","Click’n’Clean"))
# Retain the detail dialogs and cancelable jobs. Omit links into other tools, such as drive compression.
$page=Read-Source 'CleanerPage.cs'
$page=Replace-Once $page '&&page=="clean";' ';'
$page=Replace-Once $page 'if(page=="clean"&&inspectionError==null)' 'if(inspectionError==null)'
$page=Replace-Once $page 'availableUpdates=null;caches=null;installed=null;startups=null;driverEntries=null;pc=null;packageNames=null;' 'caches=null;'
$page=Replace-Once $page 'page=="clean"?ActivityArt.Create(true):page=="drivers"?ActivityArt.Search():page=="tray"?ActivityArt.Updates():ActivityArt.Create(false)' 'ActivityArt.Cleaning()'
$page=Replace-Once $page 'ActivityArt.Create(true)' 'ActivityArt.Cleaning()'
$page=Replace-Once $page (Part 'CleanerPage.cs' '            FoldActions("c-system"' '        void MemoryButton()') ("        }"+[char]10)
$page=Replace-Once $page '                var chosen=new HashSet<TempFile>();' ('                if(selected.Any(c=>c.AdminScan!=null||c.Nvidia!=null)&&!ReadyForSystemCleanup())return;'+[char]10+'                var chosen=new HashSet<TempFile>();')
Source-File 'CleanerPage.cs' $page
$native=Replace-Once $files['WindowsCleanup.cs'] '                int[] available=WindowsCleanup.Available();' ('                if(!ReadyForSystemCleanup())return;'+[char]10+'                int[] available=WindowsCleanup.Available();')
$native=Replace-Once $native 'V.Text("Выбираются отдельно",14' 'V.Text(L.T("Выбираются отдельно"),14'
Source-File 'WindowsCleanup.cs' $native
Source-File 'Sections.cs' ('using System.Threading;'+[char]10+(Part 'Sections.cs' '' '        readonly Dictionary<string,bool> pending')+
    (Part 'Sections.cs' '        void Fold(' '        void FoldActions(')+
    (Part 'Sections.cs' '        static Button Preset' '        static readonly string[] RecommendedOptions')+
    (Part 'Actions.cs' '        static Task<T> Sta<T>' '        void EnableControls(')+
    (Part 'Actions.cs' '        static CheckBox Choice' '        void ChangeTheme')+$endClass)
$skin=Read-Source 'Skin.cs'
$skin=Replace-Once $skin 'if(Platform.Portable)try{' 'try{'
$skin=Replace-Once $skin 'return Registry.GetValue(@"HKEY_CURRENT_USER\Software\clicknwin","Theme","system") as string??"system";' 'return "system";'
$skin=Replace-Once $skin 'if(Platform.Portable)Platform.AtomicWrite' 'Platform.AtomicWrite'
$skin=Replace-Once $skin '            else Registry.SetValue(@"HKEY_CURRENT_USER\Software\clicknwin","Theme",next);' ''
Source-File 'Skin.cs' $skin
Source-File 'Theme.xaml' ((Part 'Theme.xaml' '' '  <Style x:Key="TrayPopup"')+
    (Part 'Theme.xaml' '  <Style TargetType="ToolTip"' '  <Style TargetType="RadioButton"')+
    (Part 'Theme.xaml' '  <Style x:Key="SlideThumb"'))
Source-File 'Views.cs' ((Part 'Views.cs' '' '        static readonly Dictionary<string,BitmapSource> Photos')+
    (Part 'Views.cs' '        internal static Brush B(' '        internal static Image Img(')+
    (Part 'Views.cs' '        internal static void Name(').Replace('            Brand.Attach(this);',''))
Source-File 'ActivityArt.cs' ((Part 'ActivityArt.cs' '' '        static readonly Lazy<BitmapSource[]> click=')+
    '        static readonly Lazy<BitmapSource[]> raf=Frames("bubu");'+[char]10+
    '        internal static FrameworkElement Cleaning(){return Play(raf.Value,new[]{280,110,110,140,140,320});}'+[char]10+
    (Part 'ActivityArt.cs' '        static Lazy<BitmapSource[]> Frames('))
# Platform adapter contains only the generic helper methods used by the cleaner.
Source-File 'PlatformHelpers.cs' ((Part 'Platform.cs' '' '    internal static class Platform')+
    '    internal static partial class Platform {'+[char]10+
    (Part 'Platform.cs' '        internal static string SystemExe(' '        internal static void Notify(')+
    (Part 'Platform.cs' '        internal static int Dword(' '        internal static void SetDword(')+
    '        [DllImport("shell32.dll")]private static extern int SHGetKnownFolderPath(ref Guid r,uint flags,IntPtr token,out IntPtr path);'+[char]10+$endClass)

# Carry over only translations used by this application. Keep standalone labels separate.
Add-Type -AssemblyName System.Web.Extensions
$serializer=[Web.Script.Serialization.JavaScriptSerializer]::new()
$serializer.MaxJsonLength=8000000
$pool=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$all=@($files.Values)+@(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.cs' | ForEach-Object {[IO.File]::ReadAllText($_.FullName,$utf)})
foreach($src in $all){
    foreach($match in [regex]::Matches($src,'(?<!@)"((?:\\.|[^"\\\r\n])*)"')){
        try{[void]$pool.Add(([regex]::Unescape($match.Groups[1].Value)).Trim())}catch [ArgumentException]{}
    }
}
foreach($name in 'messages.json','europe.json'){
    $data=$serializer.DeserializeObject((Read-Source $name))
    $picked=[Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($k in $data.Keys){
        if($pool.Contains($k)){
            $picked[$k]=$data[$k]
            if($name -eq 'messages.json'){[void]$pool.Add($data[$k][0].Trim())}
        }
    }
    $extra=Join-Path $PSScriptRoot $name
    if(Test-Path -LiteralPath $extra){
        $local=$serializer.DeserializeObject([IO.File]::ReadAllText($extra,$utf))
        foreach($k in $local.Keys){$picked[$k]=$local[$k]}
    }
    $lines=foreach($k in $picked.Keys){'  '+$serializer.Serialize($k)+': '+$serializer.Serialize($picked[$k])}
    Source-File $name ('{'+[char]10+($lines -join (','+[char]10))+[char]10+'}')
}
$tests=@('Cleaner.ps1','SmartCache.ps1','BinSnapshot.ps1','Nvidia.ps1','ProtectedPaths.ps1')
foreach($name in $tests){
    $relative='Checks\'+$name
    Source-File $relative (Read-Source $relative)
}
foreach($name in $files.Keys){
    $test=$name.StartsWith('Checks\',[StringComparison]::Ordinal)
    $path=if($test){Join-Path $PSScriptRoot $name}else{Join-Path $dest $name}
    if($Check){
        if(!(Test-Path -LiteralPath $path) -or [IO.File]::ReadAllText($path,$utf).Replace("$([char]13)",'') -cne $files[$name]){throw "Drift detected in $name"}
    }else{
        $encoding=if($test -and $files[$name] -match '[^\x00-\x7f]'){[Text.UTF8Encoding]::new($true)}else{$utf}
        [IO.File]::WriteAllText($path,$files[$name],$encoding)
    }
}
$source=Join-Path $origin 'Assets\Companions\bubu.png'
$target=Join-Path $dest 'bubu.png'
if(!$Check){Copy-Item -LiteralPath $source -Destination $target -Force}
if((Get-FileHash -LiteralPath $source).Hash -ne (Get-FileHash -LiteralPath $target).Hash){throw 'Companion artwork changed'}
Write-Output ("Verified {0} shared source files and the companion artwork." -f $files.Count)
