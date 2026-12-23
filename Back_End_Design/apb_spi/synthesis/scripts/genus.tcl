#==============================================================================
# File        : genus.tcl
# Location    : Back_End_Design/apb_spi/synthesis/scripts/
# Project     : APB-SPI Hardware IP
# Description : Cadence Genus (Common UI) Logic Synthesis Script for APB_SPI_top
#               Target Library : Sky130 9T (Worst-Case Corner: SS 1.62V 125C)
#               Physical PLE   : Sky130 9T Tech LEF / Cell LEF / QRC TechFile
#               System Clock   : PCLK = 50 MHz (with explicit Sky130 ICGX4)
#               Run Directory  : Back_End_Design/apb_spi/synthesis/ (Linux)
#               Usage          : mkdir -p logs && genus -log logs/genus.log -f scripts/genus.tcl
# Version     : 16/12/26
#==============================================================================

#------------------------------------------------------------------------------
# 1. Design Name & Relative Paths (Chay truc tiep tu thu muc synthesis/)
#------------------------------------------------------------------------------
set DESIGN      "APB_SPI_top"

set RTL_DIR     "../rtl"
set SDC_FILE    "../constraints/constraints.sdc"
set PDK_DIR     "../Sky130"

set OUT_DIR     "./outputs"
set RPT_DIR     "./reports"
set LOG_DIR     "./logs"

file mkdir $OUT_DIR
file mkdir $RPT_DIR
file mkdir $LOG_DIR

#------------------------------------------------------------------------------
# 2. General Genus Configuration (CUI)
#------------------------------------------------------------------------------
set_db information_level          7
set_db max_cpus_per_server        4
set_db hdl_track_filename_row_col true

# Khong tu dong chen them ICG vi thiet ke da khoi tao tuong minh ICGX4 (u_clk_gating)
set_db lp_insert_clock_gating     false

# Loai bo cac cau lenh assign noi day du thua trong netlist xuat sang Innovus (CUI)
set_db remove_assigns             true

# Duong dan RTL (bao gom ../rtl/inc cho `include "apb_spi_defs.vh") va PDK
set_db init_hdl_search_path [list \
    $RTL_DIR \
    $RTL_DIR/inc \
    $RTL_DIR/common \
    $RTL_DIR/apb \
    $RTL_DIR/spi \
]

set_db init_lib_search_path [list \
    $PDK_DIR/lib \
    $PDK_DIR/lef \
    $PDK_DIR/qrc \
]

#------------------------------------------------------------------------------
# 3. Read Target Timing Library, Physical LEF & QRC TechFile (PLE Mode)
#------------------------------------------------------------------------------
# Dung goc SS (1.62V, 125C) de dam bao worst-case setup timing khi synthesis
set LIB_FILES [list \
    $PDK_DIR/lib/sky130_ss_1.62_125_nldm.lib \
]

# Thu tu LEF bat buoc: Tech LEF (.tlef) dung dau tien, sau do den Cell LEF
set LEF_FILES [list \
    $PDK_DIR/lef/sky130_scl_9T.tlef \
    $PDK_DIR/lef/sky130_scl_9T.lef \
    $PDK_DIR/lef/sky130_scl_9T_phyCells.lef \
]

set QRC_FILE "$PDK_DIR/qrc/qrcTechFile_RCgen"

read_libs $LIB_FILES
read_physical -lef $LEF_FILES
set_db qrc_tech_file $QRC_FILE

# Kiem tra va go thuoc tinh avoid (dont_use trong .lib) cho cell ICGX4
set icg_lib_cell [get_db lib_cells */ICGX4]
if {[llength $icg_lib_cell] > 0} {
    set_db $icg_lib_cell .avoid false
    puts "INFO: Da go thuoc tinh avoid cho lib_cell ICGX4."
} else {
    puts "ERROR: Khong tim thay lib_cell ICGX4 trong thu vien .lib!"
}

