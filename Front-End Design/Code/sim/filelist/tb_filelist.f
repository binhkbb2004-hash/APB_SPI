//==============================================================================
// File        : tb_filelist.f
// Location    : Code/sim/filelist/
// Project     : APB-SPI Hardware IP
// Description : SystemVerilog verification environment compilation filelist
//               (Use with QuestaSim flag -F to resolve paths relative to this file)
// Version     : 06/12/26
//==============================================================================

// Bật chế độ SystemVerilog và gắn timescale cho toàn bộ file 
-sv
-timescale 1ns/1ps

// Đường dẫn thư mục header và thư mục chứa 6 file test được `include trong tb_top.sv
+incdir+../../rtl/inc
+incdir+../../tb/env
+incdir+../../tb/tests

// 1. Package dùng chung (biên dịch đầu tiên để các BFM, SVA, COV và tb_top import)
../../tb/env/tb_defs.svh

// 2. Các BMF (SystemVerilog interface)
../../tb/env/apb_master_bfm.sv
../../tb/env/spi_ext_slave_bfm.sv
../../tb/env/spi_ext_master_bfm.sv

// 3. Khối SVA Checkers (bind vào APB_SPI_top) và Functional Coverage
../../tb/sva/apb_spi_sva.sv
../../tb/cov/apb_spi_cov.sv

// 4. Top-level Testbench (tự `include 6 file tc_bi01..tc_bi06 từ +incdir+../../tb/tests)
../../tb/tb_top.sv