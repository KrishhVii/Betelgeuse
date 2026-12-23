function Resolve-BetelgeuseServer {
    param([string]$ServerPath)

    if ($ServerPath) {
        if (-not (Test-Path -LiteralPath $ServerPath -PathType Leaf)) {
            throw "bel-server executable not found: $ServerPath"
        }
        return (Resolve-Path -LiteralPath $ServerPath).Path
    }

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $candidates = @(
        (Join-Path $repoRoot "build-x64-windows-msvc-cuda-sm86-release\bin\bel-server.exe"),
        (Join-Path $repoRoot "build-x64-windows-msvc-cuda-sm86-release\bin\Release\bel-server.exe"),
        (Join-Path $repoRoot "build\bin\bel-server.exe"),
        (Join-Path $repoRoot "build\bin\Release\bel-server.exe")
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    $installed = Get-Command "bel-server.exe" -ErrorAction SilentlyContinue
    if ($installed) {
        return $installed.Source
    }

    throw "bel-server.exe was not found. Build the x64-windows-msvc-cuda-sm86-release preset or pass -ServerPath."
}

function Get-BetelgeuseModelFiles {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ModelPath
    )

    $first = (Resolve-Path -LiteralPath $ModelPath).Path
    $paths = [System.Collections.Generic.List[string]]::new()
    $paths.Add($first)

    $match = [regex]::Match($first, '^(.*)-(\d{5})-of-(\d{5})\.gguf$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $match.Success) {
        return $paths.ToArray()
    }

    $index = [int]$match.Groups[2].Value
    $count = [int]$match.Groups[3].Value
    if ($index -ne 1) {
        throw "Pass the first GGUF shard (-00001-of-$($match.Groups[3].Value).gguf), not shard $index."
    }

    $prefix = $match.Groups[1].Value
    $suffix = $match.Groups[3].Value
    for ($part = 2; $part -le $count; $part++) {
        $next = "${prefix}-$($part.ToString('D5'))-of-${suffix}.gguf"
        if (-not (Test-Path -LiteralPath $next -PathType Leaf)) {
            throw "Missing model shard: $next"
        }
        $paths.Add((Resolve-Path -LiteralPath $next).Path)
    }

    return $paths.ToArray()
}
