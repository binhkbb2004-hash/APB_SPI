#==============================================================================
# File        : run_eeprom.do
# Location    : Front_End_Design/verification_vip/sim_eeprom/scripts/
# Project     : APB-SPI Hardware IP - Vendor EEPROM Interoperability Verification
# Description : Compile APB_SPI_top + Microchip M25LC256 + Self-checking TB and
#               run QuestaSim simulation with dedicated waveforms and log file.
#
# Usage (from Front_End_Design/verification_vip/sim_eeprom/):
#   do scripts/run_eeprom.do          --> Mode 0 full suite (specify ON, 0 timing errs)
#   do scripts/run_eeprom.do mode3    --> Mode 3 suite (specify ON, quan sat tCSH)
#==============================================================================

if {$argc >= 1} {
    set RUN_ARG [string tolower $1]
} else {
    set RUN_ARG "mode0"
}

if {$RUN_ARG eq "mode3"} {
    set TEST_MODE "MODE3"
    set LOG_NAME  "eeprom_mode3.log"
} else {
    set RUN_ARG   "mode0"
    set TEST_MODE "MODE0"
    set LOG_NAME  "eeprom_mode0.log"
}

set LOG_DIR  "logs"
set LOG_FILE "${LOG_DIR}/${LOG_NAME}"
file mkdir $LOG_DIR

transcript file ""
transcript file $LOG_FILE

echo "======================================================================"
echo "  VENDOR EEPROM INTEROP VERIFICATION (APB_SPI_top <-> M25LC256)"
echo "  RUN MODE : ${RUN_ARG} (+TEST_MODE=${TEST_MODE})"
echo "  LOG FILE : verification_vip/sim_eeprom/${LOG_FILE}"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# 1. Biên dịch RTL APB_SPI_top + Microchip 25LC256.v ở chuẩn Verilog (không -sv)
vlog -timescale 1ns/1ps -F filelist/rtl_eeprom.f

# 2. Biên dịch Testbench SystemVerilog (tb_defs, apb_master_bfm, apb_spi_sva, tb_apb_spi_eeprom)
vlog -F filelist/tb_eeprom.f

# 3. Khởi chạy mô phỏng GUI (+acc để soi đầy đủ sóng DUT và thanh ghi nội bộ EEPROM)
vsim -voptargs=+acc +TEST_MODE=${TEST_MODE} +VERBOSE=1 +GUI work.tb_apb_spi_eeprom

# 4. Thêm các nhóm sóng trực quan cho debug & chụp hình báo cáo
add wave -noupdate -divider "CLOCK & RESET"
add wave -noupdate /tb_apb_spi_eeprom/PCLK
add wave -noupdate /tb_apb_spi_eeprom/PRESETn

add wave -noupdate -divider "AMBA 3 APB BUS"
add wave -noupdate /tb_apb_spi_eeprom/apb_if/PSEL
add wave -noupdate /tb_apb_spi_eeprom/apb_if/PENABLE
add wave -noupdate /tb_apb_spi_eeprom/apb_if/PWRITE
add wave -noupdate -radix hex /tb_apb_spi_eeprom/apb_if/PADDR
add wave -noupdate -radix hex /tb_apb_spi_eeprom/apb_if/PWDATA
add wave -noupdate -radix hex /tb_apb_spi_eeprom/apb_if/PRDATA
add wave -noupdate /tb_apb_spi_eeprom/apb_if/PSLVERR

add wave -noupdate -divider "SPI PHYSICAL BUS (DUT <-> M25LC256)"
add wave -noupdate /tb_apb_spi_eeprom/dut_cs_out
add wave -noupdate /tb_apb_spi_eeprom/dut_sclk_out
add wave -noupdate /tb_apb_spi_eeprom/dut_mosi_out
add wave -noupdate /tb_apb_spi_eeprom/eeprom_so
add wave -noupdate /tb_apb_spi_eeprom/eeprom_wp_n

add wave -noupdate -divider "M25LC256 INTERNAL STATE"
add wave -noupdate -radix hex /tb_apb_spi_eeprom/u_eeprom/InstRegister
add wave -noupdate -radix hex /tb_apb_spi_eeprom/u_eeprom/AddrRegister
add wave -noupdate -radix unsigned /tb_apb_spi_eeprom/u_eeprom/BitCounter
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/WriteEnable
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/WriteActive
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/WP_Enable
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/BlockProtect1
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/BlockProtect0
add wave -noupdate /tb_apb_spi_eeprom/u_eeprom/SO_OE

add wave -noupdate -divider "DUT FSM & FIFO"
add wave -noupdate /tb_apb_spi_eeprom/u_dut/w_spi_busy
add wave -noupdate /tb_apb_spi_eeprom/u_dut/u_spi_core/u_spi_fsm/u_master_fsm/m_state
add wave -noupdate /tb_apb_spi_eeprom/u_dut/u_apb_interface/w_tx_empty
add wave -noupdate /tb_apb_spi_eeprom/u_dut/u_apb_interface/w_tx_full
add wave -noupdate /tb_apb_spi_eeprom/u_dut/u_apb_interface/w_rx_empty
add wave -noupdate /tb_apb_spi_eeprom/u_dut/u_apb_interface/w_rx_full

onbreak {resume}
run -all
wave zoom full

echo "Da luu log tai: verification_vip/sim_eeprom/${LOG_FILE}"
transcript file ""
