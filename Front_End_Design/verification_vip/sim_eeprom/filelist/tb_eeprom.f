//==============================================================================
// File        : tb_eeprom.f
// Location    : Front_End_Design/verification_vip/sim_eeprom/filelist/
// Project     : APB-SPI Hardware IP - Vendor EEPROM Interoperability Verification
// Description : SystemVerilog testbench filelist reusing shared tb_pkg,
//               apb_master_bfm, and 18 protocol SVA checkers
//==============================================================================

-sv
-timescale 1ns/1ps

// Include directories
+incdir+../../../Code/rtl/inc
+incdir+../../../Code/tb/env

// 1. Shared verification package & APB Master BFM (reused unmodified from Code/)
../../../Code/tb/env/tb_defs.svh
../../../Code/tb/env/apb_master_bfm.sv

// 2. 18 Continuous SVA protocol checkers (bound to APB_SPI_top)
../../../Code/tb/sva/apb_spi_sva.sv

// 3. Vendor EEPROM Interoperability Testbench Top
../tb/tb_apb_spi_eeprom.sv
