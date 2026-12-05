# Profile meta-edit does not yet support ChartOfAccounts predefined items.
# Generate only the missing items with meta-compile, then import those generated nodes.
# Existing object and predefined UUIDs are deliberately retained.
param([string]$SkillsRoot=(Join-Path $PSScriptRoot 'vendor\cc-1c-skills'))
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
$temporaryRoot=Join-Path $projectRoot 'build\initial-account-generator'
$definition=Get-Content -LiteralPath (Join-Path $projectRoot 'definitions\ChartOfAccounts\Хозрасчетный.json') -Raw -Encoding utf8 | ConvertFrom-Json
if($definition.type -ne 'ChartOfAccounts'){throw 'Expected ChartOfAccounts definition.'}
$definition.predefined=@($definition.predefined | Where-Object {$_.code -in '80','84'})
New-Item -ItemType Directory -Path $temporaryRoot -Force | Out-Null
$inputPath=Join-Path $temporaryRoot 'accounts.json'
$definition | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $inputPath -Encoding utf8
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $SkillsRoot 'cf-init\scripts\cf-init.ps1') -Name 'AccountGenerator' -OutputDir (Join-Path $temporaryRoot 'src') -FormatVersion '2.20' -CompatibilityMode 'Version8_3_27'
if($LASTEXITCODE -ne 0){throw 'Profile scaffold failed.'}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $SkillsRoot 'meta-compile\scripts\meta-compile.ps1') -JsonPath $inputPath -OutputDir (Join-Path $temporaryRoot 'src')
if($LASTEXITCODE -ne 0){throw 'Profile account generation failed.'}
$generated=New-Object Xml.XmlDocument
$generated.Load((Join-Path $temporaryRoot 'src\ChartsOfAccounts\Хозрасчетный\Ext\Predefined.xml'))
$targetPath=Join-Path $projectRoot 'src\ChartsOfAccounts\Хозрасчетный\Ext\Predefined.xml'
$target=New-Object Xml.XmlDocument;$target.PreserveWhitespace=$true;$target.Load($targetPath)
foreach($item in $generated.DocumentElement.ChildNodes) {
    if($item.LocalName -ne 'Item'){continue}
    $name=$item.SelectSingleNode('*[local-name()="Name"]').InnerText
    $existing=$target.DocumentElement.SelectSingleNode('*[local-name()="Item"][*[local-name()="Name"]="'+$name+'"]')
    if(-not $existing){[void]$target.DocumentElement.AppendChild($target.ImportNode($item,$true));Write-Output ('Appended generated account: '+$name)}
}
$settings=New-Object Xml.XmlWriterSettings;$settings.Encoding=New-Object Text.UTF8Encoding($true)
$writer=[Xml.XmlWriter]::Create($targetPath,$settings);$target.Save($writer);$writer.Close()
