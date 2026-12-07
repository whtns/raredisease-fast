# raredisease-fast

This is [nf-core/raredisease](https://github.com/nf-core/raredisease) **3.1.2** with faster alignment and duplicate marking, for calls-only runs: small variants from DeepVariant + GLnexus, used as [Talos](https://github.com/populationgenomics/talos) input.

The branch `fast` is upstream tag `3.1.2` plus the changes below. The diff against `3.1.2` is the whole patch.

| process | stock 3.1.2 | fast |
|---|---|---|
| `BWAMEM2_MEM` | bwa-mem2 2.3 | [bwa-mem3](https://github.com/fg-labs/bwa-mem3) 0.18.0, `--compat=bwa-mem2` |
| `MARKDUPLICATES` (main alignment) | Picard MarkDuplicates 3.4.0 | `sambamba markdup` 1.0.1, multithreaded (`modules/local/sambamba_markdup`) |
| `SAMTOOLS_MERGE` | 4 h first attempt | starts at 12 h (`fast.config`) |
| Picard WGS/Multiple metrics, `TIDDIT_COV` | run | `ext.when = false`: they feed only MultiQC (`fast.config`) |

**Changed files:**
- `modules/nf-core/bwamem2/mem/main.nf`: binary, container and version line. This module is also used for MT alignment, so MT runs bwa-mem3 too.
- `modules/local/sambamba_markdup/main.nf` (new). It has the same inputs and emits as the nf-core Picard module, so only the include in `subworkflows/local/align_bwa_bwamem2_bwameme/main.nf` changes.
- `talos-fast/`: config, image recipe, this README.

Nothing else is changed: the `aligner: bwamem2` parameter, the bwa-mem2 index (bwa-mem3 reads it as is), DeepVariant, GLnexus and everything downstream.

## Use
```bash
IMAGES_DIR=/path/to/images bash talos-fast/build_images.sh   # bwa-mem3 + samtools image (Apptainer)
nextflow run <this repo>/main.nf -profile <yours> \
    -c talos-fast/fast.config \
    --bwamem3_container /path/to/images/bwa-mem3_0.18.0_samtools_1.25.sif \
    --aligner bwamem2 --variant_caller deepvariant ...
```
- **bwa-mem3 image:** no published image has both bwa-mem3 and samtools, so `build_images.sh` builds one from bioconda (`images/bwa-mem3_samtools.def`). bwa-mem3 0.18.0 needs htslib 1.25, so the image carries samtools/htslib 1.25.
- **sambamba image:** sambamba uses `quay.io/biocontainers/sambamba:1.0.1--he614052_4` by default.
- **CPU:** bwa-mem3 needs AVX2 (Haswell or Zen and later) and picks AVX-512 at run time where it is available.

## Optional: GPU DeepVariant with CPU fallback (`talos-fast/gpu_deepvariant.config`)
**Measured gain is modest; CPU is the recommended default.** On a 3-sample exome (32 CPUs + 1 GPU per task):

| per sample | CPU | GPU | change |
|---|---|---|---|
| DeepVariant total | 14.8–18.0 min (mean 16.7) | 10.2–11.2 min (mean 10.6) | −36% (1.6x) |
| `call_variants` (the only GPU stage) | 4.5–7.1 min (mean 5.6) | 1.4–1.5 min | −74% (3.9x) |
| `make_examples` (CPU in both) | 8.6–9.9 min | 7.3–8.3 min | node hardware |

- Calls: genotypes 99.99% identical to the CPU run.
- `make_examples` stays on CPU and is ~70% of DeepVariant time with a GPU, which caps the gain.
- For a 30x WGS trio this projects to roughly 0.5–1.2 h off an ~8.3 h run (not measured), often less than the wait for a GPU node. Use it when GPU nodes are idle.

Pass it after `fast.config`, and set the cluster options for both attempts:
```bash
-c talos-fast/gpu_deepvariant.config \
  --deepvariant_gpu_cluster_options '-A <gpu account> -p gpu --gres=gpu:1' \
  --deepvariant_cpu_cluster_options '-A <account> -p <cpu partition>'
```
- **First try:** DeepVariant 1.9.0 (same version and model as stock) runs from the `-gpu` image with `--nv` on a GPU node. `call_variants` runs on the GPU; `make_examples` stays on the CPUs.
- **Fallback:** the task goes to the CPU options if the GPU attempt **fails**, or if it **waits in the queue** longer than `--deepvariant_gpu_max_queue` (default `2h`; Nextflow `maxSubmitAwait`).
- **Tested on Slurm** (2026-12-02, Nextflow 25.10.7) with a stub task under the same process name:

  | case | outcome |
  |---|---|
  | normal | ran on a GPU node (A30, V100), GPU visible |
  | forced failure | the retry ran on the CPU partition |
  | GPU job held past the limit | cancelled and resubmitted to the CPU partition |

- **Nextflow behaviours this relies on:**
  - A task's `container` is fixed when the task is created, so it is not re-evaluated on retry. Every attempt therefore uses the GPU image. It runs on CPU when no GPU is visible, so the fallback may be slower than the CPU image.
  - A `maxSubmitAwait` timeout resubmits the task without incrementing `task.attempt`; only `task.submitAttempt` increases. The GPU condition is therefore `task.attempt == 1 && task.submitAttempt == 1`. Testing `task.attempt` alone would requeue on the GPU indefinitely.

## Benchmark (2026-12)

### Why: where stock 3.1.2 spent its time on two 30x WGS runs
| run | wall | slowest MarkDuplicates | slowest DeepVariant | slowest bwa-mem2 shard |
|---|---|---|---|---|
| WGS duo | 34.4 h (with resource retries) | 11.5 h | 7.1 h | 1.9 h |
| WGS trio | 15.7 h | 7.9 h | 2.8 h | 4.3 h |

### WES trio: same FASTQs, stock against fast
150 bp PE, Agilent SureSelect V6, `analysis_type: wes`, 100 bp bait padding.

**Calls:** PASS/unfiltered ALT sites in the joint VCF, keyed CHROM:POS:REF:ALT.

| | stock | fast |
|---|---|---|
| sites | 113,422 | 113,418 |
| shared | 113,409 (99.98% of union) | |
| genotypes identical at shared sites (3 samples) | **99.97%** | |

**Duplicates:** sambamba and Picard flagged identical counts in all 3 samples (30.9 M, 42.9 M and 51.7 M reads).

**Positive control:** a known compound-heterozygous splice pair was called with identical genotypes in both runs.

**Time:**
| task | stock | fast | speedup |
|---|---|---|---|
| alignment, per sample | 30–38 min | 7–10 min | about 4x |
| duplicate marking, per sample | 28–44 min | 4–7 min | about 7x |
| end to end | about 2 h | 66 min | about 1.8x |

### WGS trio: same input, stock against fast
30x, spring-compressed FASTQ, `analysis_type: wgs` (MT calling included).

**Calls:** same keying as the exome.

| | stock | fast |
|---|---|---|
| sites | 6,899,505 | 6,899,442 |
| shared | 6,897,126 (99.93% of union) | |
| genotypes identical at shared sites (3 samples) | **99.966%** | |
| MT VCF records | 91 | 91 |

**Time:**
| task | stock | fast |
|---|---|---|
| duplicate marking, per sample | 4.8–7.9 h | 24–50 min |
| alignment shards | 51 min – 4.3 h | 17 min – 1.4 h |
| merge, per sample | 1.7–2.9 h | 1.3–1.7 h |
| DeepVariant (CPU), per sample | 1.5–2.8 h | 1.5–4.2 h (node variance) |
| end to end | 15.7 h | **8.3 h** (about 1.9x) |

DeepVariant is now the longest step. The GPU option above shortens it by about a third (exome measurement), not enough to change the end-to-end picture much.

## Caveats
- **bwa-mem3 version:** it is 0.x and releases every 1–2 weeks, and it has shipped breaking changes in minor versions (0.17: `XA:Z` became `XB:Z` under `-u`). Pin the image, and re-run a concordance check before bumping.
- **Duplicate sets:** sambamba and Picard can differ in optical-duplicate handling. With identical alignments they gave identical counts here.
- **Scope:** this is a calls-only setup. Modules this repo turns off, and subworkflows a calls-only run skips (SV, repeats, annotation), were not tested.

## License
MIT, as upstream (see `LICENSE`). Upstream credits are in `CITATIONS.md`.
