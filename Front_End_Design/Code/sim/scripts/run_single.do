#==============================================================================
# File        : run_single.do
# Location    : Code/sim/scripts/
# Description : Compile RTL + TB, run a single Big Item in GUI mode, and save
#               dedicated log to Code/sim/logs/<TEST_NAME>.log
#               Usage (from Code/sim/): do scripts/run_single.do BI01
# Version     : 06/12/26
#==============================================================================

if {$argc >= 1} {
    set TEST_NAME [string toupper $1]
} else {
    set TEST_NAME "BI01"
}

# Tạo sẵn thư mục logs (tương đối từ Code/sim/) và định tuyến log riêng theo Big Item
set LOG_DIR  "logs"
set LOG_FILE "${LOG_DIR}/${TEST_NAME}.log"
file mkdir $LOG_DIR

# Đóng file log cũ (nếu có) trước khi mở file log mới cho Big Item hiện tại
transcript file ""
transcript file $LOG_FILE

echo "======================================================================"
echo "  RUN SINGLE BIG ITEM : ${TEST_NAME}"
echo "  LOG FILE            : Code/sim/${LOG_FILE}"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# Biên dịch RTL (bật Code Coverage) và Testbench (đồng bộ timescale 1ns/1ps)
vlog -timescale 1ns/1ps +cover=bcesf -F filelist/rtl_filelist.f
vlog -timescale 1ns/1ps -F filelist/tb_filelist.f

# Nạp mô phỏng với chế độ GUI ($stop cuối test để giữ sóng)
vsim -coverage -voptargs="+acc" +TEST=${TEST_NAME} +VERBOSE=1 +GUI work.tb_top

# Gom nhóm sóng phục vụ debug
add wave -noupdate -divider "CLOCK / RESET / ICG"
add wave -noupdate /tb_top/PCLK
add wave -noupdate /tb_top/PRESETn
add wave -noupdate /tb_top/u_dut/w_rstn_sync
add wave -noupdate /tb_top/u_dut/w_clk_gate_en
add wave -noupdate /tb_top/u_dut/u_clk_gating/en_latched
add wave -noupdate /tb_top/u_dut/u_apb_interface/u_register_bank/spi_en_d1
add wave -noupdate /tb_top/u_dut/w_gated_clk

add wave -noupdate -divider "AMBA 3 APB"
add wave -noupdate /tb_top/apb_if/PSEL
add wave -noupdate /tb_top/apb_if/PENABLE
add wave -noupdate /tb_top/apb_if/PWRITE
add wave -noupdate -radix hex /tb_top/apb_if/PADDR
add wave -noupdate -radix hex /tb_top/apb_if/PWDATA
add wave -noupdate -radix hex /tb_top/apb_if/PRDATA
add wave -noupdate /tb_top/apb_if/PREADY
add wave -noupdate /tb_top/apb_if/PSLVERR
add wave -noupdate /tb_top/spi_irq

add wave -noupdate -divider "SPI MASTER / SLAVE PINS"
add wave -noupdate /tb_top/u_dut/w_spi_en
add wave -noupdate /tb_top/u_dut/w_role
add wave -noupdate /tb_top/u_dut/w_spi_busy
add wave -noupdate /tb_top/u_dut/CS_out
add wave -noupdate /tb_top/u_dut/SCLK_out
add wave -noupdate /tb_top/u_dut/MOSI_out
add wave -noupdate /tb_top/u_dut/MISO_in
add wave -noupdate /tb_top/u_dut/CS_in
add wave -noupdate /tb_top/u_dut/SCLK_in
add wave -noupdate /tb_top/u_dut/MOSI_in
add wave -noupdate /tb_top/u_dut/MISO_out

add wave -noupdate -divider "FSM & FIFO"
add wave -noupdate /tb_top/u_dut/u_spi_core/u_spi_fsm/u_master_fsm/m_state
add wave -noupdate /tb_top/u_dut/u_spi_core/u_spi_fsm/u_slave_fsm/s_state
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_tx_empty
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_tx_full
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_rx_empty
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_rx_full
add wave -noupdate /tb_top/u_dut/u_apb_interface/u_register_bank/rx_overrun_reg

# Cho phép macro tiếp tục chạy sau khi gặp $stop ở cuối tb_top (+GUI)
onbreak {resume}
run -all
wave zoom full

echo "Da luu log tai: Code/sim/${LOG_FILE}"

# Đóng và xả đệm (flush) file log để có thể mở xem ngay và không bị ghi đè bởi lệnh debug sau đó
transcript file ""