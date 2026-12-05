param([string]$V8Path=$env:TRADE_FLOW_V8,[Parameter(Mandatory)][string]$InfoBasePath,[string]$LogFile,[int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
if(-not $V8Path){throw 'Pass -V8Path or set TRADE_FLOW_V8 to the ordinary 8.3.27 platform.'}
$exe=if((Split-Path $V8Path -Leaf) -eq '1cv8.exe'){$V8Path}else{Join-Path $V8Path '1cv8.exe'}
if(-not (Test-Path -LiteralPath $exe)){throw '1cv8.exe not found.'}
if((Get-Item -LiteralPath $exe).VersionInfo.FileVersion -notlike '8.3.27.*'){throw 'This project targets the ordinary 8.3.27 platform.'}
$baseFull=(Resolve-Path -LiteralPath $InfoBasePath).Path
if(-not $LogFile){$LogFile=Join-Path (Split-Path $PSScriptRoot -Parent) 'build\logs\check.txt'}
$logFull=[IO.Path]::GetFullPath($LogFile)
New-Item -ItemType Directory -Path (Split-Path $logFull -Parent) -Force | Out-Null
$process=Start-Process -FilePath $exe -ArgumentList @('DESIGNER','/F',('"'+$baseFull+'"'),'/CheckConfig','-Server','-ThinClient','-ExternalConnection','/DisableStartupDialogs','/DisableStartupMessages','/Out',('"'+$logFull+'"')) -WindowStyle Hidden -PassThru
if(-not $process.WaitForExit($TimeoutSeconds*1000)){Stop-Process -Id $process.Id;throw 'Configuration check timed out.'}
$process.Refresh()
$text=if(Test-Path -LiteralPath $logFull){Get-Content -LiteralPath $logFull -Raw -Encoding utf8}else{''}
Write-Output $text
if($process.ExitCode -ne 0){throw "Configuration check failed with code $($process.ExitCode)."}
if($text -notmatch 'Ошибок не обнаружено|No errors found'){throw 'Platform did not confirm a clean configuration check; inspect the log.'}
Write-Output 'CheckConfig passed (server, thin client, external connection).'
