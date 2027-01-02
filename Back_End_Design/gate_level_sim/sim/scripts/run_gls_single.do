#==============================================================================
# File        : run_gls_single.do
# Location    : Back_End_Design/gate_level_sim/sim/scripts/
# Project     : APB-SPI Hardware IP
# Description : Run a single Big Item in GLS GUI mode with waveforms and save
#               log to gate_level_sim/sim/logs/<mode>/<TEST>.log
#               Usage (from Back_End_Design/gate_level_sim/sim/):
#                 do scripts/run_gls_single.do ss BI01
#                 do scripts/run_gls_single.do ff BI04
#                 do scripts/run_gls_single.do zero BI06
#==============================================================================

if {$argc >= 1} {
    set MODE [string tolower $1]
} else {
    set MODE "ss"
}

if {$argc >= 2} {
    set TEST_NAME [string toupper $2]
} else {
    set TEST_NAME "BI01"
}

switch -- $MODE {
    "zero" {
        set NETLIST_F  "filelist/gls_postroute.f"
        set VSIM_EXTRA "+notimingchecks +nospecify"
        set USE_TCHECK 0
        set MODE_LABEL "ZERO_DELAY"
    }
    "ss" {
        set NETLIST_F  "filelist/gls_postroute.f"
        set VSIM_EXTRA "-sdfmax /tb_top/u_dut=../netlist/APB_SPI_top_ss.sdf +sdf_verbose"
        set USE_TCHECK 1
        set MODE_LABEL "POSTROUTE_SS"
    }
    "ff" {
        set NETLIST_F  "filelist/gls_postroute.f"
        set VSIM_EXTRA "-sdfmin /tb_top/u_dut=../netlist/APB_SPI_top_ff.sdf +sdf_verbose"
        set USE_TCHECK 1
        set MODE_LABEL "POSTROUTE_FF"
    }
    "presyn" {
        set NETLIST_F  "filelist/gls_presyn.f"
        set VSIM_EXTRA "-sdfmax /tb_top/u_dut=../netlist/APB_SPI_top_mapped.sdf +sdf_verbose"
        set USE_TCHECK 1
        set MODE_LABEL "PRESYN_SS"
    }
    default {
        echo "ERROR: Che do khong hop le '${MODE}'. Hay chon: zero | ss | ff | presyn"
        return
    }
}

set LOG_DIR  "logs/${MODE}"
set LOG_FILE "${LOG_DIR}/${TEST_NAME}.log"
file mkdir $LOG_DIR

transcript file ""
transcript file $LOG_FILE

echo "======================================================================"
echo "  GLS SINGLE RUN : ${MODE_LABEL} / ${TEST_NAME}"
echo "  LOG FILE       : gate_level_sim/sim/${LOG_FILE}"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -F $NETLIST_F
vlog -F filelist/gls_tb.f

eval vsim -t 1ps -voptargs="+acc" $VSIM_EXTRA +TEST=${TEST_NAME} +GLS_MODE=${MODE_LABEL} +VERBOSE=1 +GUI work.tb_top
if {$USE_TCHECK} {
    do scripts/disable_sync_tcheck.do
}

# Gom nhom song GLS phuc vu quan sat tre vat ly & debug
add wave -noupdate -divider "CLOCK / RESET / CLK_GATING"
add wave -noupdate /tb_top/PCLK
add wave -noupdate /tb_top/PRESETn
add wave -noupdate /tb_top/u_dut/w_rstn_sync
add wave -noupdate /tb_top/u_dut/w_clk_gate_en
add wave -noupdate /tb_top/u_dut/u_clk_gating/en_latched
add wave -noupdate /tb_top/u_dut/u_clk_gating/gated_clk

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
add wave -noupdate /tb_top/u_dut/w_tx_empty
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_tx_full
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_rx_empty
add wave -noupdate /tb_top/u_dut/u_apb_interface/w_rx_full
add wave -noupdate /tb_top/u_dut/u_apb_interface/u_register_bank/rx_overrun_reg

onbreak {resume}
run -all
wave zoom full

echo "Da luu log GLS tai: gate_level_sim/sim/${LOG_FILE}"
transcript file ""
