[CmdletBinding()]
param([string]$Destination)
$ErrorActionPreference='Stop'
if(!$Destination){$Destination=Join-Path (Split-Path $PSScriptRoot -Parent) 'bin'}
$framework=Join-Path ([Environment]::GetFolderPath('Windows')) 'Microsoft.NET\Framework64\v4.0.30319'
$compiler=Join-Path $framework 'csc.exe'
if(!(Test-Path -LiteralPath $compiler)){throw 'Windows x64 and .NET Framework 4.8 are required.'}
$bin=[IO.Directory]::CreateDirectory($Destination).FullName
$output=Join-Path $bin 'clicknclean.exe'
$src=Join-Path $PSScriptRoot 'Shared'
# Package the author's first Raf cell as the app icon. No icon tool or binary dependency.
function Write-BrandIcon([string]$path){
    Add-Type -AssemblyName System.Drawing
    $strip=[Drawing.Image]::FromFile((Join-Path $src 'bubu.png'))
    try{
        if($strip.Width -ne 1152 -or $strip.Height -ne 208){throw 'Unexpected companion sprite dimensions.'}
        $sizes=@(16,20,24,32,40,48,64,96,128,256)
        $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        $ico=[IO.BinaryWriter]::new($stream)
        try{
            $ico.Write([uint16]0);$ico.Write([uint16]1);$ico.Write([uint16]$sizes.Length)
            $offset=6+16*$sizes.Length
            $images=foreach($n in $sizes){
                $bmp=[Drawing.Bitmap]::new($n,$n)
                $g=[Drawing.Graphics]::FromImage($bmp)
                $buf=[IO.MemoryStream]::new()
                try{
                    $g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $g.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                    $pad=[int][Math]::Round($n*12/156)
                    $g.DrawImage($strip,[Drawing.Rectangle]::new(0,$pad,$n,($n-2*$pad)),[Drawing.Rectangle]::new(18,74,156,132),[Drawing.GraphicsUnit]::Pixel)
                    $bmp.Save($buf,[Drawing.Imaging.ImageFormat]::Png)
                    $ico.Write([byte]($n%256));$ico.Write([byte]($n%256));$ico.Write([uint16]0)
                    $ico.Write([uint16]1);$ico.Write([uint16]32)
                    $ico.Write([uint32]$buf.Length);$ico.Write([uint32]$offset);$offset+=$buf.Length
                    ,$buf.ToArray()
                }finally{$g.Dispose();$bmp.Dispose();$buf.Dispose()}
            }
            foreach($data in $images){$ico.Write([byte[]]$data)}
        }finally{$ico.Dispose()}
    }finally{$strip.Dispose()}
}
$icon=Join-Path $bin ([Guid]::NewGuid().ToString('N')+'.ico')
try{
    Write-BrandIcon $icon
    $options=@('/nologo','/target:winexe','/platform:x64','/optimize+','/warn:4','/warnaserror+','/codepage:65001',"/out:$output",
        "/win32manifest:$PSScriptRoot\app.manifest","/win32icon:$icon","/resource:$src\Theme.xaml,theme.xaml",
        "/resource:$src\messages.json,messages.json","/resource:$src\europe.json,europe.json","/resource:$src\bubu.png,pet-bubu.png")
    foreach($reference in 'System','System.Core','System.Xml','System.Management','System.Web.Extensions','System.Xaml','WPF\WindowsBase','WPF\PresentationFramework','WPF\PresentationCore'){
        $options+='/reference:'+(Join-Path $framework ($reference+'.dll'))
    }
    foreach($dir in $PSScriptRoot,$src){
        foreach($file in Get-ChildItem -LiteralPath $dir -Filter '*.cs' -File | Sort-Object Name){$options+=$file.FullName}
    }
    & $compiler @options
    if($LASTEXITCODE){throw 'Clicknclean build failed.'}
    Get-Item -LiteralPath $output | Select-Object FullName,Length
}finally{if([IO.File]::Exists($icon)){[IO.File]::Delete($icon)}}
