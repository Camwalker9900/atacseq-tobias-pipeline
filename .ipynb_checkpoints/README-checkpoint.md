# ATAC-seq TOBIAS Footprinting Pipeline

A reproducible ATAC-seq analysis pipeline using [TOBIAS](https://github.com/loosolab/TOBIAS) for transcription factor footprinting, with downstream motif enrichment and differential binding analysis.

## Overview

```
FASTQ → Alignment (Bowtie2) → BAM Processing (Tn5 shift) → TOBIAS ATACorrect → ScoreBigwig → BINDetect → QC → Motif Analysis
```

This pipeline handles:
- Read alignment with ATAC-seq-specific parameters
- Tn5 transposase offset correction (+4/-5 bp)
- Fragment size filtering and nucleosome-free region (NFR) extraction
- TOBIAS bias correction (ATACorrect)
- Footprint scoring (ScoreBigwig)
- Differential TF binding detection (BINDetect)
- QC metrics including TSS enrichment and fragment size distributions
- Motif enrichment analysis with HOMER

## Requirements

### Software
- **Bowtie2** (≥2.4) — read alignment
- **samtools** (≥1.9) — BAM processing (note: v1.9 requires temp files, not piping)
- **Picard** or **sambamba** — duplicate marking
- **TOBIAS** (≥0.14) — footprinting (note: v0.8.0 does not support `--naming` flag)
- **HOMER** — motif analysis (optional)
- **bedtools** (≥2.29) — interval operations
- **deeptools** (≥3.5) — signal visualization (optional)
- **Python** (≥3.8) with packages: `pandas`, `numpy`, `matplotlib`, `pyyaml`
- **pysam** (≥0.20) — for Tn5 offset correction

### Reference Files
- Reference genome FASTA (Bowtie2-indexed)
- Chromosome sizes file
- Peak file (BED) — consensus ATAC peaks from MACS2 or other caller
- Motif database (JASPAR format) for BINDetect

## Quick Start

### 1. Clone and configure

```bash
git clone https://github.com/YOUR_USERNAME/atacseq-tobias-pipeline.git
cd atacseq-tobias-pipeline
cp config/config.yaml.example config/config.yaml
# Edit config.yaml with your paths and sample info
```

### 2. Set up your sample sheet

Edit `config/samples.tsv`:

```
sample_id    condition    fastq_r1                    fastq_r2
M408_DMSO    DMSO         /path/to/M408_DMSO_R1.fq    /path/to/M408_DMSO_R2.fq
M408_TAK     TAK981       /path/to/M408_TAK_R1.fq     /path/to/M408_TAK_R2.fq
M1196_DMSO   DMSO         /path/to/M1196_DMSO_R1.fq   /path/to/M1196_DMSO_R2.fq
M1196_TAK    TAK981       /path/to/M1196_TAK_R1.fq    /path/to/M1196_TAK_R2.fq
```

### 3. Run the full pipeline

```bash
bash run_pipeline.sh --config config/config.yaml
```

Or run individual steps:

```bash
# Step 1: Align reads
bash scripts/01_align_atac.sh --config config/config.yaml

# Step 2: Process BAMs (filter, dedup, Tn5 shift)
bash scripts/02_process_bam_atac.sh --config config/config.yaml

# Step 3: Call peaks with MACS2 (if no peaks provided)
bash scripts/03_call_peaks.sh --config config/config.yaml

# Step 4: TOBIAS ATACorrect
bash scripts/04_tobias_atacorrect.sh --config config/config.yaml

# Step 5: TOBIAS ScoreBigwig
bash scripts/05_tobias_scorebigwig.sh --config config/config.yaml

# Step 6: TOBIAS BINDetect
bash scripts/06_tobias_bindetect.sh --config config/config.yaml

# Step 7: QC metrics
python scripts/07_qc_metrics.py --config config/config.yaml

# Step 8: Motif enrichment (optional)
bash scripts/08_motif_enrichment.sh --config config/config.yaml
```

## Configuration

All parameters are set in `config/config.yaml`. Key sections:

| Section | Description |
|---------|-------------|
| `genome` | Reference paths, chromosome sizes, assembly |
| `samples` | Path to sample sheet TSV |
| `alignment` | Bowtie2 parameters, threads |
| `filtering` | MAPQ, fragment size, Tn5 offset settings |
| `peaks` | Peak file path or MACS2 parameters |
| `tobias` | ATACorrect, ScoreBigwig, BINDetect parameters |
| `motifs` | JASPAR motif database path, HOMER settings |
| `comparisons` | Condition pairs for differential analysis |

## Output Structure

```
results/
├── alignment/              # BAM files and stats
├── filtered_bams/          # Processed, Tn5-shifted BAMs
├── peaks/                  # MACS2 peaks (if called)
├── tobias/
│   ├── atacorrect/         # Bias-corrected signals
│   ├── scorebigwig/        # Footprint score bigwigs
│   └── bindetect/          # TF binding predictions per condition
│       └── <condition>/
│           └── <TF>/
│               └── beds/   # bound/unbound BED files
├── qc/                     # QC metrics, fragment size plots, TSS enrichment
├── motifs/                 # HOMER motif analysis results
└── logs/                   # Pipeline log files
```

## Key Design Decisions

### Tn5 Offset Correction
ATAC-seq reads require a +4/-5 bp offset to account for Tn5 transposase insertion. This is applied during BAM processing (step 2).

### Fragment Size Filtering
By default, only nucleosome-free fragments (<150 bp) are used for footprinting. This can be adjusted in the config.

### TOBIAS Version Notes
- TOBIAS ≥0.14 is recommended
- v0.8.0 does not support the `--naming` flag in BINDetect
- samtools v1.9 requires temp files rather than piping for some operations

### BINDetect Comparisons
BINDetect performs differential binding between conditions. Define comparison pairs in the config under `comparisons`.

## Troubleshooting

- **ATACorrect memory errors**: Reduce `--split` parameter or increase available memory
- **BINDetect zero motifs**: Check that motif database format matches TOBIAS expectations (JASPAR format)
- **Low TSS enrichment**: May indicate library quality issues or excessive PCR duplication
- **samtools piping failures**: If using samtools 1.9, ensure temp files are used instead of pipes

## Citation

If you use this pipeline, please cite:
- TOBIAS: Bentsen M, et al. (2020) *Nature Communications*
- HOMER: Heinz S, et al. (2010) *Molecular Cell*

## License

MIT License
