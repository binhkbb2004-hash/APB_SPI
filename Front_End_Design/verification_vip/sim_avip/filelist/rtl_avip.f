//==============================================================================
// File        : rtl_avip.f
// Location    : Front_End_Design/verification_vip/sim_avip/filelist/
// Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
// Description : Pure Verilog compilation filelist for APB_SPI_top RTL (16 modules)
//==============================================================================

+incdir+../../../Code/rtl/inc

// 1. Common infrastructure
../../../Code/rtl/common/reset_sync.v
../../../Code/rtl/common/clk_gating.v

// 2. APB domain
../../../Code/rtl/apb/APB_decoder.v
../../../Code/rtl/apb/register_bank.v
../../../Code/rtl/apb/TX_fifo.v
../../../Code/rtl/apb/RX_fifo.v
../../../Code/rtl/apb/APB_Interface.v

// 3. SPI Core domain
../../../Code/rtl/spi/input_conditioner.v
../../../Code/rtl/spi/baud_gen.v
../../../Code/rtl/spi/slave_select.v
../../../Code/rtl/spi/shift_reg.v
../../../Code/rtl/spi/master_fsm.v
../../../Code/rtl/spi/slave_fsm.v
../../../Code/rtl/spi/spi_fsm.v
../../../Code/rtl/spi/SPI_Core.v

// 4. Top-level DUT
../../../Code/rtl/APB_SPI_top.v
