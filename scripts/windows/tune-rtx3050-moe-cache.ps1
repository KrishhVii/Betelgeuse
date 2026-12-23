[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Model,

    [string]$ServerPath,

    [ValidateRange(128, 2048)]
    [int]$MaxCacheMiB = 1024,

    [ValidateRange(0, 32768)]
    [int]$WarmModelMiB = 4096,

    [ValidateRange(512, 16384)]
    [int]$Context = 2048,

    [ValidateRange(32, 1024)]
    [int]$Batch = 128,

    [ValidateRange(16, 512)]
    [int]$MicroBatch = 32,

    [ValidateRange(1, 128)]
    [int]$Threads = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount)),

    [ValidateRange(256, 4096)]
    [int]$FitTargetMiB = 1024,

    [string]$OutputDirectory = (Join-Path $env:LOCALAPPDATA "Betelgeuse\moe-cache-tune")
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "Betelgeuse-Common.ps1")

$resolvedServer = Resolve-BetelgeuseServer -ServerPath $ServerPath
$modelFiles = @(Get-BetelgeuseModelFiles -ModelPath $Model)
$resolvedModel = $modelFiles[0]
$tunerPath = (Resolve-Path (Join-Path $PSScriptRoot "..\moe-cache-tune.py")).Path

$python = Get-Command "python.exe" -ErrorAction SilentlyContinue
$pythonPrefix = @()
if (-not $python) {
    $python = Get-Command "py.exe" -ErrorAction SilentlyContinue
    if ($python) { $pythonPrefix = @("-3") }
}
if (-not $python) {
    throw "Python 3 was not found. Install Python 3 and ensure python.exe or py.exe is on PATH."
}

$serverArgs = @(
    "-m", $resolvedModel
)
for ($i = 1; $i -lt $modelFiles.Count; $i++) {
    $serverArgs += @("--shard", $modelFiles[$i])
}
$serverArgs += @(
    "-c", "$Context",
    "-b", "$Batch",
    "-ub", "$MicroBatch",
    "-t", "$Threads",
    "-tb", "$Threads",
    "-ngl", "auto",
    "-fa", "on",
    "-ctk", "q8_0",
    "-ctv", "q8_0",
    "-lm", "mmap",
    "-lzm", "on",
    "-cmoe",
    "--fit", "on",
    "--fit-target", "$FitTargetMiB"
)

$tunerArgs = $pythonPrefix + @(
    $tunerPath,
    "--max-mib", "$MaxCacheMiB",
    "--warm-mib", "$WarmModelMiB",
    "--out", $OutputDirectory,
    "--"
) + @($resolvedServer) + $serverArgs

Write-Host "Calibrating the MoE cache on this Windows / RTX 3050 machine."
Write-Host "Model:           $resolvedModel"
Write-Host "Maximum VRAM cache budget: $MaxCacheMiB MiB | fit reserve after measured allocations: $FitTargetMiB MiB"
Write-Host "Model warm-up cap:         $WarmModelMiB MiB"
Write-Host "Context:         $Context | batch: $Batch | microbatch: $MicroBatch"
Write-Host "Results:         $OutputDirectory"
Write-Host "This launches several short local benchmark runs. Close GPU-heavy apps first."

& $python.Source @tunerArgs
exit $LASTEXITCODE
