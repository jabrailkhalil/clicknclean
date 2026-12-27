# Negative paths only. No Shell file operations, Windows update folders or registry writes.
param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference='Stop'
$a=[Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $Exe).ProviderPath)
$sf=[reflection.bindingflags]'Static,NonPublic'
$ins=[reflection.bindingflags]'Instance,NonPublic'
$cache=$a.GetType('Clicknwin.CacheSweep',$true)
$ct=[Threading.CancellationToken]::None
$cancelled=[Threading.CancellationToken]::new($true)
$root=[IO.Path]::Combine([IO.Path]::GetTempPath(),('clicknclean-check-'+[guid]::NewGuid().ToString('N')))
if([IO.Directory]::Exists($root)){throw 'Unexpected pre-existing fixture'}
$local=[IO.Path]::Combine($root,'Local')
$roaming=[IO.Path]::Combine($root,'Roaming')
$downloads=[IO.Path]::Combine($root,'Downloads')
$files=[Collections.Generic.List[string]]::new()
function Add-Fixture([string]$name){
    $path=[IO.Path]::GetFullPath([IO.Path]::Combine($root,$name))
    if(!$path.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Wrong root'}
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try{$files.Add($path);$stream.SetLength(7)}finally{$stream.Dispose()}
    [IO.File]::SetCreationTimeUtc($path,[datetime]::UtcNow.AddDays(-40))
    [IO.File]::SetLastWriteTimeUtc($path,[datetime]::UtcNow.AddDays(-40))
    return $path
}
function Reject([scriptblock]$action,[Type]$errorType){
    try{& $action}catch{
        if($errorType.IsInstanceOfType($_.Exception.GetBaseException())){return}
        throw
    }
    throw "Expected $errorType"
}
try{
    $argsTest=[string[]]@('--clean')
    if($a.EntryPoint.Invoke($null,(,$argsTest)) -ne 2){throw 'Command-line cleanup must be rejected'}
    $pref=$a.GetType('Clicknwin.Shell',$true).GetMethod('CachePreference',$sf)
    foreach($key in 'downloads','recycle','nvidia-extracted','DownLoads'){
        if($pref.Invoke($null,@($key))){throw ('Sensitive choice persisted for '+$key)}
    }
    if(!$pref.Invoke($null,@('shader'))){throw 'Ordinary choice did not persist'}
    $handlers=$a.GetType('Clicknwin.WindowsCleanup',$true).GetField('Names',$sf).GetValue($null)
    foreach($handler in $handlers){if($handler -match 'Recycle|Downloads|User Files'){throw 'Personal files in system cleanup'}}
    $available=$a.GetType('Clicknwin.WindowsCleanup',$true).GetMethod('WithProfile',$sf)
    foreach($mask in 0,-1,(1 -shl $handlers.Count)){
        Reject {$available.Invoke($null,@($null,[int]$mask,$null))} ([ArgumentException])
    }
    'PASS no unattended arguments, sensitive choices never persist, invalid system masks rejected'
    # Bit 0 = move a download, bit 1 = empty the bin, bit 2 = clear caches.
    # The cache + downloads path must never claim that the bin will be emptied.
    $caption=$a.GetType('Clicknwin.Shell',$true).GetMethod('PersonalAction',$sf)
    $setCode=$a.GetType('Clicknwin.L',$true).GetProperty('Code',$sf).GetSetMethod($true)
    $en=@('Clean up','Move to bin','Empty bin','Empty bin and move files',
        'Clean up','Clear caches and move files','Empty the bin and clear caches','Empty bin and move files')
    foreach($code in 'en','de','fr','es','zh','ru'){
        $setCode.Invoke($null,@($code))
        $labels=@{}
        foreach($bits in 0..7){
            $captionText=$caption.Invoke($null,@([bool]($bits -band 1),[bool]($bits -band 2),[bool]($bits -band 4)))
            if([string]::IsNullOrWhiteSpace($captionText) -or ($code -eq 'en' -and $captionText -cne $en[$bits]) -or
                ($code -ne 'en' -and $captionText -ceq $en[$bits])){throw "Incorrect caption in $code, combination $bits"}
            if($labels.ContainsKey($en[$bits]) -and $labels[$en[$bits]] -cne $captionText){throw "Inconsistent labels in $code"}
            $labels[$en[$bits]]=$captionText
        }
        if(@($labels.Values | Sort-Object -Unique).Count -ne 6){throw "Ambiguous review buttons in $code"}
    }
    'PASS all eight review button combinations in six languages'
    $safe=Add-Fixture 'Local\Temp\safe.tmp'
    $r=Add-Fixture 'Local\Temp\readonly.tmp'
    [IO.File]::SetAttributes($r,[IO.FileAttributes]::ReadOnly)
    $d=Add-Fixture 'Downloads\document.pdf'
    foreach($name in 'Downloads\sub\other.pdf','Downloads\active.part','Downloads\sample.zip','Downloads\sample.zip.aria2','Downloads\.config','Downloads\~temp.docx'){
        [void](Add-Fixture $name)
    }
    $personal=$cache.GetMethod('ScanDownloads',$sf).Invoke($null,@($downloads,$ct))
    $entries=$cache.GetField('Files',$ins)
    $review=$entries.GetValue($personal)
    if($review.Count -ne 1 -or $review[0].Path -ne $d){throw 'Downloads filters'}
    $execute=$cache.GetMethod('Execute',$ins)
    Reject {$execute.Invoke($personal,@($ct,$null))} ([InvalidOperationException])
    $scan=$cache.GetMethod('Inspect',$sf)
    Reject {$scan.Invoke($null,@($local,$roaming,$cancelled))} ([OperationCanceledException])
    $rows=$scan.Invoke($null,@($local,$roaming,$ct))
    $candidate=$rows|Where-Object {$cache.GetField('Id',$ins).GetValue($_) -eq 'temp'}
    if($entries.GetValue($candidate).Count -ne 1 -or $entries.GetValue($candidate)[0].Path -ne $safe){throw 'Read-only or unrelated file selected'}
    Reject {$execute.Invoke($candidate,@($cancelled,$null))} ([OperationCanceledException])
    $locked=[IO.File]::Open($safe,'Open','Read','None')
    try{
        $result=$execute.Invoke($candidate,@($ct,$null))
        if($result.GetType().GetField('Locked',$ins).GetValue($result) -ne 1 -or $result.GetType().GetProperty('Done',$ins).GetValue($result)){throw 'Post-scan lock was not reported'}
    }finally{$locked.Dispose()}
    foreach($entry in $files){if(![IO.File]::Exists($entry)){throw 'Unexpected removal'}}
    'PASS cancellation, late lock, read-only files, protected and incomplete downloads, no personal file bypass'
}finally{
    if([IO.Path]::GetDirectoryName($root) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($root) -match '^clicknclean-check-[a-f0-9]{32}$'){
        foreach($file in $files){
            if($file.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase) -and [IO.File]::Exists($file)){
                [IO.File]::SetAttributes($file,[IO.FileAttributes]::Normal)
                [IO.File]::Delete($file)
            }
        }
        foreach($dir in [IO.Directory]::GetDirectories($root,'*','AllDirectories')|Sort-Object Length -Descending){
            if($dir.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)){[IO.Directory]::Delete($dir)}
        }
        [IO.Directory]::Delete($root)
    }
}
