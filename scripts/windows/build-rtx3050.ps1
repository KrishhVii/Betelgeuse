[CmdletBinding()]
param(
    [ValidateRange(1, 16)]
    [int]$Jobs = 4,

    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$buildDir = Join-Path $repoRoot "build-x64-windows-msvc-cuda-sm86-release"

if (-not (Get-Command "cmake.exe" -ErrorAction SilentlyContinue)) {
    throw "CMake was not found on PATH. Install CMake or use a Visual Studio Developer PowerShell."
}
if (-not (Get-Command "ninja.exe" -ErrorAction SilentlyContinue)) {
    throw "Ninja was not found on PATH. Install Ninja before building this preset."
}

$nvcc = Get-Command "nvcc.exe" -ErrorAction SilentlyContinue
if (-not $nvcc -and $env:CUDA_PATH) {
    $candidate = Join-Path $env:CUDA_PATH "bin\nvcc.exe"
    if (Test-Path -LiteralPath $candidate) {
        $env:PATH = "$(Split-Path -Parent $candidate);$env:PATH"
        $nvcc = Get-Command "nvcc.exe" -ErrorAction SilentlyContinue
    }
}
if (-not $nvcc) {
    throw "CUDA nvcc was not found. Install a CUDA Toolkit compatible with your NVIDIA driver."
}

if ($Clean -and (Test-Path -LiteralPath $buildDir)) {
    Remove-Item -LiteralPath $buildDir -Recurse -Force
}

$cmake = Get-Command "cmake.exe"
$cl = Get-Command "cl.exe" -ErrorAction SilentlyContinue
if ($cl) {
    Push-Location $repoRoot
    try {
        & $cmake.Source --preset "x64-windows-msvc-cuda-sm86-release"
        if ($LASTEXITCODE -ne 0) { throw "CMake configure failed with exit code $LASTEXITCODE" }
        & $cmake.Source --build $buildDir --config Release --parallel $Jobs --target bel-server bel-cli
        if ($LASTEXITCODE -ne 0) { throw "Betelgeuse build failed with exit code $LASTEXITCODE" }
    }
    finally {
        Pop-Location
    }
}
else {
    $programFilesX86 = [Environment]::GetFolderPath("ProgramFilesX86")
    $vswhere = Join-Path $programFilesX86 "Microsoft Visual Studio\Installer\vswhere.exe"
    if (-not (Test-Path -LiteralPath $vswhere)) {
        throw "MSVC is not active and vswhere.exe was not found. Run from a VS 2022 Developer PowerShell."
    }
    $vsInstall = & $vswhere -latest -products "*" -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vsInstall) {
        throw "Visual Studio 2022 C++ build tools were not found."
    }
    $vcvars = Join-Path $vsInstall "VC\Auxiliary\Build\vcvars64.bat"
    if (-not (Test-Path -LiteralPath $vcvars)) {
        throw "Visual Studio x64 environment script was not found: $vcvars"
    }

    $cmakeConfigure = "cmake --preset x64-windows-msvc-cuda-sm86-release"
    $cmakeBuild = [string]::Concat('cmake --build "', $buildDir, '" --config Release --parallel ', $Jobs, ' --target bel-server bel-cli')
    $cmdLine = [string]::Concat('call "', $vcvars, '" && cd /d "', $repoRoot, '" && ', $cmakeConfigure, ' && ', $cmakeBuild)
    & cmd.exe /d /s /c $cmdLine
    if ($LASTEXITCODE -ne 0) {
        throw "Betelgeuse Windows CUDA build failed with exit code $LASTEXITCODE"
    }
}

$server = Join-Path $buildDir "bin\bel-server.exe"
$cli = Join-Path $buildDir "bin\bel-cli.exe"
foreach ($binary in @($server, $cli)) {
    if (-not (Test-Path -LiteralPath $binary -PathType Leaf)) {
        throw "Expected build output is missing: $binary"
    }
}
Write-Host "Build complete."
Write-Host "Server: $server"
Write-Host "CLI:    $cli"
