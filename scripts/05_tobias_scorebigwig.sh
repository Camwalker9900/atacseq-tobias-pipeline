#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

ATACORR_DIR="${CFG_OUTPUT_DIR:-results}/tobias/atacorrect"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/tobias/scorebigwig"
mkdir -p "$OUTPUT_DIR"

THREADS="${CFG_THREADS:-8}"
EXTRA="${CFG_TOBIAS_SCOREBIGWIG_EXTRA_ARGS:-}"
PEAKS="${CFG_OUTPUT_DIR:-results}/peaks/consensus_peaks.bed"

# Use provided peak file if configured
[[ -n "${CFG_PEAKS_PEAK_FILE:-}" && -f "${CFG_PEAKS_PEAK_FILE:-}" ]] && PEAKS="${CFG_PEAKS_PEAK_FILE}"

echo "============================================"
echo "Step 5: TOBIAS ScoreBigwig"
echo "  Peaks: ${PEAKS}"
echo "============================================"

tail -n +2 "${CFG_SAMPLES}" | while IFS=$'\t' read -r sample_id condition r1 r2; do
    # Find the corrected bigwig from ATACorrect output
    corrected_bw=$(find "${ATACORR_DIR}/${sample_id}" -name "*_corrected.bw" 2>/dev/null | head -1)
    [[ -z "$corrected_bw" ]] && { echo "WARN: No corrected BW for ${sample_id}"; continue; }

    score_bw="${OUTPUT_DIR}/${sample_id}_footprint_scores.bw"
    [[ -f "$score_bw" ]] && { echo "[SKIP] ${sample_id}"; continue; }

    echo "ScoreBigwig: ${sample_id}..."

    TOBIAS ScoreBigwig \
        --signal "$corrected_bw" \
        --regions "$PEAKS" \
        --output "$score_bw" \
        --cores "$THREADS" \
        $EXTRA \
        2>&1 | tee "${OUTPUT_DIR}/${sample_id}_score.log"

    echo "  Done: ${score_bw}"
done

echo "ScoreBigwig complete."
