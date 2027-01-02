#==============================================================================
# File        : run_soc.do
# Location    : Front_End_Design/integration/soc_spi/sim/scripts/
# Project     : APB-SPI Hardware IP - RISC-V MCU SoC Integration
# Description : Compile integrated RISC-V SoC + APB_SPI_top + Microchip M25LC256
#               + 18 SVA checkers and execute bare-metal firmware (memfile.hex)
#               on QuestaSim-64 2024.1 with structured SoC waveforms & log.
#
# Usage (from Front_End_Design/integration/soc_spi/sim/):
#   do scripts/run_soc.do
#==============================================================================

set LOG_DIR  "logs"
set LOG_FILE "${LOG_DIR}/soc_spi_demo.log"
file mkdir $LOG_DIR

transcript file ""
transcript file $LOG_FILE

echo "======================================================================"
echo "  RISC-V SoC + APB_SPI_TOP + MICROCHIP M25LC256 INTEGRATION"
echo "  FIRMWARE : integration/soc_spi/fw/memfile.hex"
echo "  LOG FILE : integration/soc_spi/sim/${LOG_FILE}"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# 1. Biên dịch toàn bộ RTL SoC (RISC-V MCU + APB_SPI_top + M25LC256) ở chuẩn Verilog
vlog -timescale 1ns/1ps -F filelist/rtl_soc.f

# 2. Biên dịch Testbench SystemVerilog + 18 SVA checkers
vlog -F filelist/tb_soc.f

# 3. Nạp mô phỏng chế độ GUI (+acc để quan sát đầy đủ CPU, PMU, APB, SPI, EEPROM)
vsim -voptargs=+acc +GUI work.tb_riscv_spi_soc

# 4. Thêm nhóm sóng trực quan cho debug & chụp hình báo cáo
add wave -noupdate -divider "CLOCK / RESET / PMU WFI"
add wave -noupdate /tb_riscv_spi_soc/clk_in
add wave -noupdate /tb_riscv_spi_soc/rst_n
add wave -noupdate /tb_riscv_spi_soc/u_soc/sleep_commit
add wave -noupdate /tb_riscv_spi_soc/u_soc/u_pmu/sleep_state
add wave -noupdate /tb_riscv_spi_soc/clk_gated_obs
add wave -noupdate /tb_riscv_spi_soc/spi_irq_obs

add wave -noupdate -divider "RISC-V CPU CORE & GPIO STATUS"
add wave -noupdate -radix hex /tb_riscv_spi_soc/dbg_commit_pc
add wave -noupdate -radix hex /tb_riscv_spi_soc/dbg_commit_instr
add wave -noupdate -radix hex /tb_riscv_spi_soc/gpio_pad_out
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/u_core/u_csr_unit/mcause_reg
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/u_core/u_csr_unit/mepc_reg
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/u_core/u_csr_unit/mtval_reg

add wave -noupdate -divider "AMBA 3 APB BUS (BRIDGE -> GPIO & SPI)"
add wave -noupdate /tb_riscv_spi_soc/u_soc/psel_gpio_s
add wave -noupdate /tb_riscv_spi_soc/u_soc/psel_spi_s
add wave -noupdate /tb_riscv_spi_soc/u_soc/penable
add wave -noupdate /tb_riscv_spi_soc/u_soc/pwrite
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/paddr
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/pwdata
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_soc/prdata_mux
add wave -noupdate /tb_riscv_spi_soc/u_soc/pslverr_mux

add wave -noupdate -divider "SPI PHYSICAL BUS (CS[0]=M25LC256, CS[1]=LOOPBACK)"
add wave -noupdate /tb_riscv_spi_soc/spi_cs_out
add wave -noupdate /tb_riscv_spi_soc/spi_sclk_out
add wave -noupdate /tb_riscv_spi_soc/spi_mosi_out
add wave -noupdate /tb_riscv_spi_soc/spi_miso_in

add wave -noupdate -divider "MICROCHIP M25LC256 EEPROM"
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_eeprom/InstRegister
add wave -noupdate -radix hex /tb_riscv_spi_soc/u_eeprom/AddrRegister
add wave -noupdate /tb_riscv_spi_soc/u_eeprom/WriteEnable
add wave -noupdate /tb_riscv_spi_soc/u_eeprom/WriteActive
add wave -noupdate -radix hex /tb_riscv_spi_soc/eeprom_word_0020_obs

onbreak {resume}
run -all
wave zoom full

echo "Da luu log tai: integration/soc_spi/sim/${LOG_FILE}"
transcript file ""
