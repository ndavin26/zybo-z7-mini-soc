#!/usr/bin/env python3
import argparse
import json
import random
from pathlib import Path

ROWS = 16
COLS = 8
KMAX = 256


def s8():
    # keep values small so waveforms are readable; still signed INT8
    return random.randint(-8, 7)


def pack4(vals):
    out = 0
    for i, v in enumerate(vals):
        out |= (v & 0xFF) << (8 * i)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--k', type=int, default=64)
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--out', default='build/vectors')
    args = ap.parse_args()

    if args.k < 1 or args.k > KMAX:
        raise SystemExit(f'K must be in [1,{KMAX}]')

    random.seed(args.seed)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    A = [[s8() for _ in range(args.k)] for _ in range(ROWS)]
    B = [[s8() for _ in range(COLS)] for _ in range(args.k)]

    C = []
    for r in range(ROWS):
        row = []
        for c in range(COLS):
            acc = 0
            for k in range(args.k):
                acc += A[r][k] * B[k][c]
            row.append(acc)
        C.append(row)

    (out_dir / 'gemm_input.json').write_text(json.dumps({
        'rows': ROWS,
        'cols': COLS,
        'K': args.k,
        'A': A,
        'B': B,
        'C_golden': C,
    }, indent=2))

    # Hex files are packed as little-endian groups of 4 signed bytes.
    with (out_dir / 'A_packed_words.hex').open('w') as fa:
        for r in range(ROWS):
            padded = A[r] + [0] * (KMAX - args.k)
            for k in range(0, KMAX, 4):
                fa.write(f'{pack4(padded[k:k+4]):08x}\n')

    with (out_dir / 'B_packed_words.hex').open('w') as fb:
        flat = []
        for k in range(KMAX):
            for c in range(COLS):
                flat.append(B[k][c] if k < args.k else 0)
        for i in range(0, len(flat), 4):
            fb.write(f'{pack4(flat[i:i+4]):08x}\n')

    with (out_dir / 'C_golden_words.hex').open('w') as fc:
        for r in range(ROWS):
            for c in range(COLS):
                fc.write(f'{C[r][c] & 0xFFFFFFFF:08x}\n')

    print(f'wrote vectors to {out_dir}')
    print(f'K={args.k}, ideal peak core ops/tile={ROWS*COLS*args.k*2}')


if __name__ == '__main__':
    main()
