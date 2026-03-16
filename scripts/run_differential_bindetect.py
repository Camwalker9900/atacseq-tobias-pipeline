#!/usr/bin/env python3
"""Run differential BINDetect comparisons from config."""
import yaml, os, sys, subprocess, argparse

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--config', required=True)
    args = parser.parse_args()

    with open(args.config) as f:
        config = yaml.safe_load(f)

    comparisons = config.get('comparisons', [])
    if not comparisons:
        print("No comparisons defined in config; skipping differential analysis.")
        return

    score_dir = os.path.join(config.get('output_dir', 'results'), 'tobias', 'scorebigwig')
    peak_dir = os.path.join(config.get('output_dir', 'results'), 'peaks')
    output_base = os.path.join(config.get('output_dir', 'results'), 'tobias', 'bindetect_differential')
    genome = config['genome']['fasta']
    motif_db = config['tobias']['bindetect']['motif_db']
    threads = config.get('threads', 8)
    peaks = os.path.join(peak_dir, 'consensus_peaks.bed')
    if config.get('peaks', {}).get('peak_file'):
        peaks = config['peaks']['peak_file']

    # Read samples
    import pandas as pd
    samples = pd.read_csv(config['samples'], sep='\t')

    for comp in comparisons:
        name = comp['name']
        c1, c2 = comp['condition_1'], comp['condition_2']
        outdir = os.path.join(output_base, name)

        if os.path.exists(os.path.join(outdir, 'bindetect_results.txt')):
            print(f"[SKIP] {name}")
            continue

        # Get bigwigs per condition
        bw1 = [os.path.join(score_dir, f"{row.sample_id}_footprint_scores.bw")
               for _, row in samples[samples['condition'] == c1].iterrows()]
        bw2 = [os.path.join(score_dir, f"{row.sample_id}_footprint_scores.bw")
               for _, row in samples[samples['condition'] == c2].iterrows()]

        bw1 = [b for b in bw1 if os.path.exists(b)]
        bw2 = [b for b in bw2 if os.path.exists(b)]

        if not bw1 or not bw2:
            print(f"WARN: Missing bigwigs for {name}")
            continue

        print(f"Differential BINDetect: {name} ({c1} vs {c2})")
        os.makedirs(outdir, exist_ok=True)

        cmd = ['TOBIAS', 'BINDetect',
               '--motifs', motif_db,
               '--genome', genome,
               '--peaks', peaks,
               '--outdir', outdir,
               '--cores', str(threads)]
        for b in bw1:
            cmd.extend(['--signals', b])
        for b in bw2:
            cmd.extend(['--signals', b])
        cmd.extend(['--cond-names', c1, c2])

        subprocess.run(cmd, check=True)
        print(f"  Done: {outdir}/")

if __name__ == '__main__':
    main()
