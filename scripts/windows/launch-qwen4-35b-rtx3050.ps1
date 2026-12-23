[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Model,

    [string]$ServerPath,

    [ValidateRange(512, 32768)]
    [int]$Context = 1024,

    [ValidateRange(32, 1024)]
    [int]$Batch = 32,

    [ValidateRange(16, 512)]
    [int]$MicroBatch = 16,

    [ValidateRange(1, 128)]
    [int]$Threads = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount)),

    [ValidateRange(1, 128)]
    [int]$BatchThreads = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount)),

    [ValidateRange(128, 2048)]
    [int]$MoeCacheMiB = 512,

    [ValidateRange(0.0, 1.0)]
    [double]$CpuShare = 0.0,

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

# Keep the large routed expert tensors in host memory. The MoE cache then
# holds a bounded working set in VRAM. mmap + lazy mode avoids eagerly
# faulting the full expert/PLE payload into the Windows working set.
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
    "-ngl", "auto",
    "-fa", "on",
    "-ctk", "q8_0",
    "-ctv", "q8_0",
    "-lm", "mmap",
    "-lzm", "on",
    "-cmoe",
    "--moe-cache-mib", "$MoeCacheMiB",
    "--moe-cache-cpu-share", "$CpuShare",
    "--fit", "on",
    "--fit-target", "$FitTargetMiB",
    "--host", "127.0.0.1",
    "--port", "$Port"
)

Write-Host "Betelgeuse Qwen4-35B-A3B AtomicChat AD-IQ2_XS / RTX 3050 experimental profile"
Write-Host "Model:          $resolvedModel"
Write-Host "Model files:    $($modelFiles.Count) | total size: $([Math]::Round($totalModelBytes / 1GB, 2)) GiB"
Write-Host "Context:        $Context | batch: $Batch | microbatch: $MicroBatch"
Write-Host "GPU layers:     automatic fit | headroom after MoE cache: $FitTargetMiB MiB"
Write-Host "MoE placement:  CPU experts + $MoeCacheMiB MiB GPU cache (cache is included in fit measurement)"
Write-Host "CPU miss share: $CpuShare (leave at 0 until measured by the tuner)"
Write-Host "KV cache:       Q8_0 / Q8_0 | mmap + lazy model loading"
Write-Host "Server:         http://127.0.0.1:$Port"
if ($totalModelBytes -gt 20GB) {
    Write-Warning "The GGUF files total about 24.2 GB decimal (22.6 GiB). Windows and runtime still need RAM headroom; expect possible paging and slow generation on a 24 GB system."
}
Write-Warning "Experimental only: the published PLE memory test is Linux CPU-only; it does not validate Windows or RTX 3050 6 GB GPU offload."
Write-Host "If allocation fails, retry with -MoeCacheMiB 256 -Context 512 -Batch 32 -MicroBatch 16 -FitTargetMiB 1536."

& $resolvedServer @engineArgs
exit $LASTEXITCODE
