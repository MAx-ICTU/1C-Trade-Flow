[CmdletBinding()]
param([Parameter(Mandatory)][string]$ReleaseDirectory)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$root=Split-Path $PSScriptRoot -Parent
$release=(Resolve-Path -LiteralPath $ReleaseDirectory).Path
$manifestPath=Join-Path $release 'manifest.json'
$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding utf8 | ConvertFrom-Json
if($manifest.schema -ne 'trade-flow-release-v1' -or -not $manifest.restoredExactDt -or -not $manifest.demoVerified -or -not $manifest.reportsVerified){throw 'Verified release manifest required.'}
Push-Location $root
try {
    $dirty=& git status --porcelain
    if($LASTEXITCODE -ne 0 -or $dirty){throw 'Commit the reviewed source and documentation before packaging.'}
    $commit=(& git rev-parse HEAD).Trim()
    if($LASTEXITCODE -ne 0){throw 'Cannot determine source commit.'}
    $archive=Join-Path $release 'TradeFlow-source.zip'
    if(Test-Path -LiteralPath $archive){throw 'Source archive already exists; no artifact is overwritten.'}
    & git archive --format=zip --prefix=TradeFlow/ ('--output='+$archive) $commit
    if($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $archive)){throw 'Source archive failed.'}
    $manifest | Add-Member -NotePropertyName sourceCommit -NotePropertyValue $commit -Force
    $manifest.artifacts=@($manifest.artifacts)+@([pscustomobject]@{file='TradeFlow-source.zip';sha256=(Get-FileHash $archive -Algorithm SHA256).Hash})
    $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -Encoding utf8
    $lines=Get-ChildItem -LiteralPath $release -File -Recurse | Where-Object Name -ne 'SHA256SUMS' | Sort-Object FullName | ForEach-Object {
        (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()+'  '+$_.FullName.Substring($release.Length+1).Replace('\','/')
    }
    [IO.File]::WriteAllLines((Join-Path $release 'SHA256SUMS'),[string[]]$lines,(New-Object Text.UTF8Encoding($false)))
    Write-Output ('Source archive and SHA256SUMS created for '+$commit)
} finally {Pop-Location}
