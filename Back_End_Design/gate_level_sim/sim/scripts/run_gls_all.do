#==============================================================================
# File        : run_gls_all.do
# Location    : Back_End_Design/gate_level_sim/sim/scripts/
# Project     : APB-SPI Hardware IP
# Description : Full Gate-Level Simulation (GLS) regression script running all
#               6 Big Items (BI01..BI06) on QuestaSim.
#               Usage (from Back_End_Design/gate_level_sim/sim/):
#                 do scripts/run_gls_all.do zero    ;# Post-Route Zero-Delay GLS
#                 do scripts/run_gls_all.do ss      ;# Post-Route SS SDF 2.1 (Setup)
#                 do scripts/run_gls_all.do ff      ;# Post-Route FF SDF 2.1 (Hold)
#                 do scripts/run_gls_all.do presyn  ;# Pre-Layout Synthesis SDF
#==============================================================================

if {$argc >= 1} {
    set MODE [string tolower $1]
} else {
    set MODE "ss"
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

set LOG_DIR "logs/${MODE}"
file mkdir $LOG_DIR

# 1. Bien dich Thu vien Sky130_scl_9T + Netlist + Testbench GLS
transcript file ""
transcript file "${LOG_DIR}/compile.log"

echo "======================================================================"
echo "  BAT DAU GATE-LEVEL SIMULATION REGRESSION (BI01 .. BI06)"
echo "  - Che do  : ${MODE_LABEL}"
echo "  - Netlist : ${NETLIST_F}"
echo "  - Logs    : gate_level_sim/sim/${LOG_DIR}/"
echo "======================================================================"

quit -sim
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

vlog -F $NETLIST_F
vlog -F filelist/gls_tb.f

# 2. Chay lan luot 6 Big Item -> ghi log rieng BI01.log .. BI06.log
set BIG_ITEMS {BI01 BI02 BI03 BI04 BI05 BI06}

foreach T $BIG_ITEMS {
    transcript file ""
    transcript file "${LOG_DIR}/${T}.log"

    echo "----------------------------------------------------------------------"
    echo "  GLS (${MODE_LABEL}) -> ${T} (${LOG_DIR}/${T}.log)"
    echo "----------------------------------------------------------------------"

    eval vsim -t 1ps -voptargs="+acc" $VSIM_EXTRA +TEST=${T} +GLS_MODE=${MODE_LABEL} +VERBOSE=0 work.tb_top
    if {$USE_TCHECK} {
        do scripts/disable_sync_tcheck.do
    }
    onfinish stop
    onbreak {resume}
    run -all
    quit -sim
}

echo "======================================================================"
echo "  HOAN TAT GATE-LEVEL SIMULATION (${MODE_LABEL})!"
echo "  Kiem tra log tai: gate_level_sim/sim/${LOG_DIR}/BI01..BI06.log"
echo "======================================================================"

transcript file ""
