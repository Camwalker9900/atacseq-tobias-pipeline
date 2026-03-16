#!/usr/bin/env python3
"""Apply Tn5 transposase offset correction: +4 on + strand, -5 on - strand."""
import pysam, sys, os

def tn5_shift(in_bam, out_bam):
    # Write shifted reads to a temp file first
    tmp_bam = out_bam + '.unsorted.tmp.bam'
    with pysam.AlignmentFile(in_bam, "rb") as inf:
        with pysam.AlignmentFile(tmp_bam, "wb", header=inf.header) as outf:
            shifted = 0
            for read in inf:
                if read.is_unmapped:
                    outf.write(read)
                    continue
                if read.is_reverse:
                    read.reference_start = max(0, read.reference_start - 5)
                else:
                    read.reference_start = read.reference_start + 4
                outf.write(read)
                shifted += 1
    # Sort temp -> final output
    pysam.sort("-o", out_bam, tmp_bam)
    pysam.index(out_bam)
    os.remove(tmp_bam)
    print(f"  Tn5-shifted {shifted} reads")

if __name__ == "__main__":
    tn5_shift(sys.argv[1], sys.argv[2])
