#==============================================================================
# File        : sanity_run.do
# Location    : Code/sim/scripts/
# Project     : APB-SPI Hardware IP
# Description : Script file for compiling and running sanity test simulations
#               using QuestaSim 2024.1
# Version     : 03/12/26
#==============================================================================

# Chọn file sanity test cần chạy:
#   tb_APB_Interface | tb_SPI_Core | tb_APB_SPI_top
set TB_TOP tb_APB_SPI_top

# 1. Đóng phiên mô phỏng cũ (nếu đang mở) và dọn dẹp thư viện work
quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# 2. Biên dịch toàn bộ 16 file RTL
#    và biên dịch file testbench kèm đường dẫn include header
vlog -F filelist/rtl_filelist.f
vlog +incdir+../rtl/inc ../tb/sanity/${TB_TOP}.sv

# 3. Nạp mô phỏng có bật truy cập tín hiệu xem waveform
vsim -voptargs="+acc" work.${TB_TOP}

# 4. Thêm sóng và chạy mô phỏng
add wave -r /*
run -all