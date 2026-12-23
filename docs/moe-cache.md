# MoE cache

When the experts of MoE layers stay in host memory (`-cmoe`, `-ncmoe`, `-ot`), the MoE cache keeps the most used ones in device memory for small batches (decode, speculative decoding). Large batches still upload the experts they use.

| Argument | |
|---|---|
| `--moe-cache-mib N` | cache size in MiB, split among the GPUs like the layers (default: 0, disabled) |
| `--moe-cache-cpu-share F` | share of the cache misses computed on the CPU from the host experts instead of uploaded, once the cache is full (default: 0) |

The cache hits run on the device. With `--moe-cache-cpu-share F` the CPU computes a share `F` of the misses while the device computes the hits and uploads the other misses into the cache. This is faster when the CPU reads the host experts faster than the device can upload them, for example with fast RAM, a PCIe 4 link or experts that are not in pinned memory. The host experts are pinned with `-lm none`, `-lm mlock` and `-lm dio`, unless `--no-host`, but not when they are mmap'd (the default). The device uploads pinned experts at the full speed of the link, so the CPU share often does not help then. Until the cache is full every miss is uploaded, so the cache fills as fast as without the CPU share. The best share depends on the machine, the model and the cache size.

## Windows and low-VRAM systems

On a constrained NVIDIA card, keep the experts in host memory and give the GPU cache an
explicit budget. For example, the Windows RTX 3050 profile starts Qwen4 with:

```powershell
.\scripts\windows\launch-qwen4-35b-rtx3050.ps1 -Model "D:\Models\model-00001-of-00002.gguf"
```

The launcher uses `-cmoe`, a 768 MiB MoE cache, mmap-backed weights, lazy loading, Q8_0
KV, a 2K context and a small physical microbatch. The cache size is only a conservative starting
point; it is not a claim that Qwen4-35B-A3B fits smoothly in 6 GB VRAM / 24 GB RAM. Windows
uses the generic mapped-host-expert path. The optional POSIX buffered-`pread` path is not
available on Windows.

The tuning script supports Windows process groups and can cap file-cache warm-up:

```powershell
.\scripts\windows\tune-rtx3050-moe-cache.ps1 -Model "D:\Models\model-00001-of-00002.gguf" -MaxCacheMiB 1024 -WarmModelMiB 4096
```

`--warm-mib N` limits how much model data the tuner reads into the OS file cache before its
calibration runs. This is useful when the model is larger than installed RAM. `--warm-mib 0`
skips pre-reading; omitting the option preserves the original full-model warm-up behavior.
The maximum cache budget now also caps the tuner's large calibration run.

## Picking the arguments

Put the script in front of your server command:

```bash
python3 scripts/moe-cache-tune.py -- build/bin/llama-server -m model.gguf -cmoe -t 8 -c 32768
```

It starts the server 6 times, at two cache sizes × shares 0, 0.5 and 0.95, and times the generation of a few thousand tokens. That takes a few minutes, mostly model loading.

From these runs it fits the upload and CPU speeds of the machine, then replays the routing of all the runs through a copy of the cache logic for other sizes and shares. It prints the measured speeds, the predicted t/s and the recommended arguments: the lowest share within 5% of the fastest.

- **Server command:** keep your own arguments (`-t`, `-c`, expert placement, load mode); the speeds and the free device memory depend on them.
- **`--max-mib N`:** caps both calibration and prediction cache sizes below what fits on the device. The runs in `--out` are reused while the command stays the same, so trying another value is instant.
- **`--warm-mib N`:** limits initial file-cache warm-up. Use a small value or 0 on machines whose RAM is smaller than the model files.
- **`--markdown`:** prints Markdown tables to paste in a PR.
