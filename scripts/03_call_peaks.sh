#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

BAM_DIR="${CFG_OUTPUT_DIR:-results}/filtered_bams"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/peaks"
mkdir -p "$OUTPUT_DIR"

PEAK_FILE="${CFG_PEAKS_PEAK_FILE:-}"
GSIZE="${CFG_PEAKS_MACS2_GENOME_SIZE:-mm}"
QVAL="${CFG_PEAKS_MACS2_QVALUE:-0.05}"
MACS2_SHIFT="${CFG_PEAKS_MACS2_SHIFT:--100}"
MACS2_EXTSIZE="${CFG_PEAKS_MACS2_EXTSIZE:-200}"
MACS2_KEEPDUP="${CFG_PEAKS_MACS2_KEEP_DUP:-all}"
MACS2_NOMODEL="${CFG_PEAKS_MACS2_NOMODEL:-true}"

# If user provided a peak file, just copy/link it and exit
if [[ -n "$PEAK_FILE" && -f "$PEAK_FILE" ]]; then
    echo "Using provided peak file: ${PEAK_FILE}"
    cp "$PEAK_FILE" "${OUTPUT_DIR}/consensus_peaks.bed"
    echo "Copied to ${OUTPUT_DIR}/consensus_peaks.bed"
    exit 0
fi

if ! command -v macs2 &>/dev/null; then
    echo "ERROR: macs2 not found and no peak file provided."
    echo "Install: pip install macs2  OR  conda install -c bioconda macs2"
    exit 1
fi

echo "============================================"
echo "Step 3: MACS2 Peak Calling"
echo "  Genome size: ${GSIZE}"
echo "============================================"

# Call peaks per sample
tail -n +2 "${CFG_SAMPLES}" | while IFS=$'\t' read -r sample_id condition r1 r2; do
    bam="${BAM_DIR}/${sample_id}.final.bam"
    [[ ! -f "$bam" ]] && { echo "WARN: Missing ${bam}"; continue; }
    echo "Calling peaks: ${sample_id}..."

    # Build model args
    MODEL_ARGS=""
    if [[ "$MACS2_NOMODEL" == "true" ]]; then
        MODEL_ARGS="--nomodel --shift $MACS2_SHIFT --extsize $MACS2_EXTSIZE"
    fi

    macs2 callpeak \
        -t "$bam" \
        -f BAMPE \
        -g "$GSIZE" \
        -q "$QVAL" \
        $MODEL_ARGS \
        --keep-dup "$MACS2_KEEPDUP" \
        -n "$sample_id" \
        --outdir "$OUTPUT_DIR" \
        2>"${OUTPUT_DIR}/${sample_id}_macs2.log"

    peaks=$(wc -l < "${OUTPUT_DIR}/${sample_id}_peaks.narrowPeak" 2>/dev/null || echo 0)
    echo "  ${peaks} peaks"
done

# Create consensus peaks (merge all individual peak files)
echo ""
echo "Creating consensus peak set..."
cat "${OUTPUT_DIR}"/*_peaks.narrowPeak 2>/dev/null | \
    sort -k1,1 -k2,2n | \
    bedtools merge -i - > "${OUTPUT_DIR}/consensus_peaks.bed"

n_consensus=$(wc -l < "${OUTPUT_DIR}/consensus_peaks.bed")
echo "Consensus peaks: ${n_consensus}"
echo "Peak calling complete."
