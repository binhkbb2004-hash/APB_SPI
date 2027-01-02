//==============================================================================
// File        : gls_tb.f
// Location    : Back_End_Design/gate_level_sim/sim/filelist/
// Project     : APB-SPI Hardware IP
// Description : SystemVerilog GLS verification environment filelist
//               (Use with QuestaSim flag -F to resolve paths relative to file)
//==============================================================================

-sv
-timescale 1ns/1ps

+incdir+../../tb/inc
+incdir+../../tb/env
+incdir+../../tb/tests

../../tb/env/tb_defs.svh
../../tb/env/apb_master_bfm.sv
../../tb/env/spi_ext_slave_bfm.sv
../../tb/env/spi_ext_master_bfm.sv
../../tb/tb_top_gls.sv
