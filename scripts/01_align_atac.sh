#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Step 1: ATAC-seq Read Alignment (Bowtie2)
# =============================================================================
# ATAC-specific: -X 2000 for large fragment sizes, --no-mixed --no-discordant

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/alignment"
mkdir -p "$OUTPUT_DIR"

INDEX="${CFG_ALIGNMENT_INDEX}"
THREADS="${CFG_ALIGNMENT_THREADS:-8}"
EXTRA="${CFG_ALIGNMENT_EXTRA_ARGS:---very-sensitive -X 2000 --no-mixed --no-discordant}"

echo "============================================"
echo "Step 1: ATAC-seq Alignment"
echo "  Index:   ${INDEX}"
echo "  Threads: ${THREADS}"
echo "============================================"

tail -n +2 "${CFG_SAMPLES}" | while IFS=$'\t' read -r sample_id condition r1 r2; do
    out_bam="${OUTPUT_DIR}/${sample_id}.bam"
    [[ -f "$out_bam" ]] && { echo "[SKIP] ${sample_id}"; continue; }

    echo "Aligning ${sample_id}..."

    if [[ -n "$r2" && "$r2" != "" ]]; then
        bowtie2 ${EXTRA} -p "$THREADS" -x "$INDEX" \
            -1 "$r1" -2 "$r2" 2>"${OUTPUT_DIR}/${sample_id}_bowtie2.log" \
            | samtools view -@ "$THREADS" -bS - \
            | samtools sort -@ "$THREADS" -o "$out_bam"
    else
        bowtie2 ${EXTRA} -p "$THREADS" -x "$INDEX" \
            -U "$r1" 2>"${OUTPUT_DIR}/${sample_id}_bowtie2.log" \
            | samtools view -@ "$THREADS" -bS - \
            | samtools sort -@ "$THREADS" -o "$out_bam"
    fi

    samtools index "$out_bam"
    echo "  $(samtools view -c "$out_bam") reads -> ${out_bam}"
done

echo "Alignment complete."
