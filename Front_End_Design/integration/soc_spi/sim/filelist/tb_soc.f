//==============================================================================
// File        : tb_soc.f
// Location    : Front_End_Design/integration/soc_spi/sim/filelist/
// Project     : APB-SPI Hardware IP - RISC-V MCU SoC Integration
// Description : SystemVerilog testbench compilation filelist reusing tb_pkg
//               and 18 continuous SVA protocol checkers on APB_SPI_top
//==============================================================================

-sv
-timescale 1ns/1ps

+incdir+../../../../Code/rtl/inc
+incdir+../../../../Code/tb/env

// 1. Shared verification package & 18 SVA checkers (reused unmodified)
../../../../Code/tb/env/tb_defs.svh
../../../../Code/tb/sva/apb_spi_sva.sv

// 2. RISC-V + APB_SPI SoC Integration Testbench Top
../../tb/tb_riscv_spi_soc.sv
