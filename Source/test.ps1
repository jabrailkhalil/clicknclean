[CmdletBinding()]
param([string]$Destination,[switch]$SkipUI,[switch]$UseExistingBuild)
$ErrorActionPreference='Stop'
if(!$Destination){$Destination=Join-Path (Split-Path $PSScriptRoot -Parent) 'bin'}
$pwsh51=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
$here=(Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath
if(!$UseExistingBuild){& (Join-Path $here 'build.ps1') -Destination $Destination}
$exe=(Resolve-Path -LiteralPath (Join-Path $Destination 'clicknclean.exe')).ProviderPath
foreach($suite in 'Cleaner','SmartCache','Nvidia','ProtectedPaths','Safety','UI'){
    if($SkipUI -and $suite -eq 'UI'){continue}
    $opts=@('-NoProfile','-NonInteractive','-STA','-File',(Join-Path $here "Checks\$suite.ps1"),'-Exe',$exe)
    if($suite -eq 'UI'){$opts+=@('-Images',(Join-Path ([IO.Path]::GetDirectoryName($exe)) 'test-images'))}
    & $pwsh51 @opts
    if($LASTEXITCODE){throw "Check failed in $suite.ps1"}
}
Write-Output 'All requested checks passed.'
