param([Parameter(Mandatory)][string]$SourceDirectory,[Parameter(Mandatory)][string]$DumpDirectory,[Parameter(Mandatory)][string]$OutputFile)
$ErrorActionPreference='Stop'
$source=(Resolve-Path -LiteralPath $SourceDirectory).Path
$dump=(Resolve-Path -LiteralPath $DumpDirectory).Path
$checks=New-Object 'System.Collections.Generic.List[object]'
foreach($file in Get-ChildItem -LiteralPath $source -Filter '*.xml' -Recurse){
    [xml]$original=Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8
    if($original.DocumentElement.LocalName -ne 'MetaDataObject'){continue}
    $relative=$file.FullName.Substring($source.Length+1)
    $restored=Join-Path $dump $relative
    $ok=Test-Path -LiteralPath $restored
    if($ok){
        [xml]$native=Get-Content -LiteralPath $restored -Raw -Encoding utf8
        $before=$original.DocumentElement.SelectSingleNode('*[@uuid]')
        $after=$native.DocumentElement.SelectSingleNode('*[@uuid]')
        $ok=$before -and $after -and $before.GetAttribute('uuid') -eq $after.GetAttribute('uuid')
    }
    $checks.Add([pscustomobject]@{path=$relative.Replace('\','/');check='metadata-identity';passed=[bool]$ok})
}
foreach($file in Get-ChildItem -LiteralPath $source -Filter '*.bsl' -Recurse){
    $before=[IO.File]::ReadAllText($file.FullName).TrimStart([char]0xfeff).Replace("`r`n","`n").TrimEnd()
    if(-not $before){continue}
    $relative=$file.FullName.Substring($source.Length+1)
    $restored=Join-Path $dump $relative
    $ok=Test-Path -LiteralPath $restored
    if($ok){$after=[IO.File]::ReadAllText($restored).TrimStart([char]0xfeff).Replace("`r`n","`n").TrimEnd();$ok=$before -ceq $after}
    $checks.Add([pscustomobject]@{path=$relative.Replace('\','/');check='module-content';passed=[bool]$ok})
}
foreach($folder in @('Reports','CommonTemplates')){
    foreach($file in Get-ChildItem -LiteralPath (Join-Path $source $folder) -Filter 'Template.xml' -Recurse){
        $relative=$file.FullName.Substring($source.Length+1)
        $restored=Join-Path $dump $relative
        $ok=(Test-Path -LiteralPath $restored) -and (Get-Item -LiteralPath $restored).Length -gt 0
        $checks.Add([pscustomobject]@{path=$relative.Replace('\','/');check='template-present';passed=[bool]$ok})
    }
}
$failed=@($checks | Where-Object passed -eq $false).Count
@{schema='trade-flow-roundtrip-v1';total=$checks.Count;failed=$failed;checks=@($checks.ToArray())} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputFile -Encoding utf8
if($failed){throw ('Native XML roundtrip failed '+$failed+' checks; inspect the protocol.')}
Write-Output ('Native XML roundtrip passed '+$checks.Count+' checks.')
