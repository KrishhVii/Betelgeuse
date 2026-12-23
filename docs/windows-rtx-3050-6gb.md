# Windows profile: RTX 3050 6 GB + 24 GB system RAM

This guide separates the repository's native `bel-server` profile from the user's
known-good RustingStrata runtime profile. They are different command-line interfaces and
must not have their cache flags silently translated between them.

## Hardware and validation scope

- The RTX 3050 6 GB is Ampere SM86. The Windows CMake preset targets SM86 CUDA and enables
  AVX2/BMI2 CPU kernels.
- Windows, the desktop compositor, CUDA context, model layers and KV cache share the 6 GB
  VRAM budget. Keep real headroom; do not assume all 6 GB is available to inference.
- AtomicChat Qwen4-35B-A3B AD-IQ2_XS is a two-file model. Keep both files from the same
  Hugging Face revision in one directory. The RustingStrata profile below passes shard 1
  exactly as in the supplied working command and checks that shard 2 is present.
- The performance numbers documented below are user-reported measurements for the
  calibrated RustingStrata setup. They are not CI measurements and have not been
  independently reproduced by this repository's Windows build workflow.

## Build Betelgeuse's native Windows CUDA engine

Install Visual Studio 2022 with Desktop development with C++, CMake, Ninja and a compatible
CUDA Toolkit, then run from the repository root:

```powershell
.\scripts\windows\build-rtx3050.ps1 -Jobs 4
```

For a clean configure, add `-Clean`. Manual equivalent from a VS 2022 Developer PowerShell:

```powershell
cmake --preset x64-windows-msvc-cuda-sm86-release
cmake --build build-x64-windows-msvc-cuda-sm86-release --config Release --parallel 4 --target bel-server bel-cli
```

The preset enables CUDA, FlashAttention and CUDA graphs for SM86, plus AVX2/BMI2 CPU
kernels. It disables the Linux-only Inkling engine. The Windows CI workflow compiles the
native `bel-server` and `bel-cli` targets and parses the PowerShell launch scripts.

## Calibrated RustingStrata Qwen4 profile

The supplied working command uses RustingStrata, not the native `bel-server` interface.
Use the dedicated launcher so that Betelgeuse's native KV flags are not substituted for
RustingStrata's `turbo4` mode.

```powershell
.\scripts\windows\launch-rustingstrata-qwen4-35b-rtx3050.ps1 -Model "C:\models\qwen4\Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf"
```

Pass `-RuntimePath` if the executable is not on PATH:

```powershell
.\scripts\windows\launch-rustingstrata-qwen4-35b-rtx3050.ps1 -RuntimePath "C:\path\to\rustingstrata.exe" -Model "C:\models\qwen4\Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf"
```

The launcher preserves the exact supplied runtime options:

| Setting | Value |
|---|---:|
| Context | 131072 (128K) |
| KV mode | `turbo4` |
| GPU | enabled |
| Speculative decoding | `ngram-mod` |
| Alias | `qwen4` |
| Address | `127.0.0.1:8080` |

The matching calibrated sample was reported with chunk size 4096, MTP 0, short 129,
and the runtime's default 4 threads. Its reported result was **28.3 tok/s decode** and
**427 tok/s prefill**. Those calibration details are recorded by the launcher, but the
launcher does not invent additional command-line flags for them because their exact
RustingStrata option spellings were not included in the supplied command.

The script intentionally does not map `turbo4` to `Q4_0`, `Q8_0`, or Betelgeuse's
`--cache-type-k/--cache-type-v` options. It also does not append a guessed `--ple`
argument: it follows the exact known-good invocation, passing shard 1 and checking that
the companion shard exists.

## Native Betelgeuse launcher (separate runtime)

For ordinary GGUF models using Betelgeuse's own `bel-server`, use:

```powershell
.\scripts\windows\launch-rtx3050.ps1 -Model "D:\Models\your-model.gguf"
```

This is a separate generic profile with native Betelgeuse options. It does not reproduce
the RustingStrata 128K `turbo4` configuration.

The native experimental Qwen4 launcher
(`launch-qwen4-35b-rtx3050.ps1`) remains a distinct fallback profile. Its Q8_0 KV,
MoE-cache and fit controls are not interchangeable with RustingStrata settings.

## Local validation

The Windows GitHub Actions workflow compiles the native SM86 CUDA targets and performs
static PowerShell parser checks. It does not execute RustingStrata, load the multi-shard
model, or reproduce the user's GPU benchmark. Those hardware checks require the user's
Windows machine, runtime binary, model files and driver.

For native engine options, inspect `bel-server --help`. For the RustingStrata profile,
the supplied runtime command is the source of truth.
