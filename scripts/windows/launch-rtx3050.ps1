[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Model,

    [string]$ServerPath,

    [ValidateRange(512, 32768)]
    [int]$Context = 4096,

    [ValidateRange(1, 99)]
    [int]$GpuLayers = 99,

    [ValidateRange(32, 2048)]
    [int]$Batch = 256,

    [ValidateRange(16, 1024)]
    [int]$MicroBatch = 128,

    [ValidateRange(1, 128)]
    [int]$Threads = [Math]::Max(1, [Environment]::ProcessorCount - 2),

    [ValidateRange(1, 65535)]
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"

if (-not $ServerPath) {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $candidates = @(
        (Join-Path $repoRoot "build\bin\Release\bel-server.exe"),
        (Join-Path $repoRoot "build\bin\bel-server.exe"),
        (Join-Path $repoRoot "build-x64-windows-msvc-cuda-sm86-release\bin\Release\bel-server.exe"),
        (Join-Path $repoRoot "build-x64-windows-msvc-cuda-sm86-release\bin\bel-server.exe")
    )
    $ServerPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $ServerPath) {
        $installedServer = Get-Command "bel-server.exe" -ErrorAction SilentlyContinue
        if ($installedServer) { $ServerPath = $installedServer.Source }
    }
}

if (-not $ServerPath -or -not (Test-Path -LiteralPath $ServerPath -PathType Leaf)) {
    throw "bel-server.exe was not found. Build the x64-windows-msvc-cuda-sm86-release preset or pass -ServerPath."
}

$resolvedModel = (Resolve-Path -LiteralPath $Model).Path
$resolvedServer = (Resolve-Path -LiteralPath $ServerPath).Path

# Q8 KV and a modest context are deliberate defaults for a 6 GiB card.
# --fit on lets llama.cpp reduce GPU offload to fit the available device memory.
$engineArgs = @(
    "-m", $resolvedModel,
    "-c", "$Context",
    "-b", "$Batch",
    "-ub", "$MicroBatch",
    "-t", "$Threads",
    "-ngl", "$GpuLayers",
    "-fa", "on",
    "-ctk", "q8_0",
    "-ctv", "q8_0",
    "--fit", "on",
    "--host", "127.0.0.1",
    "--port", "$Port"
)

Write-Host "Betelgeuse RTX 3050 profile"
Write-Host "Model:   $resolvedModel"
Write-Host "Context: $Context | Batch: $Batch | Microbatch: $MicroBatch"
Write-Host "GPU layers requested: $GpuLayers (automatic fit enabled)"
Write-Host "KV cache: Q8_0 / Q8_0 | Threads: $Threads"
Write-Host "Server:  http://127.0.0.1:$Port"
Write-Host "If loading fails, lower -Context to 2048 or -GpuLayers to 20, then retry."

& $resolvedServer @engineArgs
exit $LASTEXITCODE
