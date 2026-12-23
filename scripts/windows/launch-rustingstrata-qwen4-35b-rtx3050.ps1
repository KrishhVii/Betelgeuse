[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Model,

    [string]$RuntimePath,

    [ValidatePattern('^127\\.0\\.0\\.1:[0-9]{1,5}$')]
    [string]$Address = "127.0.0.1:8080",

    [string]$Alias = "qwen4"
)

$ErrorActionPreference = "Stop"

# This profile deliberately targets the RustingStrata runtime used for the
# supplied 128K benchmark. Do not translate turbo4 to Q4_0 or replace it with
# Betelgeuse's generic --cache-type-k/--cache-type-v flags.
$modelPath = (Resolve-Path -LiteralPath $Model).Path

# Validate the companion shard when the model uses the standard split-GGUF
# naming convention. RustingStrata's known-good command accepts shard 1 and
# resolves the paired file itself, so do not append an unverified --ple flag.
$split = [regex]::Match($modelPath, '^(.*)-00001-of-(\\d{5})\\.gguf$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
if ($split.Success) {
    $secondShard = "$($split.Groups[1].Value)-00002-of-$($split.Groups[2].Value).gguf"
    if (-not (Test-Path -LiteralPath $secondShard -PathType Leaf)) {
        throw "Missing companion GGUF shard: $secondShard"
    }
}

if ($RuntimePath) {
    if (-not (Test-Path -LiteralPath $RuntimePath -PathType Leaf)) {
        throw "RustingStrata executable not found: $RuntimePath"
    }
    $runtime = (Resolve-Path -LiteralPath $RuntimePath).Path
}
else {
    $command = Get-Command "rustingstrata.exe" -ErrorAction SilentlyContinue
    if (-not $command) {
        $command = Get-Command "rustingstrata" -ErrorAction SilentlyContinue
    }
    if (-not $command) {
        throw "RustingStrata was not found on PATH. Pass -RuntimePath with the executable path."
    }
    $runtime = $command.Source
}

$runtimeArgs = @(
    "serve",
    "--model", $modelPath,
    "--gpu",
    "--ctx", "131072",
    "--kv", "turbo4",
    "--spec-type", "ngram-mod",
    "--alias", $Alias,
    "--addr", $Address
)

Write-Host "RustingStrata / RTX 3050 Qwen4 calibrated profile"
Write-Host "Runtime:       $runtime"
Write-Host "Model:         $modelPath"
Write-Host "Context:       131072 (128K)"
Write-Host "KV mode:       turbo4 (kept exactly; not remapped to Q4_0)"
Write-Host "Speculation:   ngram-mod"
Write-Host "Calibration:   chunk=4096 | MTP=0 | short=129 | threads=runtime default (4)"
Write-Host "Reference:     28.3 tok/s decode | 427 tok/s prefill"
Write-Host "Address:       http://$Address"
Write-Warning "The calibration values above are recorded from the supplied matching sample. This launcher only passes options confirmed in the supplied RustingStrata command; it does not guess CLI flags for chunk, MTP, short, or threads."

& $runtime @runtimeArgs
exit $LASTEXITCODE
