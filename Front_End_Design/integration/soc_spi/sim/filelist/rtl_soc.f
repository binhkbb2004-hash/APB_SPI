//==============================================================================
// File        : rtl_soc.f
// Location    : Front_End_Design/integration/soc_spi/sim/filelist/
// Project     : APB-SPI Hardware IP - RISC-V MCU SoC Integration
// Description : Pure Verilog compilation filelist for RISC-V MCU (rtl_mcu/),
//               APB_SPI_top (Code/rtl/), Microchip M25LC256 EEPROM, and
//               integrated SoC top (riscv_spi_soc_top.v)
//==============================================================================

// Include directories
+incdir+../../../rtl_mcu
+incdir+../../../../Code/rtl/inc

// 1. RISC-V RV32I_Zicsr_Zmmul MCU Core, SRAM, PMU & APB Subsystem (unmodified rtl_mcu/)
../../../rtl_mcu/alu.v
../../../rtl_mcu/extend.v
../../../rtl_mcu/branch_comparator.v
../../../rtl_mcu/be_gen.v
../../../rtl_mcu/st_align.v
../../../rtl_mcu/la_formatter.v
../../../rtl_mcu/address_decoder.v
../../../rtl_mcu/trap_detect_csr.v
../../../rtl_mcu/control_unit.v
../../../rtl_mcu/forwarding_unit.v
../../../rtl_mcu/hazard_unit.v
../../../rtl_mcu/register_file.v
../../../rtl_mcu/booth_r4_encoder.v
../../../rtl_mcu/csa32.v
../../../rtl_mcu/mul_boothr4_wallace.v
../../../rtl_mcu/csr_unit.v
../../../rtl_mcu/stage1_if.v
../../../rtl_mcu/if_id_reg.v
../../../rtl_mcu/stage2_id.v
../../../rtl_mcu/id_ex_reg.v
../../../rtl_mcu/stage3_ex.v
../../../rtl_mcu/ex_mem_reg.v
../../../rtl_mcu/stage4_mem.v
../../../rtl_mcu/riscv_core_top.v
../../../rtl_mcu/imem_sram.v
../../../rtl_mcu/dmem_sram.v
../../../rtl_mcu/icg_cell.v
../../../rtl_mcu/pmu.v
../../../rtl_mcu/apb_bridge.v
../../../rtl_mcu/apb_gpio.v

// 2. APB-SPI Peripheral IP Core (unmodified Code/rtl/)
../../../../Code/rtl/common/reset_sync.v
../../../../Code/rtl/common/clk_gating.v
../../../../Code/rtl/apb/APB_decoder.v
../../../../Code/rtl/apb/register_bank.v
../../../../Code/rtl/apb/TX_fifo.v
../../../../Code/rtl/apb/RX_fifo.v
../../../../Code/rtl/apb/APB_Interface.v
../../../../Code/rtl/spi/input_conditioner.v
../../../../Code/rtl/spi/baud_gen.v
../../../../Code/rtl/spi/slave_select.v
../../../../Code/rtl/spi/shift_reg.v
../../../../Code/rtl/spi/master_fsm.v
../../../../Code/rtl/spi/slave_fsm.v
../../../../Code/rtl/spi/spi_fsm.v
../../../../Code/rtl/spi/SPI_Core.v
../../../../Code/rtl/APB_SPI_top.v

// 3. Integrated SoC Top (RISC-V + APB Bridge + GPIO + APB_SPI_top)
../../rtl/riscv_spi_soc_top.v

// 4. External Commercial SPI EEPROM Model (Microchip M25LC256)
../../../../verification_vip/vendor_eeprom/25LC256.v
