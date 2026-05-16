#!/usr/bin/env python3
import argparse
import json
import struct
from pathlib import Path

ROWS = 16
COLS = 8
KMAX = 256


def pack4(vals):
    word = 0
    for i, v in enumerate(vals):
        word |= (int(v) & 0xFF) << (8 * i)
    return word & 0xFFFFFFFF


def words_from_a(a, kdim):
    words = []
    for r in range(ROWS):
        padded = list(a[r]) + [0] * (KMAX - kdim)
        for k in range(0, KMAX, 4):
            words.append(pack4(padded[k:k+4]))
    return words


def words_from_b(b, kdim):
    flat = []
    for k in range(KMAX):
        for c in range(COLS):
            flat.append(b[k][c] if k < kdim else 0)
    return [pack4(flat[i:i+4]) for i in range(0, len(flat), 4)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--vectors', default='build/vectors/gemm_input.json')
    ap.add_argument('--out-bin', default='build/vectors/dma_packet.bin')
    ap.add_argument('--out-hex', default='build/vectors/dma_packet_words.hex')
    args = ap.parse_args()

    data = json.loads(Path(args.vectors).read_text())
    kdim = int(data['K'])
    header = 0x47580000 | (kdim & 0xFFFF)  # "GX" up high, K down low

    words = [header]
    words.extend(words_from_a(data['A'], kdim))
    words.extend(words_from_b(data['B'], kdim))

    out_bin = Path(args.out_bin)
    out_hex = Path(args.out_hex)
    out_bin.parent.mkdir(parents=True, exist_ok=True)
    out_hex.parent.mkdir(parents=True, exist_ok=True)

    with out_bin.open('wb') as f:
        for w in words:
            f.write(struct.pack('<I', w))

    with out_hex.open('w') as f:
        for w in words:
            f.write(f'{w:08x}\n')

    print(f'wrote {len(words)} stream words')
    print(f'bin: {out_bin}')
    print(f'hex: {out_hex}')


if __name__ == '__main__':
    main()