#------------------------------------------------------------------------------
# 4. Read RTL Source Files & Elaborate
#------------------------------------------------------------------------------
set RTL_FILES [list \
    $RTL_DIR/common/reset_sync.v \
    $RTL_DIR/common/clk_gating.v \
    $RTL_DIR/apb/APB_decoder.v \
    $RTL_DIR/apb/register_bank.v \
    $RTL_DIR/apb/TX_fifo.v \
    $RTL_DIR/apb/RX_fifo.v \
    $RTL_DIR/apb/APB_Interface.v \
    $RTL_DIR/spi/input_conditioner.v \
    $RTL_DIR/spi/baud_gen.v \
    $RTL_DIR/spi/slave_select.v \
    $RTL_DIR/spi/shift_reg.v \
    $RTL_DIR/spi/master_fsm.v \
    $RTL_DIR/spi/slave_fsm.v \
    $RTL_DIR/spi/spi_fsm.v \
    $RTL_DIR/spi/SPI_Core.v \
    $RTL_DIR/APB_SPI_top.v \
]

read_hdl -v2001 $RTL_FILES
elaborate $DESIGN
current_design $DESIGN

check_design -all > $RPT_DIR/check_design.rpt

#------------------------------------------------------------------------------
# 5. Read Timing Constraints (SDC) & Preserve Critical Hierarchy / ICG
#------------------------------------------------------------------------------
read_sdc $SDC_FILE
check_timing_intent -verbose > $RPT_DIR/check_timing.rpt

# Bao toan cell ICGX4 (u_icg) va giu nguyen phan cap cac khoi dong bo hoa (CDC/Reset)
if {[llength [get_db insts *u_icg*]] > 0} {
    set_db [get_db insts *u_icg*] .preserve true
}
if {[llength [get_db hinsts *u_clk_gating*]] > 0} {
    set_db [get_db hinsts *u_clk_gating*] .ungroup_ok false
}
if {[llength [get_db hinsts *u_reset_sync*]] > 0} {
    set_db [get_db hinsts *u_reset_sync*] .ungroup_ok false
}
if {[llength [get_db hinsts *u_input_conditioner*]] > 0} {
    set_db [get_db hinsts *u_input_conditioner*] .ungroup_ok false
}

#------------------------------------------------------------------------------
# 6. Synthesis Execution (Generic -> Map -> Preserve Sync FFs -> Optimize)
#------------------------------------------------------------------------------
set_db syn_generic_effort medium
set_db syn_map_effort     high
set_db syn_opt_effort     high

syn_generic
syn_map

# Khoa cac Flip-Flop dong bo 2 tang (2 FF trong reset_sync + 8 FF trong input_conditioner)
# ngay sau syn_map (da map sang DFF Sky130) de syn_opt khong gop/xoa tang chong metastability
set sync_flops [concat \
    [get_db insts *u_reset_sync/*_reg*] \
    [get_db insts *u_input_conditioner/*meta*_reg*] \
    [get_db insts *u_input_conditioner/*sync*_reg*] \
]
if {[llength $sync_flops] > 0} {
    set_db $sync_flops .preserve size_ok
    puts "INFO: Da khoa preserve (size_ok) cho [llength $sync_flops] synchronizer FFs."
} else {
    puts "WARNING: Khong tim thay synchronizer FFs sau syn_map!"
}

syn_opt

#------------------------------------------------------------------------------
# 7. Generate Synthesis Reports
#------------------------------------------------------------------------------
report_qor                    > $RPT_DIR/qor.rpt
report_area                   > $RPT_DIR/area.rpt
report_gates                  > $RPT_DIR/gates.rpt
report_power                  > $RPT_DIR/power.rpt
report_timing -max_paths 10   > $RPT_DIR/timing_setup.rpt
report_timing -lint           > $RPT_DIR/timing_lint.rpt
report_design_rules           > $RPT_DIR/drc.rpt
report_clock_gating           > $RPT_DIR/clock_gating.rpt
report_messages -all          > $RPT_DIR/messages.rpt

#------------------------------------------------------------------------------
# 8. Write Output Files for Cadence Innovus (P&R) & Gate-Level Simulation
#------------------------------------------------------------------------------
write_hdl                                                            > $OUT_DIR/${DESIGN}_netlist.v
write_sdc                                                            > $OUT_DIR/${DESIGN}_mapped.sdc
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge > $OUT_DIR/${DESIGN}_mapped.sdf
write_db -to_file $OUT_DIR/${DESIGN}_syn.db

puts "=========================================================================="
puts " Synthesis Completed for $DESIGN (Sky130 9T)"
puts "   Netlist : $OUT_DIR/${DESIGN}_netlist.v"
puts "   SDC     : $OUT_DIR/${DESIGN}_mapped.sdc"
puts "   SDF     : $OUT_DIR/${DESIGN}_mapped.sdf"
puts "   Reports : $RPT_DIR/"
puts "=========================================================================="

# quit