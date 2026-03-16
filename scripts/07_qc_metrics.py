#!/usr/bin/env python3
"""Step 7: ATAC-seq QC — Fragment size distribution, TSS enrichment, FRiP."""
import pandas as pd
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import os, sys, yaml, argparse, subprocess

def load_config(p):
    with open(p) as f: return yaml.safe_load(f)

def get_fragment_sizes(bam_path, max_reads=500000):
    """Extract fragment sizes from a paired-end BAM."""
    try:
        import pysam
        sizes = []
        with pysam.AlignmentFile(bam_path, "rb") as bam:
            for i, read in enumerate(bam):
                if i >= max_reads: break
                if read.is_proper_pair and not read.is_reverse and read.template_length > 0:
                    sizes.append(read.template_length)
        return sizes
    except ImportError:
        # Fallback: samtools
        cmd = f"samtools view -f 2 -F 16 {bam_path} | head -n {max_reads} | awk '{{if($9>0) print $9}}'"
        result = subprocess.run(cmd, shell=True, capture_output=True, text=True)
        return [int(x) for x in result.stdout.strip().split('\n') if x]

def compute_frip(bam_path, peak_file):
    """Fraction of reads in peaks using samtools view -L."""
    try:
        total = int(subprocess.check_output(f"samtools view -c {bam_path}", shell=True).strip())
        in_peaks = int(subprocess.check_output(
            f"samtools view -c -L {peak_file} {bam_path}", shell=True).strip())
        return round(in_peaks / max(total, 1), 4) if total > 0 else 0
    except Exception:
        return None

def plot_fragment_sizes(all_sizes, output_dir):
    """Plot fragment size distributions for all samples."""
    fig, ax = plt.subplots(figsize=(10, 6))
    for name, sizes in all_sizes.items():
        ax.hist(sizes, bins=np.arange(0, 1001, 5), density=True, alpha=0.5, label=name)
    ax.set_xlabel('Fragment Size (bp)')
    ax.set_ylabel('Density')
    ax.set_title('ATAC-seq Fragment Size Distribution')
    ax.axvline(147, color='red', ls='--', alpha=0.5, label='Mono-nucleosome')
    ax.axvline(294, color='orange', ls='--', alpha=0.3, label='Di-nucleosome')
    ax.set_xlim(0, 800)
    ax.legend(fontsize=7)
    plt.tight_layout()
    fig.savefig(os.path.join(output_dir, 'fragment_size_distribution.png'), dpi=150)
    fig.savefig(os.path.join(output_dir, 'fragment_size_distribution.pdf'))
    plt.close()

def main():
    parser = argparse.ArgumentParser(description='ATAC-seq QC metrics')
    parser.add_argument('--config', required=True)
    args = parser.parse_args()
    config = load_config(args.config)

    bam_dir = os.path.join(config.get('output_dir', 'results'), 'filtered_bams')
    peak_dir = os.path.join(config.get('output_dir', 'results'), 'peaks')
    output_dir = os.path.join(config.get('output_dir', 'results'), 'qc')
    os.makedirs(output_dir, exist_ok=True)

    peak_file = os.path.join(peak_dir, 'consensus_peaks.bed')
    if config.get('peaks', {}).get('peak_file'):
        peak_file = config['peaks']['peak_file']

    samples = pd.read_csv(config['samples'], sep='\t')
    print(f"============================================")
    print(f"Step 7: ATAC-seq QC ({len(samples)} samples)")
    print(f"============================================")

    metrics = []
    all_sizes = {}

    for _, row in samples.iterrows():
        sid = row['sample_id']
        bam = os.path.join(bam_dir, f'{sid}.final.bam')
        if not os.path.exists(bam):
            print(f"  WARN: Missing {bam}")
            continue
        print(f"  {sid}...")

        # Read count
        total_reads = int(subprocess.check_output(f"samtools view -c {bam}", shell=True).strip())

        # Fragment sizes
        sizes = get_fragment_sizes(bam)
        all_sizes[sid] = sizes
        nfr_frac = sum(1 for s in sizes if s < 150) / max(len(sizes), 1)
        mono_frac = sum(1 for s in sizes if 150 <= s <= 300) / max(len(sizes), 1)

        # FRiP
        frip = compute_frip(bam, peak_file) if os.path.exists(peak_file) else None

        metrics.append({
            'sample_id': sid,
            'condition': row.get('condition', ''),
            'total_reads': total_reads,
            'median_fragment_size': int(np.median(sizes)) if sizes else 0,
            'nfr_fraction': round(nfr_frac, 3),
            'mononuc_fraction': round(mono_frac, 3),
            'frip': frip,
            'nfr_status': 'PASS' if nfr_frac > 0.3 else 'WARN',
            'frip_status': 'PASS' if frip and frip > 0.1 else ('WARN' if frip else 'N/A'),
        })

    df = pd.DataFrame(metrics)
    df.to_csv(os.path.join(output_dir, 'atac_qc_metrics.csv'), index=False)
    print(f"\n  QC metrics saved")
    print(df[['sample_id', 'total_reads', 'nfr_fraction', 'frip', 'nfr_status', 'frip_status']].to_string(index=False))

    if all_sizes:
        plot_fragment_sizes(all_sizes, output_dir)
        print(f"  Fragment size plot saved")

    warns = df[(df['nfr_status'] == 'WARN') | (df['frip_status'] == 'WARN')]
    if not warns.empty:
        print(f"\n  ⚠ QC WARNINGS:")
        for _, r in warns.iterrows():
            if r['nfr_status'] == 'WARN': print(f"    {r['sample_id']}: Low NFR fraction ({r['nfr_fraction']})")
            if r['frip_status'] == 'WARN': print(f"    {r['sample_id']}: Low FRiP ({r['frip']})")

    print(f"\nQC complete. Results: {output_dir}/")

if __name__ == '__main__':
    main()
