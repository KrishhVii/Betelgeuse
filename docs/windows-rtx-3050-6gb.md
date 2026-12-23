# Windows profile: RTX 3050 6 GB + 24 GB system RAM

This guide is a conservative, **unvalidated hardware profile** for Windows 11 systems with an
NVIDIA GeForce RTX 3050 6 GB, 24 GB system RAM, and a local NVMe SSD. It is intentionally
separate from the repository's validated 12 GiB reference profiles.

## What this machine can and cannot do

- The RTX 3050 6 GB is an Ampere SM86 GPU, which matches the architecture targeted by the
  project's SM86 CUDA packages. The 6 GB capacity is the limiting factor, not the compute
  capability.
- Windows, the desktop compositor, the CUDA context, model layers, and KV cache all compete
  for the same 6 GB of VRAM. Do not plan to use all 6 GB for model weights.
- 24 GB of system RAM is enough for smaller GGUF models and normal desktop use, but leaves
  limited headroom for large MoE models, Windows, and file cache.
- The Qwen4-35B-A3B UD-IQ4_XS distribution is documented as 20.5 GB plus 11.5 GB of shards.
  That exceeds this machine's physical RAM before Windows, context, and runtime overhead.
  The repository's Qwen4 performance and memory profiles were validated on a 12 GB GPU,
  not this 6 GB card. **Do not use Qwen4-35B-A3B as the baseline target for this PC.**
- A large page file may prevent some allocation failures, but it does not turn disk into
  practical RAM. Paging model weights from NVMe can make generation extremely slow.

## Install on Windows 11

Use the Windows GGUF release package. The Windows package does not include the native Inkling
engine or Oracle; those are Linux-only in this release.

