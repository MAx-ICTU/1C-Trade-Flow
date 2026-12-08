param([string]$V8Path=$env:TRADE_FLOW_V8,[string]$InfoBasePath,[switch]$UpdateExisting,[string]$SourceDirectory,[string]$LogDirectory)
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
if(-not $V8Path){throw 'Pass -V8Path or set TRADE_FLOW_V8; platform auto-selection is intentionally disabled.'}
$exe=if((Split-Path $V8Path -Leaf) -eq '1cv8.exe'){$V8Path}else{Join-Path $V8Path '1cv8.exe'}
if(-not (Test-Path -LiteralPath $exe) -or (Get-Item -LiteralPath $exe).VersionInfo.FileVersion -notlike '8.3.27.*'){throw 'Ordinary 1C 8.3.27 with Designer is required.'}
if(-not $InfoBasePath){$InfoBasePath=Join-Path $projectRoot 'build\dev-db'}
$baseFull=[IO.Path]::GetFullPath($InfoBasePath)
if(-not $SourceDirectory){$SourceDirectory=Join-Path $projectRoot 'src'}
$sourceFull=(Resolve-Path -LiteralPath $SourceDirectory).Path
$vendor=Join-Path $PSScriptRoot 'vendor\cc-1c-skills'
$logs=if($LogDirectory){[IO.Path]::GetFullPath($LogDirectory)}else{Join-Path $projectRoot 'build\logs'}
New-Item -ItemType Directory -Path $logs -Force | Out-Null
function Invoke-PlatformSkill([string]$Skill,[object[]]$Parameters,[string]$LogName) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $vendor ($Skill+'\scripts\'+$Skill+'.ps1')) @Parameters *> (Join-Path $logs $LogName)
    $code=$LASTEXITCODE
    Get-Content -LiteralPath (Join-Path $logs $LogName) -Encoding utf8 | Write-Output
    if($code -ne 0){throw "$Skill failed with $code; see $LogName."}
}
$exists=Test-Path -LiteralPath (Join-Path $baseFull '1Cv8.1CD')
if($exists -and -not $UpdateExisting){throw 'Refusing to replace an existing database; choose a NEW directory or explicitly pass -UpdateExisting for your development database.'}
if(-not $exists) {
    if((Test-Path -LiteralPath $baseFull) -and @(Get-ChildItem -LiteralPath $baseFull -Force).Count -gt 0){throw 'Target directory is not empty.'}
    Invoke-PlatformSkill 'db-create' @('-V8Path',$V8Path,'-InfoBasePath',$baseFull) 'create.txt'
}
if(-not (Test-Path -LiteralPath (Join-Path $baseFull '1Cv8.1CD'))){throw 'Database postcondition failed.'}
Invoke-PlatformSkill 'db-load-xml' @('-V8Path',$V8Path,'-InfoBasePath',$baseFull,'-ConfigDir',$sourceFull,'-Mode','Full') 'load.txt'
Invoke-PlatformSkill 'db-update' @('-V8Path',$V8Path,'-InfoBasePath',$baseFull) 'update.txt'
& (Join-Path $PSScriptRoot 'check.ps1') -V8Path $V8Path -InfoBasePath $baseFull -LogFile (Join-Path $logs 'check.txt')
if(-not $?){throw 'Configuration check did not pass.'}
Write-Output 'Build and platform configuration check passed.'
