param([string]$SkillsRoot = (Join-Path $PSScriptRoot 'vendor\cc-1c-skills'))
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
function Invoke-Skill([string]$Skill,[string]$Script,[object[]]$Parameters) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $SkillsRoot ($Skill+'\scripts\'+$Script+'.ps1')) @Parameters
    if ($LASTEXITCODE -ne 0) {throw "$Skill failed with $LASTEXITCODE"}
}
$forms=Get-Content -LiteralPath (Join-Path $projectRoot 'definitions\forms\index.json') -Raw -Encoding utf8 | ConvertFrom-Json
foreach($form in $forms) {
    $plural=if($form.kind -eq 'Catalog'){'Catalogs'}else{'Documents'}
    $objectPath=Join-Path $projectRoot ('src\'+$plural+'\'+$form.name+'.xml')
    $formRoot=Join-Path $projectRoot ('src\'+$plural+'\'+$form.name+'\Forms\'+$form.form)
    if (-not (Test-Path -LiteralPath ($formRoot+'.xml'))) {
        Invoke-Skill 'form-add' 'form-add' @('-ObjectPath',$objectPath,'-FormName',$form.form,'-Purpose','Object','-SetDefault')
        Invoke-Skill 'form-compile' 'form-compile' @('-JsonPath',(Join-Path $projectRoot ('definitions\forms\'+$form.name+'.json')),'-OutputPath',(Join-Path $formRoot 'Ext\Form.xml'))
    }
    if ($form.print) {
            @'
&НаКлиенте
Процедура Печать(Команда)
    Если Не ЗначениеЗаполнено(Объект.Ссылка) Тогда
        Сообщить("Сначала запишите документ.");
        Возврат;
    КонецЕсли;
    ПечатныйДокумент = ПолучитьПечатныйДокумент();
    ПечатныйДокумент.Показать();
КонецПроцедуры

&НаСервере
Функция ПолучитьПечатныйДокумент()
    Возврат ПечатьТорговыхДокументов.Сформировать(Объект.Ссылка);
КонецФункции
'@ | Set-Content -LiteralPath (Join-Path $formRoot 'Ext\Form\Module.bsl') -Encoding utf8
    }
    Invoke-Skill 'form-validate' 'form-validate' @('-FormPath',(Join-Path $formRoot 'Ext\Form.xml'))
}
foreach($definition in Get-ChildItem -LiteralPath (Join-Path $projectRoot 'definitions\roles') -Filter '*.json') {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot ('src\Roles\'+$definition.BaseName+'.xml')))) {
        Invoke-Skill 'role-expert' 'role-compile' @('-JsonPath',$definition.FullName,'-OutputDir',(Join-Path $projectRoot 'src\Roles'))
    }
    Invoke-Skill 'role-validate' 'role-validate' @('-RightsPath',(Join-Path $projectRoot ('src\Roles\'+$definition.BaseName)))
}
foreach($definition in Get-ChildItem -LiteralPath (Join-Path $projectRoot 'definitions\subsystems') -Filter '*.json') {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot ('src\Subsystems\'+$definition.BaseName+'.xml')))) {
        Invoke-Skill 'subsystem-expert' 'subsystem-compile' @('-DefinitionFile',$definition.FullName,'-OutputDir',(Join-Path $projectRoot 'src'))
    }
    $interfacePath=Join-Path $projectRoot ('src\Subsystems\'+$definition.BaseName+'\Ext\CommandInterface.xml')
    Invoke-Skill 'subsystem-expert' 'interface-edit' @('-CIPath',$interfacePath,'-DefinitionFile',(Join-Path $projectRoot 'definitions\interface-order.json'),'-CreateIfMissing')
    Invoke-Skill 'interface-validate' 'interface-validate' @('-CIPath',$interfacePath)
}
Write-Output 'Interface generation and structural validation completed.'
