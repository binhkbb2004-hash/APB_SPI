#==============================================================================
# File        : run_avip.do
# Location    : Front_End_Design/verification_vip/sim_avip/scripts/
# Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
# Description : Compile APB_SPI_top + unmodified mbits-mirafra/spi_avip + UVM TB
#               and run bidirectional verification across all 4 SPI Modes (0..3).
#
# Usage (from Front_End_Design/verification_vip/sim_avip/):
#   do scripts/run_avip.do all      --> Chay tuan tu ca 4 SPI Modes (Mode 0..3)
#   do scripts/run_avip.do mode0    --> Chay rieng Mode 0 (GUI + waveform)
#   do scripts/run_avip.do mode1    --> Chay rieng Mode 1 (GUI + waveform)
#   do scripts/run_avip.do mode2    --> Chay rieng Mode 2 (GUI + waveform)
#   do scripts/run_avip.do mode3    --> Chay rieng Mode 3 (GUI + waveform)
#==============================================================================

if {$argc >= 1} {
    set RUN_ARG [string tolower $1]
} else {
    set RUN_ARG "all"
}

set LOG_DIR "logs"
file mkdir $LOG_DIR

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# 1. Biên dịch RTL APB_SPI_top (chuẩn Verilog) và môi trường UVM SPI AVIP (SystemVerilog)
transcript file ""
transcript file "${LOG_DIR}/compile_avip.log"

echo "======================================================================"
echo "  BIEN DICH RTL APB_SPI_TOP + UVM SPI AVIP (mbits-mirafra/spi_avip)"
echo "======================================================================"

vlog -timescale 1ns/1ps -F filelist/rtl_avip.f
vlog -F filelist/tb_avip.f

transcript file ""

# Hàm phụ thêm các nhóm sóng khi chạy chế độ GUI đơn lẻ
proc add_avip_waves {} {
    add wave -noupdate -divider "CLOCK & RESET"
    add wave -noupdate /tb_apb_spi_avip/PCLK
    add wave -noupdate /tb_apb_spi_avip/vip_m_pclk
    add wave -noupdate /tb_apb_spi_avip/ctrl_if/PRESETn
    add wave -noupdate /tb_apb_spi_avip/ctrl_if/vip_rstn

    add wave -noupdate -divider "AMBA 3 APB BUS"
    add wave -noupdate /tb_apb_spi_avip/apb_if/PSEL
    add wave -noupdate /tb_apb_spi_avip/apb_if/PENABLE
    add wave -noupdate /tb_apb_spi_avip/apb_if/PWRITE
    add wave -noupdate -radix hex /tb_apb_spi_avip/apb_if/PADDR
    add wave -noupdate -radix hex /tb_apb_spi_avip/apb_if/PWDATA
    add wave -noupdate -radix hex /tb_apb_spi_avip/apb_if/PRDATA

    add wave -noupdate -divider "CHIEU A: DUT MASTER <-> VIP SLAVE (50 MHz)"
    add wave -noupdate /tb_apb_spi_avip/intf_dut_m/cs
    add wave -noupdate /tb_apb_spi_avip/intf_dut_m/sclk
    add wave -noupdate /tb_apb_spi_avip/intf_dut_m/mosi0
    add wave -noupdate /tb_apb_spi_avip/intf_dut_m/miso0

    add wave -noupdate -divider "CHIEU B: VIP MASTER (2.5 MHz) <-> DUT SLAVE"
    add wave -noupdate /tb_apb_spi_avip/intf_dut_s/cs
    add wave -noupdate /tb_apb_spi_avip/intf_dut_s/sclk
    add wave -noupdate /tb_apb_spi_avip/intf_dut_s/mosi0
    add wave -noupdate /tb_apb_spi_avip/intf_dut_s/miso0

    add wave -noupdate -divider "DUT FSM & FIFO"
    add wave -noupdate /tb_apb_spi_avip/u_dut/w_role
    add wave -noupdate /tb_apb_spi_avip/u_dut/w_spi_busy
    add wave -noupdate /tb_apb_spi_avip/u_dut/u_spi_core/u_spi_fsm/u_master_fsm/m_state
    add wave -noupdate /tb_apb_spi_avip/u_dut/u_spi_core/u_spi_fsm/u_slave_fsm/s_state
    add wave -noupdate /tb_apb_spi_avip/u_dut/u_apb_interface/w_tx_empty
    add wave -noupdate /tb_apb_spi_avip/u_dut/u_apb_interface/w_rx_empty
}

# 2. Thực thi mô phỏng theo đối số
if {$RUN_ARG eq "all"} {
    set MODES {mode0 mode1 mode2 mode3}
    set TESTS {ApbSpiAvipMode0Test ApbSpiAvipMode1Test ApbSpiAvipMode2Test ApbSpiAvipMode3Test}

    for {set idx 0} {$idx < 4} {incr idx} {
        set M [lindex $MODES $idx]
        set T [lindex $TESTS $idx]
        set LFILE "${LOG_DIR}/avip_${M}.log"

        transcript file ""
        transcript file $LFILE

        echo "======================================================================"
        echo "  UVM SPI AVIP REGRESSION : ${M} (+UVM_TESTNAME=${T})"
        echo "  LOG FILE                : verification_vip/sim_avip/${LFILE}"
        echo "======================================================================"

        vsim -voptargs=+acc +UVM_TESTNAME=${T} +UVM_VERBOSITY=UVM_LOW +VERBOSE=1 work.tb_apb_spi_avip
        onfinish stop
        onbreak {resume}
        run -all
        quit -sim

        echo "Da luu log tai: verification_vip/sim_avip/${LFILE}"
        transcript file ""
    }

    echo "======================================================================"
    echo "  HOAN TAT CHAY CA 4 SPI MODES (MODE 0..3) VOI UVM SPI AVIP!"
    echo "  Kiem tra log tai: verification_vip/sim_avip/logs/avip_mode0..3.log"
    echo "======================================================================"
} else {
    if {$RUN_ARG eq "mode1"} {
        set TEST_NAME "ApbSpiAvipMode1Test"
    } elseif {$RUN_ARG eq "mode2"} {
        set TEST_NAME "ApbSpiAvipMode2Test"
    } elseif {$RUN_ARG eq "mode3"} {
        set TEST_NAME "ApbSpiAvipMode3Test"
    } else {
        set RUN_ARG   "mode0"
        set TEST_NAME "ApbSpiAvipMode0Test"
    }

    set LFILE "${LOG_DIR}/avip_${RUN_ARG}.log"
    transcript file ""
    transcript file $LFILE

    echo "======================================================================"
    echo "  UVM SPI AVIP SINGLE MODE : ${RUN_ARG} (+UVM_TESTNAME=${TEST_NAME})"
    echo "  LOG FILE                 : verification_vip/sim_avip/${LFILE}"
    echo "======================================================================"

    vsim -voptargs=+acc +UVM_TESTNAME=${TEST_NAME} +UVM_VERBOSITY=UVM_LOW +VERBOSE=1 +GUI work.tb_apb_spi_avip
    add_avip_waves
    onbreak {resume}
    run -all
    wave zoom full

    echo "Da luu log tai: verification_vip/sim_avip/${LFILE}"
    transcript file ""
}
