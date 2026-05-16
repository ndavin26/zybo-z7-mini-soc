The design combines a compact RISC-V-style soft CPU path, an INT8 GEMM accelerator, AXI-Lite control logic, an AXI-Stream DMA shell, bare-metal firmware, and simulation/reference code.

## repo file tree

```text
rtl/
  include/              
  accel/                GEMM tile, MMIO wrapper, AXI-Lite slave, AXI-Stream DMA shell
  cpu/                  RV32-style 5-stage core and simple RAM
  top/                  PL top-level wrappers for simulation and Zybo integration

firmware/
  ps_baremetal/         Vitis-style ARM PS code and GEMM drivers
  rv32_baremetal/       tiny RISC-V bare-metal example

sim/                    SystemVerilog testbenches and Python reference runner
scripts/                vector generation, DMA packet generation, repo checker, Vivado Tcl
constraints/            notes for Zybo Z7-20 constraint hookup
tools/                  small toolchain notes
```





## main RTL blocks

- `rtl/accel/gemm_int8_tile.sv`  
  16x8 signed-INT8 GEMM tile with signed-INT32 accumulation.

- `rtl/accel/gemm_mmio_simple.sv`  
  small memory-mapped wrapperaround the tile.

- `rtl/accel/gemm_axil_slave.sv`  
  AXI-Lite slave

- `rtl/accel/gemm_axis_dma_shell.sv`  
  AXI-Stream packet
- `rtl/cpu/rv32im_5stage_lite.sv`  
  pipelined RISC-V-kindoflike CPU used for the PL-control side

  

## the register map

| Offset | Name | Description |
| --- | --- | --- |
| `0x0000` | CONTROL | bit0 start, bit1 clear |
| `0x0004` | STATUS |    bit0 busy, bit1 done |
| `0x0008` | K_DIM | inner matrix dimension |
| `0x1000` | A buffer |  signed int8 input A, row-major with row stride 256 |
| `0x3000` | B buffer |     signed int8 input B, row-major with 8 columns |
| `0x5000` | C buffer | signed int32 output C, row-major 16 x 8 |

