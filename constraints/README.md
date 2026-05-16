# constraints should be met
Digilent Zybo Z7-20 master XDC as the starting point for board pins.  
- Zynq Processing System FCLK to accelerator clock
- Processor reset block to AXI reset
- PS M_AXI_GP0 to the AXI-Lite slave
- AXI DMA MM2S/S2MM streams to the stream shell
- optional LEDs connected to the exported status pins
