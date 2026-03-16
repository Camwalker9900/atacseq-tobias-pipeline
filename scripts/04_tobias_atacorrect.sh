#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

BAM_DIR="${CFG_OUTPUT_DIR:-results}/filtered_bams"
PEAK_DIR="${CFG_OUTPUT_DIR:-results}/peaks"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/tobias/atacorrect"
mkdir -p "$OUTPUT_DIR"

GENOME="${CFG_GENOME_FASTA}"
PEAKS="${PEAK_DIR}/consensus_peaks.bed"
SPLIT="${CFG_TOBIAS_ATACORRECT_SPLIT:-10}"
THREADS="${CFG_THREADS:-8}"
EXTRA="${CFG_TOBIAS_ATACORRECT_EXTRA_ARGS:-}"

# Use provided peak file if it exists
[[ -n "${CFG_PEAKS_PEAK_FILE:-}" && -f "${CFG_PEAKS_PEAK_FILE:-}" ]] && PEAKS="${CFG_PEAKS_PEAK_FILE}"

echo "============================================"
echo "Step 4: TOBIAS ATACorrect"
echo "  Genome: ${GENOME}"
echo "  Peaks:  ${PEAKS}"
echo "============================================"

if ! command -v TOBIAS &>/dev/null; then
    echo "ERROR: TOBIAS not found. Install: pip install tobias"
    exit 1
fi

tail -n +2 "${CFG_SAMPLES}" | while IFS=$'\t' read -r sample_id condition r1 r2; do
    bam="${BAM_DIR}/${sample_id}.final.bam"
    [[ ! -f "$bam" ]] && { echo "WARN: Missing ${bam}"; continue; }

    outdir="${OUTPUT_DIR}/${sample_id}"
    corrected_bw="${outdir}/${sample_id}_corrected.bw"
    [[ -f "$corrected_bw" ]] && { echo "[SKIP] ${sample_id}"; continue; }

    echo "ATACorrect: ${sample_id}..."
    mkdir -p "$outdir"

    TOBIAS ATACorrect \
        --bam "$bam" \
        --genome "$GENOME" \
        --peaks "$PEAKS" \
        --outdir "$outdir" \
        --prefix "$sample_id" \
        --cores "$THREADS" \
        $EXTRA \
        2>&1 | tee "${outdir}/atacorrect.log"

    echo "  Done: ${outdir}/"
done

echo "ATACorrect complete."
