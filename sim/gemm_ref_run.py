#!/usr/bin/env python3
import argparse
import json
from pathlib import Path


def matmul(a, b):
    rows = len(a)
    kdim = len(a[0])
    cols = len(b[0])
    c = [[0 for _ in range(cols)] for _ in range(rows)]
    for r in range(rows):
        for col in range(cols):
            acc = 0
            for k in range(kdim):
                acc += int(a[r][k]) * int(b[k][col])
            c[r][col] = acc
    return c


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--vectors', required=True)
    args = ap.parse_args()

    data = json.loads(Path(args.vectors).read_text())
    c = matmul(data['A'], data['B'])

    ok = c == data['C_golden']
    k = data['K']
    rows = len(data['A'])
    cols = len(data['B'][0])

    cycles_est = rows * cols + k + 3
    ops = rows * cols * k * 2
    print(f"K={k}, tile={rows}x{cols}, ops={ops}")
    print(f"rough tile cycles={cycles_est}  (clear + MAC + control)")
    print("golden check:", "PASS" if ok else "FAIL")

    if not ok:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
