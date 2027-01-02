//==============================================================================
// File        : rtl_eeprom.f
// Location    : Front_End_Design/verification_vip/sim_eeprom/filelist/
// Project     : APB-SPI Hardware IP - Vendor EEPROM Interoperability Verification
// Description : Pure Verilog compilation filelist for APB_SPI_top RTL and
//               Microchip official 25LC256 EEPROM model (compiled without -sv)
//==============================================================================

// Include directory for APB-SPI RTL macros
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

// 5. Microchip Official Commercial SPI EEPROM Model (M25LC256, 32 KB, 10 MHz)
../../vendor_eeprom/25LC256.v
