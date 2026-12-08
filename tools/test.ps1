[CmdletBinding()]
param(
    [string]$V8Path = $env:TRADE_FLOW_V8,
    [string]$RunDirectory,
    [ValidateRange(60,3600)][int]$BuildTimeoutSeconds = 600,
    [ValidateRange(60,3600)][int]$SuiteTimeoutSeconds = 600,
    [ValidateRange(15,120)][int]$BarrierTimeoutSeconds = 45,
    [ValidateRange(60,600)][int]$ComTimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$projectRoot = Split-Path $PSScriptRoot -Parent
if(-not $V8Path){throw 'Pass -V8Path or set TRADE_FLOW_V8; no platform is selected implicitly.'}
$platformExe = if((Split-Path $V8Path -Leaf) -ieq '1cv8.exe'){$V8Path}else{Join-Path $V8Path '1cv8.exe'}
$platformExe = (Resolve-Path -LiteralPath $platformExe).Path
if((Get-Item -LiteralPath $platformExe).VersionInfo.FileVersion -notlike '8.3.27.*'){throw 'Ordinary 1C 8.3.27 is required.'}
if(-not $RunDirectory){
    $RunDirectory = Join-Path $projectRoot ('build\tests\'+[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')+'-'+[guid]::NewGuid().ToString('N'))
}
$runFull = [IO.Path]::GetFullPath($RunDirectory)
foreach($sourceFolder in @('src','tests','tools')){
    $forbidden = (Join-Path $projectRoot $sourceFolder).TrimEnd('\')+'\'
    if(($runFull+'\').StartsWith($forbidden,[StringComparison]::OrdinalIgnoreCase)){
        throw 'RunDirectory must be outside src/tests/tools; generated files cannot be source inputs.'
    }
}
# A never-before-used directory is required. There is no update/replace/delete database path.
if(Test-Path -LiteralPath $runFull){throw 'RunDirectory must not exist; choose a fresh isolated directory.'}
New-Item -ItemType Directory -Path $runFull | Out-Null
$logs = Join-Path $runFull 'logs'
New-Item -ItemType Directory -Path $logs | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)
$shellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$vendor = Join-Path $PSScriptRoot 'vendor\cc-1c-skills'
$source = Join-Path $projectRoot 'src'
$epfXml = Join-Path $projectRoot 'tests\epf\ПроверкиТорговогоКонтура.xml'
$epfModule = Join-Path $projectRoot 'tests\epf\ПроверкиТорговогоКонтура\Ext\ObjectModule.bsl'
$epfBinary = Join-Path $runFull 'ПроверкиТорговогоКонтура.epf'
$suiteBase = Join-Path $runFull 'suite-db'
$snapshot = Join-Path $runFull 'demo-before-suite.dt'
$stages = New-Object 'System.Collections.Generic.List[object]'
$children = New-Object 'System.Collections.Generic.List[object]'
$started = [DateTime]::UtcNow
$workerScript = Join-Path $runFull 'invoke-worker.ps1'
@'
param([string]$Script,[string]$ParametersFile)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=New-Object Text.UTF8Encoding($false)
$values=Get-Content -LiteralPath $ParametersFile -Raw -Encoding utf8 | ConvertFrom-Json
$parameters=@{}
$values.PSObject.Properties | ForEach-Object {$parameters[$_.Name]=$_.Value}
try { & $Script @parameters; if($LASTEXITCODE -and $LASTEXITCODE -ne 0){exit $LASTEXITCODE}; exit 0 }
catch { Write-Error $_.Exception.Message -ErrorAction Continue; exit 1 }
'@ | Set-Content -LiteralPath $workerScript -Encoding utf8

function Write-JsonFile([string]$Path,$Value){
    [IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 20),$utf8)
}
function Get-SourceFingerprint {
    $paths = New-Object 'System.Collections.Generic.List[string]'
    foreach($folder in @('src','tests','tools')){
        foreach($file in Get-ChildItem -LiteralPath (Join-Path $projectRoot $folder) -File -Recurse){
            $paths.Add($file.FullName.Substring($projectRoot.Length+1).Replace('\','/'))
        }
    }
    $names = $paths.ToArray()
    [Array]::Sort($names,[StringComparer]::Ordinal)
    $manifest = @()
    $lines = @()
    foreach($name in $names){
        $hash = (Get-FileHash -LiteralPath (Join-Path $projectRoot $name) -Algorithm SHA256).Hash
        $manifest += [pscustomobject]@{path=$name;relativepath=$name;sha256=$hash}
        $lines += $name+':'+$hash
    }
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {$digest = [BitConverter]::ToString($algorithm.ComputeHash($utf8.GetBytes(($lines -join "`n")))).Replace('-','')}
    finally {$algorithm.Dispose()}
    return [pscustomobject]@{sha256=$digest;files=$manifest}
}
function Add-Stage([string]$Name,[string]$Status,[int]$Checks=0,[int]$Failed=0,[string]$Detail=''){
    $stages.Add([pscustomobject]@{name=$Name;status=$Status;checks=$Checks;failed=$Failed;detail=$Detail;utc=[DateTime]::UtcNow.ToString('o')})
    Write-Host ($Name+': '+$Status+'; checks='+$Checks+'; failed='+$Failed)
}
function Start-Step([string]$Name,[string]$Script,[hashtable]$Parameters,[string]$Password=''){
    $parametersPath = Join-Path $logs ($Name+'.parameters.json')
    Write-JsonFile $parametersPath $Parameters
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $shellExe
    $info.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$workerScript+'" -Script "'+$Script+'" -ParametersFile "'+$parametersPath+'"'
    $info.WorkingDirectory = $projectRoot
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.EnvironmentVariables.Remove('TRADE_FLOW_PASSWORD')
    if($Password){$info.EnvironmentVariables['TRADE_FLOW_PASSWORD']=$Password}
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $info
    if(-not $process.Start()){throw ('Could not start '+$Name)}
    $operation = [pscustomobject]@{name=$Name;process=$process;output=$process.StandardOutput.ReadToEndAsync();error=$process.StandardError.ReadToEndAsync()}
    $children.Add($operation)
    return $operation
}
function Stop-OwnedProcess($Operation){
    if(-not $Operation.process.HasExited){
        # This PID belongs to the exact process started above; include its own worker/platform descendants.
        & (Join-Path $env:WINDIR 'System32\taskkill.exe') /PID $Operation.process.Id /T /F *> $null
        [void]$Operation.process.WaitForExit(10000)
    }
}
function Wait-Step($Operation,[int]$TimeoutSeconds){
    if(-not $Operation.process.WaitForExit($TimeoutSeconds*1000)){
        Stop-OwnedProcess $Operation
        throw ($Operation.name+' timed out; result is not accepted.')
    }
    Save-StepLogs $Operation
    if($Operation.process.ExitCode -ne 0){throw ($Operation.name+' process failed; inspect its stdout/stderr logs.')}
}
function Save-StepLogs($Operation){
    foreach($stream in @('output','error')){
        $task = $Operation.$stream
        [void]$task.Wait(5000)
        $text = if($task.IsCompleted){$task.GetAwaiter().GetResult()}else{'Output stream did not close after process termination.'}
        $suffix = if($stream -eq 'output'){'.stdout.txt'}else{'.stderr.txt'}
        [IO.File]::WriteAllText((Join-Path $logs ($Operation.name+$suffix)),$text,$utf8)
    }
}
function Invoke-Step([string]$Name,[string]$Script,[hashtable]$Parameters,[int]$TimeoutSeconds){
    $operation = Start-Step $Name $Script $Parameters
    Wait-Step $operation $TimeoutSeconds
    Add-Stage $Name 'PASS'
}
function Start-Com([string]$Name,[string]$Base,[string]$Method,[string[]]$Values,[string]$UserName='',[string]$Password='',[int]$TimeoutSeconds=$ComTimeoutSeconds){
    $argumentsFile = Join-Path $logs ($Name+'.arguments.json')
    [IO.File]::WriteAllText($argumentsFile,(ConvertTo-Json -InputObject @($Values)),$utf8)
    $parameters = @{InfoBasePath=$Base;ProcessorPath=$epfBinary;Method=$Method;ArgumentsFile=$argumentsFile;OutputFile=(Join-Path $logs ($Name+'.return.txt'));TimeoutSeconds=$TimeoutSeconds}
    if($UserName){$parameters.UserName=$UserName}
    return Start-Step $Name (Join-Path $PSScriptRoot 'invoke-com.ps1') $parameters $Password
}
function Read-ComNumber([string]$Name){
    $path = Join-Path $logs ($Name+'.return.txt')
    if(-not (Test-Path -LiteralPath $path)){throw ($Name+' did not produce its COM return value.')}
    $number = 0
    if(-not [int]::TryParse(([IO.File]::ReadAllText($path).Trim()),[ref]$number)){throw ($Name+' returned a non-integer value.')}
    return $number
}
function Read-Protocol([string]$Name,[string]$Path){
    if(-not (Test-Path -LiteralPath $Path)){throw ($Name+' did not produce a protocol.')}
    $data = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
    $checks = @($data.checks)
    if($data.schema -ne 'trade-flow-tests-v1' -or $checks.Count -eq 0){throw ($Name+' protocol schema/checks are invalid.')}
    if(@($checks | Where-Object {$_.status -ne 'PASS' -and $_.status -ne 'FAIL'}).Count -gt 0){throw ($Name+' has unknown assertion statuses.')}
    $failed = @($checks | Where-Object {$_.status -eq 'FAIL'}).Count
    $returned = Read-ComNumber $Name
    if([int]$data.total -ne $checks.Count -or [int]$data.failed -ne $failed -or $returned -ne $failed){throw ($Name+' assertion counts do not match its COM return value.')}
    Add-Stage $Name $(if($failed){'FAIL'}else{'PASS'}) $checks.Count $failed ([IO.Path]::GetFileName($Path))
    return $failed
}
function Invoke-Protocol([string]$Name,[string]$Base,[string]$Method,[string]$Path,[string]$UserName='',[string]$Password='',[int]$TimeoutSeconds=$ComTimeoutSeconds){
    $operation = Start-Com $Name $Base $Method @($Path) $UserName $Password $TimeoutSeconds
    Wait-Step $operation ($TimeoutSeconds+20)
    return Read-Protocol $Name $Path
}
function New-Clone([string]$Name,[string]$Base){
    if(Test-Path -LiteralPath $Base){throw ('Refusing to overwrite clone '+$Name)}
    Invoke-Step $Name (Join-Path $vendor 'db-create\scripts\db-create.ps1') @{V8Path=$platformExe;InfoBasePath=$Base;UseTemplate=$snapshot} $BuildTimeoutSeconds
    if(-not (Test-Path -LiteralPath (Join-Path $Base '1Cv8.1CD'))){throw ($Name+' database postcondition failed.')}
}

$infrastructureError = $null
$initialFingerprint = Get-SourceFingerprint
Write-JsonFile (Join-Path $runFull 'source-manifest-start.json') $initialFingerprint.files
Write-JsonFile (Join-Path $runFull 'source-fingerprint.json') ([ordered]@{sha256=$initialFingerprint.sha256;files=$initialFingerprint.files})
try {
    Invoke-Step 'build' (Join-Path $PSScriptRoot 'build.ps1') @{V8Path=$platformExe;InfoBasePath=$suiteBase;SourceDirectory=$source;LogDirectory=(Join-Path $logs 'platform')} $BuildTimeoutSeconds
    Invoke-Step 'compile-epf' (Join-Path $vendor 'epf-build\scripts\epf-build.ps1') @{V8Path=$platformExe;InfoBasePath=$suiteBase;SourceFile=$epfXml;OutputFile=$epfBinary;ConfigSrc=$source;Context='ExternalConnection,Server'} $BuildTimeoutSeconds
    if(-not (Test-Path -LiteralPath $epfBinary) -or (Get-Item -LiteralPath $epfBinary).Length -eq 0){throw 'EPF postcondition failed.'}
    $failed = Invoke-Protocol 'create-demo' $suiteBase 'СоздатьДемо' (Join-Path $runFull 'create-demo.json')
    if($failed){throw 'Demo creation assertions failed; dependent scenarios are not run.'}
    $failed = Invoke-Protocol 'verify-demo' $suiteBase 'ПроверитьДемо' (Join-Path $runFull 'verify-demo.json')
    if($failed){throw 'Demo golden assertions failed; an invalid baseline is not cloned.'}
    Invoke-Step 'snapshot' (Join-Path $vendor 'db-dump-dt\scripts\db-dump-dt.ps1') @{V8Path=$platformExe;InfoBasePath=$suiteBase;OutputFile=$snapshot} $BuildTimeoutSeconds
    if(-not (Test-Path -LiteralPath $snapshot) -or (Get-Item -LiteralPath $snapshot).Length -eq 0){throw 'Snapshot postcondition failed.'}
    $null = Invoke-Protocol 'suite' $suiteBase 'ВыполнитьТесты' (Join-Path $runFull 'suite.json') '' '' $SuiteTimeoutSeconds
    $raceBase = Join-Path $runFull 'race-db'
    New-Clone 'clone-race' $raceBase
    $barrier = Join-Path $runFull 'race'
    New-Item -ItemType Directory -Path $barrier | Out-Null
    $prepare = Start-Com 'race-prepare' $raceBase 'ПодготовитьГонку' @($barrier)
    Wait-Step $prepare ($ComTimeoutSeconds+20)
    $failed = Read-Protocol 'race-prepare' (Join-Path $barrier 'prepared.json')
    if($failed){throw 'Race preparation failed.'}
    $raceA = Start-Com 'race-A' $raceBase 'Гонка' @('A',$barrier)
    $raceB = Start-Com 'race-B' $raceBase 'Гонка' @('B',$barrier)
    $deadline = [DateTime]::UtcNow.AddSeconds($BarrierTimeoutSeconds)
    while(-not ((Test-Path -LiteralPath (Join-Path $barrier 'ready-A.json')) -and (Test-Path -LiteralPath (Join-Path $barrier 'ready-B.json')))){
        if($raceA.process.HasExited){Wait-Step $raceA 1;throw 'Race A exited before both ready barriers; inspect race-A logs/result.'}
        if($raceB.process.HasExited){Wait-Step $raceB 1;throw 'Race B exited before both ready barriers; inspect race-B logs/result.'}
        if([DateTime]::UtcNow -ge $deadline){throw 'Both race participants did not reach the barrier in time.'}
        Start-Sleep -Milliseconds 100
    }
    [IO.File]::WriteAllText((Join-Path $barrier 'go'),'GO',$utf8)
    Wait-Step $raceA ($ComTimeoutSeconds+20)
    Wait-Step $raceB ($ComTimeoutSeconds+20)
    foreach($name in @('race-A','race-B')){
        $number = Read-ComNumber $name
        if($number -ne 0 -and $number -ne 1){throw ($name+' did not return POSTED/REJECTED.')}
        Add-Stage $name 'PASS' 0 0 ('participantReturn='+$number+'; accepted only together with race-verify')
    }
    $null = Invoke-Protocol 'race-verify' $raceBase 'ПроверитьГонку' (Join-Path $barrier 'protocol.json')
    $rolesBase = Join-Path $runFull 'roles-db'
    New-Clone 'clone-roles' $rolesBase
    $rolesPreparePath = Join-Path $runFull 'roles-prepare.json'
    $failed = Invoke-Protocol 'roles-prepare' $rolesBase 'ПодготовитьПрава' $rolesPreparePath
    if($failed){throw 'Test-user preparation failed; role sessions are not run.'}
    $credentials = Get-Content -LiteralPath ($rolesPreparePath+'.credentials.json') -Raw -Encoding utf8 | ConvertFrom-Json
    if($credentials.Count -ne 5){throw 'Expected five isolated test identities.'}
    $roleIndex = 0
    foreach($credential in $credentials){
        $roleIndex++
        if($credential.username -notlike 'TFTEST_*' -or -not $credential.password){throw 'Invalid test identity record.'}
        $null = Invoke-Protocol ('role-'+$roleIndex) $rolesBase 'ПроверитьПрава' (Join-Path $runFull ('role-'+$roleIndex+'.json')) $credential.username $credential.password
    }
    # Passwords are never copied to manifests, command lines or logs. Ignored credentials remain local for diagnosis.
} catch {
    $infrastructureError = $_.Exception.Message
    Add-Stage 'orchestration' 'FAIL' 0 0 $infrastructureError
} finally {
    foreach($operation in $children){Stop-OwnedProcess $operation;Save-StepLogs $operation}
    $finalFingerprint = Get-SourceFingerprint
    Write-JsonFile (Join-Path $runFull 'source-manifest-end.json') $finalFingerprint.files
    if($finalFingerprint.sha256 -ne $initialFingerprint.sha256){
        $infrastructureError = 'Sources changed while the test pipeline was running; results cannot certify the current sources.'
        Add-Stage 'source-consistency' 'FAIL' 0 0 $infrastructureError
    }
    $assertionCount = 0
    $assertionFailed = 0
    foreach($stage in $stages){$assertionCount += $stage.checks; $assertionFailed += $stage.failed}
    $failedStages = @($stages | Where-Object {$_.status -eq 'FAIL'}).Count
    $summary = [ordered]@{
        schema='trade-flow-orchestration-v1';startedUtc=$started.ToString('o');finishedUtc=[DateTime]::UtcNow.ToString('o')
        platformVersion=(Get-Item -LiteralPath $platformExe).VersionInfo.FileVersion
        epfModuleSha256=(Get-FileHash -LiteralPath $epfModule -Algorithm SHA256).Hash
        epfBinarySha256=$(if(Test-Path -LiteralPath $epfBinary){(Get-FileHash -LiteralPath $epfBinary -Algorithm SHA256).Hash}else{$null})
        snapshotSha256=$(if(Test-Path -LiteralPath $snapshot){(Get-FileHash -LiteralPath $snapshot -Algorithm SHA256).Hash}else{$null})
        sourceFingerprint=$initialFingerprint.sha256;sourceFingerprintAfter=$finalFingerprint.sha256
        sourceManifest='source-fingerprint.json';sourceFiles=$initialFingerprint.files.Count
        complete=($null -eq $infrastructureError);failedStages=$failedStages;assertions=$assertionCount;failedAssertions=$assertionFailed
        error=$infrastructureError;stages=@($stages.ToArray())
        limitations='Programmatic checks do not replace visual print review or the open normative E2 gate.'
    }
    Write-JsonFile (Join-Path $runFull 'summary.json') $summary
}
Write-Output ('Results: '+(Join-Path $runFull 'summary.json'))
if($failedStages -gt 0){exit 1}
exit 0
