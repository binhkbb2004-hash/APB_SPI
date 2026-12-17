//==============================================================================
// File        : rtl_filelist.f
// Location    : Code/sim/filelist/
// Project     : APB-SPI Hardware IP
// Description : Bottom-up RTL compilation filelist for APB-SPI IP Core
// Version     : 03/12/26
//==============================================================================

// Include directory
+incdir+../../rtl/inc

// Common infrastructure
../../rtl/common/reset_sync.v
../../rtl/common/clk_gating.v

// APB domain
../../rtl/apb/APB_decoder.v
../../rtl/apb/register_bank.v
../../rtl/apb/TX_fifo.v
../../rtl/apb/RX_fifo.v
../../rtl/apb/APB_Interface.v

// SPI Core domain
../../rtl/spi/input_conditioner.v
../../rtl/spi/baud_gen.v
../../rtl/spi/slave_select.v
../../rtl/spi/shift_reg.v
../../rtl/spi/master_fsm.v
../../rtl/spi/slave_fsm.v
../../rtl/spi/spi_fsm.v
../../rtl/spi/SPI_Core.v

// Top-level IP
../../rtl/APB_SPI_top.v