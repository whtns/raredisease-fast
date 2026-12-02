// raredisease-fast: multithreaded replacement for PICARD_MARKDUPLICATES in
// ALIGN_BWA_BWAMEM2_BWAMEME (Picard took 8-11 h per 30x WGS sample, single-threaded).
// Same inputs and emits as the nf-core picard module, so the subworkflow only swaps
// the include. Input is the coordinate-sorted merged BAM. The metrics file is
// sambamba's log (MultiQC does not parse it; that input is optional there).
process SAMBAMBA_MARKDUP {
    tag "${meta.id}"
    label 'process_medium'

    container "quay.io/biocontainers/sambamba:1.0.1--he614052_4"

    input:
    tuple val(meta), path(reads)
    tuple val(meta2), path(fasta)
    tuple val(meta3), path(fai)

    output:
    tuple val(meta), path("*.bam"), emit: bam, optional: true
    tuple val(meta), path("*.bai"), emit: bai, optional: true
    tuple val(meta), path("*.cram"), emit: cram, optional: true
    tuple val(meta), path("*.metrics.txt"), emit: metrics
    tuple val("${task.process}"), val('sambamba'), eval("sambamba --version 2>&1 | sed -n 's/^sambamba \\([0-9.]*\\).*/\\1/p' | head -1"), topic: versions, emit: versions_sambamba

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    if ("${reads}" == "${prefix}.bam") {
        error("Input and output names are the same, use \"task.ext.prefix\" to disambiguate!")
    }
    """
    mkdir -p tmp
    sambamba markdup \\
        ${args} \\
        -t ${task.cpus} \\
        --tmpdir=tmp \\
        ${reads} \\
        ${prefix}.bam \\
        2> ${prefix}.metrics.txt \\
        || { cat ${prefix}.metrics.txt >&2; exit 1; }
    rm -rf tmp
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.bam ${prefix}.bam.bai ${prefix}.metrics.txt
    """
}
