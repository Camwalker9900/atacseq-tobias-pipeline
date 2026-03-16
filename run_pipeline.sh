#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# ATAC-seq TOBIAS Footprinting Pipeline — Master Runner
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
STEPS="all"
DRY_RUN=false

usage() {
    cat <<EOF
Usage: $(basename "$0") --config <config.yaml> [OPTIONS]

Options:
  --config <file>     Path to config YAML (required)
  --steps <list>      Comma-separated steps to run (default: all)
                      Options: align,bam,peaks,atacorrect,score,bindetect,qc,motifs
  --dry-run           Print commands without executing
  -h, --help          Show this help
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --config)   CONFIG="$2"; shift 2 ;;
        --steps)    STEPS="$2"; shift 2 ;;
        --dry-run)  DRY_RUN=true; shift ;;
        -h|--help)  usage ;;
        *)          echo "Unknown option: $1"; usage ;;
    esac
done

[[ -z "$CONFIG" ]] && { echo "Error: --config is required"; usage; }
[[ ! -f "$CONFIG" ]] && { echo "Error: config not found: $CONFIG"; exit 1; }

eval "$(python3 "${SCRIPT_DIR}/scripts/parse_config.py" "$CONFIG")"

OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}"
LOG_DIR="${OUTPUT_DIR}/logs"
mkdir -p "$LOG_DIR"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }
run_step() {
    local name="$1"; shift
    log "===== Starting: $name ====="
    if $DRY_RUN; then echo "  [DRY RUN] $*"
    else "$@" 2>&1 | tee "${LOG_DIR}/${name}.log"; fi
    log "===== Finished: $name ====="
}
should_run() { [[ "$STEPS" == "all" ]] || echo ",$STEPS," | grep -q ",$1,"; }

if should_run "align"; then
    run_step "01_align" bash "${SCRIPT_DIR}/scripts/01_align_atac.sh" --config "$CONFIG"
fi

if should_run "bam"; then
    run_step "02_bam" bash "${SCRIPT_DIR}/scripts/02_process_bam_atac.sh" --config "$CONFIG"
fi

if should_run "peaks"; then
    run_step "03_peaks" bash "${SCRIPT_DIR}/scripts/03_call_peaks.sh" --config "$CONFIG"
fi

if should_run "atacorrect"; then
    run_step "04_atacorrect" bash "${SCRIPT_DIR}/scripts/04_tobias_atacorrect.sh" --config "$CONFIG"
fi

if should_run "score"; then
    run_step "05_score" bash "${SCRIPT_DIR}/scripts/05_tobias_scorebigwig.sh" --config "$CONFIG"
fi

if should_run "bindetect"; then
    run_step "06_bindetect" bash "${SCRIPT_DIR}/scripts/06_tobias_bindetect.sh" --config "$CONFIG"
fi

if should_run "qc"; then
    run_step "07_qc" python3 "${SCRIPT_DIR}/scripts/07_qc_metrics.py" --config "$CONFIG"
fi

if should_run "motifs"; then
    run_step "08_motifs" bash "${SCRIPT_DIR}/scripts/08_motif_enrichment.sh" --config "$CONFIG"
fi

log "Pipeline complete. Results in: ${OUTPUT_DIR}/"
