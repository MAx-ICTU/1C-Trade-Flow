param(
    [Parameter(Mandatory)][string]$InfoBasePath,
    [string]$ProcessorPath,
    [string]$Method = 'ВыполнитьТесты',
    [string]$ArgumentsJson = '[]',
    [string]$UserName,
    [string]$OutputFile,
    [int]$TimeoutSeconds = 180,
    [switch]$Worker
)
$ErrorActionPreference='Stop'
if(-not $Worker -and [Environment]::Is64BitProcess) {
    $workerPowerShell=Join-Path $env:WINDIR 'SysWOW64\WindowsPowerShell\v1.0\powershell.exe'
    $workDir=Join-Path ([IO.Path]::GetTempPath()) ('trade-com-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $workDir | Out-Null
    $paramsFile=Join-Path $workDir 'parameters.json'
    $params=@{InfoBasePath=$InfoBasePath;ProcessorPath=$ProcessorPath;Method=$Method;ArgumentsJson=$ArgumentsJson;UserName=$UserName;OutputFile=$OutputFile;Worker=$true}
    $params | ConvertTo-Json | Set-Content -LiteralPath $paramsFile -Encoding utf8
    $bootstrap=Join-Path $workDir 'worker.ps1'
    @'
param([string]$Script,[string]$ParametersFile)
$ErrorActionPreference='Stop'
$values=Get-Content -LiteralPath $ParametersFile -Raw -Encoding utf8 | ConvertFrom-Json
$parameters=@{}
$values.PSObject.Properties | ForEach-Object {$parameters[$_.Name]=$_.Value}
& $Script @parameters
exit $LASTEXITCODE
'@ | Set-Content -LiteralPath $bootstrap -Encoding utf8
    try {
        $stdout=Join-Path $workDir 'stdout.txt';$stderr=Join-Path $workDir 'stderr.txt'
        $process=Start-Process -FilePath $workerPowerShell -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"'+$bootstrap+'"'),'-Script',('"'+$PSCommandPath+'"'),'-ParametersFile',('"'+$paramsFile+'"')) -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){Stop-Process -Id $process.Id;throw 'COM operation timed out; result is not accepted.'}
        $process.Refresh()
        if(Test-Path -LiteralPath $stdout){Get-Content -LiteralPath $stdout -Encoding utf8}
        if($process.ExitCode -ne 0){if(Test-Path -LiteralPath $stderr){Get-Content -LiteralPath $stderr -Encoding utf8 | Write-Error -ErrorAction Continue};exit $process.ExitCode}
        exit 0
    } finally {
        # This directory was created above with a unique, fixed name in the system temp directory.
        $resolved=[IO.Path]::GetFullPath($workDir)
        $tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
        if($resolved.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf).StartsWith('trade-com-')){Remove-Item -LiteralPath $resolved -Recurse -Force}
    }
}
try {
    [Console]::OutputEncoding=New-Object Text.UTF8Encoding($false)
    Add-Type -Path (Join-Path $PSScriptRoot 'TradeFlow.ComRunner.cs')
    $baseFull=(Resolve-Path -LiteralPath $InfoBasePath).Path
    $connection='File="'+$baseFull.Replace('"','""')+'";'
    if($UserName){$connection+='Usr="'+$UserName.Replace('"','""')+'";'}
    if($env:TRADE_FLOW_PASSWORD){$connection+='Pwd="'+$env:TRADE_FLOW_PASSWORD.Replace('"','""')+'";'}
    $processorFull=if($ProcessorPath){(Resolve-Path -LiteralPath $ProcessorPath).Path}else{''}
    $values=@(ConvertFrom-Json -InputObject $ArgumentsJson)
    $result=[TradeFlowComRunner]::Run($connection,$processorFull,$Method,[string[]]$values)
    if($OutputFile){[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputFile),$result,(New-Object Text.UTF8Encoding($false)))}
    Write-Output $result
    exit 0
} catch {
    # Never print the connection string or environment credentials.
    Write-Error $_.Exception.GetBaseException().Message -ErrorAction Continue
    exit 1
}
