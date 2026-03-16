#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

BINDETECT_DIR="${CFG_OUTPUT_DIR:-results}/tobias/bindetect"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/motifs"
mkdir -p "$OUTPUT_DIR"

GENOME="${CFG_GENOME_FASTA}"
MOTIF_SIZE="${CFG_MOTIF_ANALYSIS_SIZE:-200}"
THREADS="${CFG_THREADS:-8}"

ENABLED="${CFG_MOTIF_ANALYSIS_ENABLED:-true}"
[[ "$ENABLED" != "true" ]] && { echo "Motif analysis disabled in config."; exit 0; }

if ! command -v findMotifsGenome.pl &>/dev/null; then
    echo "ERROR: HOMER not found. Install: http://homer.ucsd.edu/homer/"
    exit 1
fi

echo "============================================"
echo "Step 8: HOMER Motif Enrichment"
echo "============================================"

# Find all bound BED files from BINDetect
for condition_dir in "${BINDETECT_DIR}"/*/; do
    condition=$(basename "$condition_dir")
    echo "--- Condition: ${condition} ---"

    # Get top TFs by number of bound sites
    for tf_dir in "${condition_dir}"/*/; do
        tf=$(basename "$tf_dir")
        bound_bed=$(find "$tf_dir" -name "*_bound.bed" 2>/dev/null | head -1)
        [[ -z "$bound_bed" || ! -f "$bound_bed" ]] && continue

        n_sites=$(wc -l < "$bound_bed")
        [[ "$n_sites" -lt 50 ]] && continue  # Skip TFs with too few sites

        motif_out="${OUTPUT_DIR}/${condition}/${tf}"
        [[ -d "$motif_out" && -f "${motif_out}/homerResults.html" ]] && continue

        echo "  ${tf} (${n_sites} sites)..."
        mkdir -p "$motif_out"
        findMotifsGenome.pl "$bound_bed" "$GENOME" "$motif_out" \
            -size "$MOTIF_SIZE" -p "$THREADS" \
            2>"${motif_out}/homer.log" || echo "    WARN: motif search had issues"
    done
done

echo "Motif enrichment complete. Results: ${OUTPUT_DIR}/"
