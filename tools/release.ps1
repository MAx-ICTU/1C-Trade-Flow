[CmdletBinding()]
param(
    [string]$V8Path=$env:TRADE_FLOW_V8,
    [Parameter(Mandatory)][string]$TestRunDirectory,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$projectRoot=Split-Path $PSScriptRoot -Parent
$run=(Resolve-Path -LiteralPath $TestRunDirectory).Path
$summary=Get-Content -LiteralPath (Join-Path $run 'summary.json') -Raw -Encoding utf8 | ConvertFrom-Json
if($summary.schema -ne 'trade-flow-orchestration-v1' -or -not $summary.complete -or $summary.failedStages -ne 0 -or $summary.failedAssertions -ne 0){throw 'A complete passing platform test run is required.'}
if(-not $V8Path){throw 'Pass -V8Path or set TRADE_FLOW_V8.'}
$exe=if((Split-Path $V8Path -Leaf) -ieq '1cv8.exe'){$V8Path}else{Join-Path $V8Path '1cv8.exe'}
if((Get-Item -LiteralPath $exe).VersionInfo.FileVersion -notlike '8.3.27.*'){throw 'Ordinary 1C 8.3.27 is required.'}
$destination=[IO.Path]::GetFullPath($OutputDirectory)
if(Test-Path -LiteralPath $destination){throw 'OutputDirectory must be new; no release or database is overwritten.'}
$snapshot=Join-Path $run 'demo-before-suite.dt'
if((Get-FileHash -LiteralPath $snapshot -Algorithm SHA256).Hash -ne $summary.snapshotSha256){throw 'The verified demo snapshot has changed.'}
$binary=Join-Path $run 'ПроверкиТорговогоКонтура.epf'
if((Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash -ne $summary.epfBinarySha256){throw 'The tested processor binary has changed.'}
$fingerprintPath=Join-Path $run 'source-fingerprint.json'
if(-not (Test-Path -LiteralPath $fingerprintPath)){throw 'Test run must include a source fingerprint.'}
$fingerprint=Get-Content -LiteralPath $fingerprintPath -Raw -Encoding utf8 | ConvertFrom-Json
$currentCount=0
foreach($folder in @('src','tests','tools')){$currentCount+=@(Get-ChildItem -LiteralPath (Join-Path $projectRoot $folder) -File -Recurse).Count}
if($currentCount -ne @($fingerprint.files).Count){throw 'Source file set changed after testing.'}
foreach($entry in $fingerprint.files){
    $path=Join-Path $projectRoot $entry.path
    if(-not (Test-Path -LiteralPath $path) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry.sha256){throw ('Source changed after testing: '+$entry.path)}
}
New-Item -ItemType Directory -Path $destination | Out-Null
$protocols=Join-Path $destination 'protocols'
New-Item -ItemType Directory -Path $protocols | Out-Null
$restore=Join-Path $projectRoot ('build\release-restore-'+[guid]::NewGuid().ToString('N'))
$vendor=Join-Path $PSScriptRoot 'vendor\cc-1c-skills'
function Invoke-Profile([string]$Skill,[hashtable]$Parameters){
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $vendor ($Skill+'\scripts\'+$Skill+'.ps1')) @Parameters *> (Join-Path $protocols ($Skill+'.txt'))
    if($LASTEXITCODE -ne 0){throw ($Skill+' failed; inspect the local release protocol.')}
}
function Verify-Protocol([string]$Name,[string]$Method){
    $path=Join-Path $protocols ($Name+'.json')
    $arguments=Join-Path $protocols ($Name+'.arguments.json')
    ConvertTo-Json -InputObject @($path) | Set-Content -LiteralPath $arguments -Encoding utf8
    $returned=Join-Path $protocols ($Name+'.return.txt')
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'invoke-com.ps1') -InfoBasePath $restore -ProcessorPath $binary -Method $Method -ArgumentsFile $arguments -OutputFile $returned *> (Join-Path $protocols ($Name+'.txt'))
    if($LASTEXITCODE -ne 0){throw ($Name+' COM process failed.')}
    $report=Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json
    $checks=@($report.checks)
    if($report.schema -ne 'trade-flow-tests-v1' -or $checks.Count -eq 0 -or $report.total -ne $checks.Count -or $report.failed -ne 0 -or @($checks | Where-Object status -ne PASS).Count -ne 0 -or [IO.File]::ReadAllText($returned).Trim() -ne '0'){throw ($Name+' assertions failed.')}
}
$dt=Join-Path $destination 'TradeFlow-demo.dt'
Copy-Item -LiteralPath $snapshot -Destination $dt
# A unique, nonexistent target is restored from the exact DT included in this release.
if(Test-Path -LiteralPath $restore){throw 'Restore target unexpectedly exists.'}
Invoke-Profile 'db-create' @{V8Path=$exe;InfoBasePath=$restore;UseTemplate=$dt}
& (Join-Path $PSScriptRoot 'check.ps1') -V8Path $exe -InfoBasePath $restore -LogFile (Join-Path $protocols 'check.txt') *> (Join-Path $protocols 'check-wrapper.txt')
Verify-Protocol 'restored-demo' 'ПроверитьДемо'
Verify-Protocol 'restored-reports' 'ПроверитьОтчетыИПечать'
$nativeDump=Join-Path $run 'release-native-xml'
if(Test-Path -LiteralPath $nativeDump){throw 'Native dump directory unexpectedly exists.'}
Invoke-Profile 'db-dump-xml' @{V8Path=$exe;InfoBasePath=$restore;ConfigDir=$nativeDump;Mode='Full'}
& (Join-Path $PSScriptRoot 'check-roundtrip.ps1') -SourceDirectory (Join-Path $projectRoot 'src') -DumpDirectory $nativeDump -OutputFile (Join-Path $protocols 'native-roundtrip.json') *> (Join-Path $protocols 'native-roundtrip.txt')
$cf=Join-Path $destination 'TradeFlow.cf'
Invoke-Profile 'db-dump-cf' @{V8Path=$exe;InfoBasePath=$restore;OutputFile=$cf}
if(-not (Test-Path -LiteralPath $cf) -or (Get-Item -LiteralPath $cf).Length -eq 0){throw 'CF postcondition failed.'}
Copy-Item -LiteralPath (Join-Path $run 'summary.json') -Destination (Join-Path $protocols 'test-summary.json')
Copy-Item -LiteralPath $fingerprintPath -Destination (Join-Path $protocols 'source-fingerprint.json')
foreach($file in Get-ChildItem -LiteralPath $protocols -File){
    $content=[string](Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8)
    $content=$content.Replace($projectRoot,'<project>').Replace($projectRoot.Replace('\','\\'),'<project>')
    $content=$content.Replace($env:USERPROFILE,'<user>').Replace($env:USERPROFILE.Replace('\','\\'),'<user>')
    [IO.File]::WriteAllText($file.FullName,$content,(New-Object Text.UTF8Encoding($false)))
}
$manifest=[ordered]@{
    schema='trade-flow-release-v1';createdUtc=[DateTime]::UtcNow.ToString('o')
    platformVersion=(Get-Item -LiteralPath $exe).VersionInfo.FileVersion
    restoredExactDt=$true;demoVerified=$true;reportsVerified=$true;nativeRoundtripVerified=$true
    snapshotSha256=$summary.snapshotSha256;epfBinarySha256=$summary.epfBinarySha256
    assertions=$summary.assertions;failedAssertions=$summary.failedAssertions
    artifacts=@(@{file='TradeFlow.cf';sha256=(Get-FileHash $cf -Algorithm SHA256).Hash},@{file='TradeFlow-demo.dt';sha256=(Get-FileHash $dt -Algorithm SHA256).Hash})
    visualReview='PENDING';normativeReview='See docs/sources.md and evidence/normative-review.md'
}
$manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $destination 'manifest.json') -Encoding utf8
# Local-only diagnostic pointer, outside the distributable directory.
@{restoreBase=$restore;release=$destination} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $run 'release-local.json') -Encoding utf8
Write-Output ('Verified binary release: '+$destination)
Write-Output ('Fresh restored base for final visual inspection: '+$restore)
