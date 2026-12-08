param()
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
$source=Join-Path $projectRoot 'src'
$vendor=Join-Path $PSScriptRoot 'vendor\cc-1c-skills'
function Validate([string]$Skill,[string]$Parameter,[string]$Path) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $vendor ($Skill+'\scripts\'+$Skill+'.ps1')) $Parameter $Path
    if($LASTEXITCODE -ne 0){throw "$Skill failed: $Path"}
}
Validate 'cf-validate' '-ConfigPath' $source
foreach($folder in @('Catalogs','Documents','Enums','DefinedTypes','CommonModules','DataProcessors','Reports','InformationRegisters','AccumulationRegisters','AccountingRegisters','ChartsOfAccounts','ChartsOfCharacteristicTypes')) {
    $directory=Join-Path $source $folder
    if(Test-Path -LiteralPath $directory){foreach($file in Get-ChildItem -LiteralPath $directory -Filter '*.xml' -File){Validate 'meta-validate' '-ObjectPath' $file.FullName}}
}
foreach($file in Get-ChildItem -LiteralPath $source -Filter 'Form.xml' -Recurse -File){Validate 'form-validate' '-FormPath' $file.FullName}
foreach($directory in Get-ChildItem -LiteralPath (Join-Path $source 'Roles') -Directory){Validate 'role-validate' '-RightsPath' $directory.FullName}
foreach($file in Get-ChildItem -LiteralPath (Join-Path $source 'Subsystems') -Filter '*.xml' -File){Validate 'subsystem-validate' '-SubsystemPath' $file.FullName}
foreach($file in Get-ChildItem -LiteralPath (Join-Path $source 'Subsystems') -Filter 'CommandInterface.xml' -Recurse -File){Validate 'interface-validate' '-CIPath' $file.FullName}
foreach($file in Get-ChildItem -LiteralPath (Join-Path $source 'Reports') -Filter 'Template.xml' -Recurse -File){Validate 'skd-validate' '-TemplatePath' $file.FullName}
foreach($file in Get-ChildItem -LiteralPath (Join-Path $source 'CommonTemplates') -Filter 'Template.xml' -Recurse -File){Validate 'mxl-validate' '-TemplatePath' $file.FullName}
Write-Output 'Profile structural validation passed. Runtime tests are separate.'
