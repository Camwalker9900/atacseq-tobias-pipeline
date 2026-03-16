#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG=""
while [[ $# -gt 0 ]]; do case "$1" in --config) CONFIG="$2"; shift 2 ;; *) exit 1 ;; esac; done
eval "$(python3 "${SCRIPT_DIR}/parse_config.py" "$CONFIG")"

ALIGN_DIR="${CFG_OUTPUT_DIR:-results}/alignment"
OUTPUT_DIR="${CFG_OUTPUT_DIR:-results}/filtered_bams"
mkdir -p "$OUTPUT_DIR"

MAPQ="${CFG_FILTERING_MAPQ_THRESHOLD:-20}"
THREADS="${CFG_ALIGNMENT_THREADS:-8}"
TN5_SHIFT="${CFG_FILTERING_TN5_SHIFT:-true}"
MAX_FRAG="${CFG_FILTERING_MAX_FRAGMENT_SIZE:-150}"
BLACKLIST="${CFG_GENOME_BLACKLIST:-}"
REMOVE_DUPS="${CFG_FILTERING_REMOVE_DUPLICATES:-true}"
REMOVE_MITO="${CFG_FILTERING_REMOVE_MITOCHONDRIAL:-true}"
REMOVE_UNPLACED="${CFG_FILTERING_REMOVE_UNPLACED:-true}"

echo "============================================"
echo "Step 2: ATAC BAM Processing"
echo "  MAPQ >= ${MAPQ} | Tn5 shift: ${TN5_SHIFT}"
echo "  Max fragment: ${MAX_FRAG}bp (0=all)"
echo "  Remove mito: ${REMOVE_MITO} | Remove unplaced: ${REMOVE_UNPLACED}"
echo "  Remove duplicates: ${REMOVE_DUPS}"
echo "============================================"

tail -n +2 "${CFG_SAMPLES}" | while IFS=$'\t' read -r sample_id condition r1 r2; do
    in_bam="${ALIGN_DIR}/${sample_id}.bam"
    [[ ! -f "$in_bam" ]] && { echo "WARN: Missing ${in_bam}"; continue; }
    out_bam="${OUTPUT_DIR}/${sample_id}.final.bam"
    [[ -f "$out_bam" ]] && { echo "[SKIP] ${sample_id}"; continue; }
    echo "--- ${sample_id} ---"

    # MAPQ filter + remove unmapped/secondary/supplementary/dup-flagged/vendor-fail
    tmp="${OUTPUT_DIR}/${sample_id}.tmp.bam"
    samtools view -@ "$THREADS" -b -q "$MAPQ" -F 1804 "$in_bam" > "$tmp"

    # Remove mito + unplaced (conditional on config)
    tmp2="${OUTPUT_DIR}/${sample_id}.tmp2.bam"
    samtools index "$tmp"

    # Build chromosome filter pattern based on config
    AWK_FILTER='$1 != "*"'
    if [[ "$REMOVE_MITO" == "true" ]]; then
        AWK_FILTER="${AWK_FILTER} && \$1 !~ /chrM|MT/"
    fi
    if [[ "$REMOVE_UNPLACED" == "true" ]]; then
        AWK_FILTER="${AWK_FILTER} && \$1 !~ /NT_|NW_|_random|_alt|chrUn/"
    fi

    chroms=$(samtools idxstat "$tmp" | awk "${AWK_FILTER} {print \$1}" | tr '\n' ' ')
    if [[ -z "${chroms// /}" ]]; then
        echo "  WARN: No chromosomes passed filter — keeping all reads"
        mv "$tmp" "$tmp2"
    else
        samtools view -@ "$THREADS" -b "$tmp" $chroms > "$tmp2"
    fi
    rm -f "$tmp" "${tmp}.bai" "${tmp%.bam}.bam.bai"

    # Blacklist
    if [[ -n "$BLACKLIST" && -f "$BLACKLIST" ]]; then
        tmp3="${OUTPUT_DIR}/${sample_id}.tmp3.bam"
        bedtools intersect -v -abam "$tmp2" -b "$BLACKLIST" > "$tmp3"
        mv "$tmp3" "$tmp2"
    fi

    # Sort + dedup (conditional on config)
    samtools sort -@ "$THREADS" -o "${tmp2%.bam}.s.bam" "$tmp2"; mv "${tmp2%.bam}.s.bam" "$tmp2"
    dedup="${OUTPUT_DIR}/${sample_id}.dedup.bam"
    if [[ "$REMOVE_DUPS" == "true" ]]; then
        if command -v picard &>/dev/null; then
            picard MarkDuplicates I="$tmp2" O="$dedup" \
                M="${OUTPUT_DIR}/${sample_id}.metrics.txt" \
                REMOVE_DUPLICATES=true VALIDATION_STRINGENCY=LENIENT 2>/dev/null
        else
            samtools sort -@ "$THREADS" -n -o "${tmp2%.bam}.namesort.bam" "$tmp2"
            samtools fixmate -@ "$THREADS" -m "${tmp2%.bam}.namesort.bam" - \
                | samtools sort -@ "$THREADS" - \
                | samtools markdup -@ "$THREADS" -r - "$dedup"
            rm -f "${tmp2%.bam}.namesort.bam"
        fi
        rm "$tmp2"
    else
        mv "$tmp2" "$dedup"
    fi

    # Tn5 shift
    if [[ "$TN5_SHIFT" == "true" ]]; then
        echo "  Applying Tn5 offset (+4/-5)..."
        python3 "${SCRIPT_DIR}/tn5_shift.py" "$dedup" "${dedup%.bam}.shifted.bam"
        mv "${dedup%.bam}.shifted.bam" "$dedup"
    fi

    # Fragment size filter
    if [[ "$MAX_FRAG" -gt 0 && "$MAX_FRAG" != "0" ]]; then
        echo "  Filtering fragments <= ${MAX_FRAG}bp..."
        samtools view -@ "$THREADS" -h "$dedup" | \
            awk -v maxfrag="$MAX_FRAG" 'BEGIN{OFS="\t"} /^@/{print; next} {frag=$9; if(frag<0) frag=-frag; if(frag<=maxfrag || frag==0) print}' | \
            samtools view -@ "$THREADS" -b - > "$out_bam"
        rm "$dedup"
    else
        mv "$dedup" "$out_bam"
    fi

    samtools index "$out_bam"
    echo "  Final: $(samtools view -c "$out_bam") reads"
done

echo "BAM processing complete."