1. Update the NVIDIA display driver.
2. Download the Windows installer from the
   [Betelgeuse releases page](https://github.com/Betelgeuse-AI/Betelgeuse/releases/latest).
3. Follow [the Windows installation instructions](installation.md#windows).
4. Open a fresh PowerShell window and verify:

```powershell
betelgeuse --help
betelgeuse models
```

The published Windows installer selects CUDA 13.5 (driver 620+) or CUDA 12.4
(driver 551.61+) for supported SM86 systems. If automatic selection fails, check the
driver version before forcing a backend.

## Build a Windows CUDA binary for this GPU

The repository includes a dedicated CMake preset and a one-command PowerShell build script.
Install Visual Studio 2022 with Desktop development with C++, CMake, Ninja and a compatible
CUDA Toolkit, then run from the repository root:

```powershell
.\scripts\windows\build-rtx3050.ps1 -Jobs 4
```

To force a clean configure, add `-Clean`. The equivalent manual commands from a VS 2022
Developer PowerShell are:

```powershell
cmake --preset x64-windows-msvc-cuda-sm86-release
cmake --build build-x64-windows-msvc-cuda-sm86-release --config Release --parallel 4 --target bel-server bel-cli
```

The preset enables CUDA, FlashAttention and CUDA graphs for SM86. It enables
AVX2 and BMI2 CPU kernels; MSVC's AVX2 code generation also supplies the associated FMA/F16C
instructions. It avoids compiling only for the CI runner's exact CPU. The Linux-only Inkling
engine is disabled. This is a build configuration, not a claim that every model or acceleration
path is supported on Windows.

## Hardware-aware launch script

For a local GGUF file, use the new PowerShell launcher:

```powershell
.\scripts\windows\launch-rtx3050.ps1 -Model "D:\Models\your-model.gguf"
```

It starts `bel-server` on localhost with a 4K context, moderate batch sizes, FlashAttention,
Q8_0 KV cache, and automatic fit enabled. You can override the main limits:

```powershell
.\scripts\windows\launch-rtx3050.ps1 -Model "D:\Models\your-model.gguf" -Context 2048 -GpuLayers 20
```

The default GPU layer setting is `auto`; `--fit on` can reduce offload to fit available
memory while preserving the configured reserve. If your build reports an unrecognized option,
check `bel-server --help` for that build before changing flags.

## Experimental Qwen4-35B-A3B mode

Qwen4-35B-A3B is not the recommended starting model for this PC. Its documented UD-IQ4_XS
files total about 32 GB, which is larger than 24 GB of physical RAM before Windows and runtime
overhead. The following launcher is an **attempt-to-load profile**, not a promise of usable
speed or even a successful load on every Windows setup:

```powershell
.\scripts\windows\launch-qwen4-35b-rtx3050.ps1 -Model "D:\Models\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
```

It keeps MoE expert weights in host memory (`-cmoe`), uses a 768 MiB GPU expert cache by
default, enables mmap-backed lazy loading, starts with a 2K context and 32-token physical
microbatches, and leaves the GPU layer count on automatic fit. Later GGUF shards are detected
and supplied automatically. The cache and context can be lowered:

```powershell
.\scripts\windows\launch-qwen4-35b-rtx3050.ps1 -Model "D:\Models\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" -MoeCacheMiB 512 -Context 1024 -MicroBatch 16
```

If the model pages heavily, the bottleneck is system RAM / storage, not merely the GPU cache.
A page file can prevent some allocation failures but cannot make a 32 GB model behave like
a 32 GB RAM machine. Smaller 3B–7B GGUF models remain the practical local-inference choice.

### Measure the MoE cache rather than guessing

The repository's cache tuner can benchmark cache size and CPU-miss sharing on Windows:

```powershell
.\scripts\windows\tune-rtx3050-moe-cache.ps1 -Model "D:\Models\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" -MaxCacheMiB 1024 -WarmModelMiB 4096
```

It launches several local test runs and saves traces / logs under
`%LOCALAPPDATA%\Betelgeuse\moe-cache-tune`. The warm-up is capped at 4 GiB by default so
the tuner does not read the entire multi-shard model into the Windows file cache. Close other
GPU-heavy applications first and do not use the computer for GPU workloads during calibration.
Treat the measured result as specific to that model, driver, workload and current machine state.

## Recommended starting workflow

Start with a small, ordinary GGUF model rather than the 35B MoE benchmark model.

```powershell
# Open the interactive hardware-aware picker
betelgeuse launch

# Or run a local GGUF file directly
betelgeuse run "D:\Models\your-model.gguf"

# Or serve it on localhost for an OpenAI-compatible client
betelgeuse serve "D:\Models\your-model.gguf"
```

The launch picker detects the GPU and system RAM and presents compatible configurations
where available. On a 6 GB card, treat any estimate as a starting point, not a benchmark
or guarantee. If the picker has no validated profile for the selected model, use the
generic GGUF path and reduce context / GPU offload until it runs reliably.

## Model and memory tuning

Use these as practical starting points, not hard compatibility promises:

- Prefer small quantized GGUF models (roughly 3B to 4B parameters at Q4) for a first run.
- A 7B-class Q4 model may work with partial CPU offload, but the usable GPU layer count
  depends on the exact architecture, quantization, context length, and free VRAM.
- Begin with a 2K to 4K context. Increase only after confirming that model load and a
  complete generation remain stable.
- Keep some VRAM free for the display and runtime. If initialization or generation runs
  out of memory, lower GPU offload first, then lower context.
- Close GPU-heavy applications while testing. Check actual usage with
  `nvidia-smi` in PowerShell if it is installed with the driver.
- Keep substantial free SSD space for model files and temporary downloads. The available
  50–100 GB is useful, but avoid keeping multiple large model snapshots unnecessarily.

For direct engine options, inspect the options supported by the installed build:

```powershell
bel-server --help
```

Use the installed build's own help output as authoritative; do not copy Linux shell scripts
or the RTX 3060 cache values from `scripts/qwen4/route-pipeline.sh` onto this Windows
6 GB system.

## Known limitations

- This profile has not been benchmarked on an RTX 3050 6 GB. No tokens-per-second figure
  or stable maximum context is claimed.
- The project's Qwen4 35B-A3B validated configurations require substantially more VRAM
  headroom and model-storage capacity than this profile provides.
- The Linux route-pipeline scripts use Bash and Linux-specific tooling and are not Windows
  launchers.
- Native Inkling execution and its Oracle are not included in the Windows GGUF packages.

For general memory troubleshooting, see [troubleshooting](troubleshooting.md). For the
project's measured model requirements, see [supported models](models.md).
