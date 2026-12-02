#!/bin/bash
# Build the task images raredisease-fast needs (Apptainer). Rerunnable: existing images kept.
#   IMAGES_DIR=/path/to/images bash talos-fast/build_images.sh      (or sbatch it; ~5 min)
#   bwa-mem3_0.18.0_samtools_1.25.sif  BWAMEM2_MEM: bwa-mem3 | samtools sort. bwa-mem3 0.18.0
#                                      needs htslib 1.25 (stock module: 1.22.1). Pass its path
#                                      as --bwamem3_container.
#   sambamba_1.0.1.sif                 optional local copy of the MARKDUPLICATES image
#                                      (quay.io/biocontainers/sambamba:1.0.1--he614052_4, which
#                                      Nextflow otherwise pulls itself).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
P="${IMAGES_DIR:?set IMAGES_DIR}"
mkdir -p "$P"; cd "$P"
export APPTAINER_TMPDIR="${APPTAINER_TMPDIR:-${TMPDIR:-/tmp}/rd_fast_$$}"; mkdir -p "$APPTAINER_TMPDIR"
B=bwa-mem3_0.18.0_samtools_1.25.sif
[[ -s $B ]] || { apptainer build --fakeroot "$B.part" "$HERE/images/bwa-mem3_samtools.def" \
                 || apptainer build "$B.part" "$HERE/images/bwa-mem3_samtools.def"; mv "$B.part" "$B"; }
S=sambamba_1.0.1.sif
[[ -s $S ]] || { apptainer pull --name "$S.part" docker://quay.io/biocontainers/sambamba:1.0.1--he614052_4; mv "$S.part" "$S"; }
apptainer exec "$B" bash -c 'bwa-mem3 version | head -1; samtools --version | head -1'
apptainer exec "$S" sambamba --version 2>&1 | sed -n 2p || true
