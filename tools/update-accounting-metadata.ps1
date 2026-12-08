# Regenerate profile-defined analytical metadata while retaining all existing identity nodes.
param([string]$SkillsRoot=(Join-Path $PSScriptRoot 'vendor\cc-1c-skills'))
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
$temporaryRoot=Join-Path $projectRoot ('build\accounting-metadata-generator-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temporaryRoot -Force | Out-Null
$inputPath=Join-Path $temporaryRoot 'metadata.json'
$definitions=@(
    (Get-Content -LiteralPath (Join-Path $projectRoot 'definitions\ChartOfCharacteristicTypes\ВидыСубконто.json') -Raw -Encoding utf8 | ConvertFrom-Json),
    (Get-Content -LiteralPath (Join-Path $projectRoot 'definitions\ChartOfAccounts\Хозрасчетный.json') -Raw -Encoding utf8 | ConvertFrom-Json)
)
ConvertTo-Json -InputObject $definitions -Depth 30 | Set-Content -LiteralPath $inputPath -Encoding utf8
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $SkillsRoot 'cf-init\scripts\cf-init.ps1') -Name 'AccountingGenerator' -OutputDir (Join-Path $temporaryRoot 'src') -FormatVersion '2.20' -CompatibilityMode 'Version8_3_27'
if($LASTEXITCODE -ne 0){throw 'Profile scaffold failed.'}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $SkillsRoot 'meta-compile\scripts\meta-compile.ps1') -JsonPath $inputPath -OutputDir (Join-Path $temporaryRoot 'src')
if($LASTEXITCODE -ne 0){throw 'Profile analytical metadata generation failed.'}
function Save-Xml($Document,[string]$Path) {
    $settings=New-Object Xml.XmlWriterSettings;$settings.Encoding=New-Object Text.UTF8Encoding($true)
    $writer=[Xml.XmlWriter]::Create($Path,$settings);$Document.Save($writer);$writer.Close()
}
foreach($relative in @('ChartsOfCharacteristicTypes\ВидыСубконто','ChartsOfAccounts\Хозрасчетный')) {
    $targetPath=Join-Path $projectRoot ('src\'+$relative+'\Ext\Predefined.xml')
    $generated=New-Object Xml.XmlDocument;$generated.PreserveWhitespace=$true
    $generated.Load((Join-Path $temporaryRoot ('src\'+$relative+'\Ext\Predefined.xml')))
    $existing=New-Object Xml.XmlDocument;$existing.Load($targetPath)
    $oldIds=@{}
    foreach($item in $existing.SelectNodes('//*[local-name()="Item"]')) {
        $name=$item.SelectSingleNode('*[local-name()="Name"]')
        if($name){$oldIds[$name.InnerText]=$item.GetAttribute('id')}
    }
    $retained=0
    foreach($item in $generated.SelectNodes('//*[local-name()="Item"]')) {
        $name=$item.SelectSingleNode('*[local-name()="Name"]')
        if($name -and $oldIds.ContainsKey($name.InnerText)){$item.SetAttribute('id',$oldIds[$name.InnerText]);$retained++}
    }
    if($retained -ne $oldIds.Count){throw "Not all existing predefined identities retained: $relative"}
    Save-Xml $generated $targetPath
    Write-Output ("Retained {0} existing predefined identities: {1}" -f $retained,$relative)
}
# Only replace the generated characteristic-type description, preserving the object
# UUID, generated runtime type identities, modules and other metadata properties.
$characteristicPath=Join-Path $projectRoot 'src\ChartsOfCharacteristicTypes\ВидыСубконто.xml'
$existing=New-Object Xml.XmlDocument;$existing.PreserveWhitespace=$true;$existing.Load($characteristicPath)
$generated=New-Object Xml.XmlDocument;$generated.Load((Join-Path $temporaryRoot 'src\ChartsOfCharacteristicTypes\ВидыСубконто.xml'))
$oldType=$existing.SelectSingleNode('//*[local-name()="Properties"]/*[local-name()="Type"]')
$newType=$generated.SelectSingleNode('//*[local-name()="Properties"]/*[local-name()="Type"]')
if(-not $oldType -or -not $newType){throw 'Profile characteristic type description missing.'}
[void]$oldType.ParentNode.ReplaceChild($existing.ImportNode($newType,$true),$oldType)
Save-Xml $existing $characteristicPath
