#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

SCORE_DIR="${CFG_OUTPUT_DIR:-results}/tobias/scorebigwig"
PEAK_DIR="${CFG_OUTPUT_DIR:-results}/peaks"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/tobias/bindetect"
mkdir -p "$OUTPUT_DIR"

GENOME="${CFG_GENOME_FASTA}"
MOTIF_DB="${CFG_TOBIAS_BINDETECT_MOTIF_DB}"
THREADS="${CFG_THREADS:-8}"
EXTRA="${CFG_TOBIAS_BINDETECT_EXTRA_ARGS:-}"
PEAKS="${PEAK_DIR}/consensus_peaks.bed"

[[ -n "${CFG_PEAKS_PEAK_FILE:-}" && -f "${CFG_PEAKS_PEAK_FILE:-}" ]] && PEAKS="${CFG_PEAKS_PEAK_FILE}"

echo "============================================"
echo "Step 6: TOBIAS BINDetect"
echo "  Motif DB: ${MOTIF_DB}"
echo "  Peaks:    ${PEAKS}"
echo "============================================"

# Collect all score bigwigs grouped by condition
declare -A COND_BWS
while IFS=$'\t' read -r sample_id condition r1 r2; do
    bw="${SCORE_DIR}/${sample_id}_footprint_scores.bw"
    [[ -f "$bw" ]] || { echo "WARN: Missing score BW for ${sample_id}"; continue; }
    COND_BWS[$condition]="${COND_BWS[$condition]:-} $bw"
done < <(tail -n +2 "${CFG_SAMPLES}")

echo "Conditions found: ${!COND_BWS[@]}"

# Run BINDetect per condition
for condition in "${!COND_BWS[@]}"; do
    bws=(${COND_BWS[$condition]})
    outdir="${OUTPUT_DIR}/${condition}"
    [[ -d "$outdir" && -f "${outdir}/bindetect_results.txt" ]] && { echo "[SKIP] ${condition}"; continue; }

    echo "BINDetect: ${condition} (${#bws[@]} replicates)..."
    mkdir -p "$outdir"

    # Build --signal args
    signal_args=""
    for bw in "${bws[@]}"; do
        signal_args="${signal_args} --signals ${bw}"
    done

    TOBIAS BINDetect \
        --motifs "$MOTIF_DB" \
        ${signal_args} \
        --genome "$GENOME" \
        --peaks "$PEAKS" \
        --outdir "$outdir" \
        --cores "$THREADS" \
        $EXTRA \
        2>&1 | tee "${outdir}/bindetect.log"

    # Count TFs with bound sites
    n_tfs=$(find "$outdir" -name "*_bound.bed" | wc -l)
    echo "  ${n_tfs} TFs with bound sites"
done

# Run differential BINDetect if comparisons defined
python3 "${SCRIPT_DIR}/run_differential_bindetect.py" --config "$CONFIG" 2>/dev/null || true

echo "BINDetect complete."
