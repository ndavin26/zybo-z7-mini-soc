#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

REQUIRED = [
    'README.md',
    'rtl/include/soc_pkg.sv',
    'rtl/accel/gemm_int8_tile.sv',
    'rtl/accel/gemm_mmio_simple.sv',
    'rtl/accel/gemm_axil_slave.sv',
    'rtl/accel/gemm_axis_dma_shell.sv',
    'rtl/cpu/rv32im_5stage_lite.sv',
    'rtl/top/mini_soc_sim_top.sv',
    'rtl/top/zybo_z7_20_top.sv',
    'sim/tb_gemm_core.sv',
    'sim/tb_gemm_stream_shell.sv',
    'sim/gemm_ref_run.py',
    'scripts/gen_vectors.py',
    'scripts/make_dma_packet.py',
    'scripts/make_vivado_project.tcl',
    'firmware/ps_baremetal/gemm_driver.c',
    'firmware/ps_baremetal/gemm_driver.h',
    'firmware/ps_baremetal/main.c',
    'firmware/ps_baremetal/dma_demo.c',
    'firmware/rv32_baremetal/main.c',
]


def main():
    missing = []
    empty = []

    for item in REQUIRED:
        p = ROOT / item
        if not p.exists():
            missing.append(item)
        elif p.is_file() and p.stat().st_size == 0:
            empty.append(item)

    if missing or empty:
        if missing:
            print('missing files:')
            for item in missing:
                print('  -', item)
        if empty:
            print('empty files:')
            for item in empty:
                print('  -', item)
        raise SystemExit(1)

    sv_files = sorted((ROOT / 'rtl').rglob('*.sv')) + sorted((ROOT / 'sim').rglob('*.sv'))
    c_files = sorted((ROOT / 'firmware').rglob('*.c'))
    py_files = sorted((ROOT / 'scripts').rglob('*.py')) + sorted((ROOT / 'sim').rglob('*.py'))

    print(f'SystemVerilog files: {len(sv_files)}')
    print(f'C firmware files:    {len(c_files)}')
    print(f'Python helper files: {len(py_files)}')
    print('repo code check: PASS')


if __name__ == '__main__':
    main()
