[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Model,

    [string]$ServerPath,

    [ValidateRange(512, 32768)]
    [int]$Context = 4096,

    [ValidatePattern('^(auto|all|[0-9]+)$')]
    [string]$GpuLayers = "auto",

    [ValidateRange(32, 2048)]
    [int]$Batch = 256,

    [ValidateRange(16, 1024)]
    [int]$MicroBatch = 64,

    [ValidateRange(1, 128)]
    [int]$Threads = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount)),

    [ValidateRange(1, 128)]
    [int]$BatchThreads = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount)),

    [ValidateRange(256, 4096)]
    [int]$FitTargetMiB = 1024,

    [ValidateRange(1, 65535)]
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "Betelgeuse-Common.ps1")

$resolvedServer = Resolve-BetelgeuseServer -ServerPath $ServerPath
$modelFiles = @(Get-BetelgeuseModelFiles -ModelPath $Model)
$resolvedModel = $modelFiles[0]
$totalModelBytes = 0L
foreach ($file in $modelFiles) {
    $totalModelBytes += (Get-Item -LiteralPath $file).Length
}

# Start from an automatic GPU-layer count. --fit adjusts unset model/context
# parameters while preserving the explicit low-memory batch and KV settings.
$engineArgs = @(
    "-m", $resolvedModel
)
for ($i = 1; $i -lt $modelFiles.Count; $i++) {
    $engineArgs += @("--shard", $modelFiles[$i])
}
$engineArgs += @(
    "-c", "$Context",
    "-b", "$Batch",
    "-ub", "$MicroBatch",
    "-t", "$Threads",
    "-tb", "$BatchThreads",
    "-ngl", "$GpuLayers",
    "-fa", "on",
    "-ctk", "q8_0",
    "-ctv", "q8_0",
    "--fit", "on",
    "--fit-target", "$FitTargetMiB",
    "--host", "127.0.0.1",
    "--port", "$Port"
)

Write-Host "Betelgeuse RTX 3050 6 GB profile"
Write-Host "Model:       $resolvedModel"
Write-Host "Model files: $($modelFiles.Count) | total size: $([Math]::Round($totalModelBytes / 1GB, 2)) GiB"
Write-Host "Context:     $Context | batch: $Batch | microbatch: $MicroBatch"
Write-Host "GPU layers:  $GpuLayers | fit reserve: $FitTargetMiB MiB"
Write-Host "KV cache:    Q8_0 / Q8_0 | threads: $Threads / batch threads: $BatchThreads"
Write-Host "Server:      http://127.0.0.1:$Port"
if ($totalModelBytes -gt 20GB) {
    Write-Warning "The GGUF files exceed 20 GiB. With 24 GB RAM Windows may page model data heavily; expect slow loading or generation."
}
Write-Host "For an out-of-memory error, retry with -Context 2048 -MicroBatch 32 -FitTargetMiB 1536."

& $resolvedServer @engineArgs
exit $LASTEXITCODE
