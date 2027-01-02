#==============================================================================
# File        : sanity_run.do
# Location    : Code/sim/scripts/
# Project     : APB-SPI Hardware IP
# Description : Compile RTL + 3 sanity testbenches and run all 3 sanity tests
#               (or a single selected TB), saving logs to Code/sim/logs/sanity/
#               Usage (from Code/sim/):
#                 do scripts/sanity_run.do                  ;# run all 3 & log
#                 do scripts/sanity_run.do tb_APB_SPI_top   ;# run 1 with wave
# Version     : 02/01/27
#==============================================================================

set SANITY_LOG_DIR "logs/sanity"
file mkdir $SANITY_LOG_DIR

set SINGLE_MODE 0
if {$argc >= 1 && $1 ne "all"} {
    set SANITY_LIST [list $1]
    set SINGLE_MODE 1
} else {
    set SANITY_LIST {tb_APB_Interface tb_SPI_Core tb_APB_SPI_top}
}

# 1. Đóng phiên mô phỏng cũ và dọn dẹp thư viện work
quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# 2. Biên dịch toàn bộ 16 file RTL và 3 sanity testbench -> compile_sanity.log
transcript file ""
transcript file "${SANITY_LOG_DIR}/compile_sanity.log"

echo "======================================================================"
echo "  BIEN DICH 16 RTL & 3 SANITY TESTBENCH -> ${SANITY_LOG_DIR}/"
echo "======================================================================"

vlog -timescale 1ns/1ps -F filelist/rtl_filelist.f
foreach TB $SANITY_LIST {
    vlog -timescale 1ns/1ps +incdir+../rtl/inc ../tb/sanity/${TB}.sv
}

# 3. Chạy lần lượt từng sanity testbench và lưu log riêng vào logs/sanity/
foreach TB $SANITY_LIST {
    transcript file ""
    transcript file "${SANITY_LOG_DIR}/${TB}.log"

    echo "----------------------------------------------------------------------"
    echo "  Dang chay sanity test: ${TB} -> ${SANITY_LOG_DIR}/${TB}.log"
    echo "----------------------------------------------------------------------"

    vsim -voptargs="+acc" work.${TB}
    onfinish stop
    onbreak {resume}

    if {$SINGLE_MODE} {
        add wave -r /*
    }

    run -all

    if {!$SINGLE_MODE} {
        quit -sim
    }
}

transcript file ""
echo "======================================================================"
echo "  HOAN TAT SANITY TEST! Logs da luu tai: Code/sim/${SANITY_LOG_DIR}/"
echo "======================================================================"