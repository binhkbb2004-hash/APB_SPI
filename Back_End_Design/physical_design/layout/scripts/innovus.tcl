#==============================================================================
# File        : innovus.tcl
# Location    : Back_End_Design/physical_design/layout/scripts/
# Project     : APB-SPI Hardware IP
# Description : Full RTL-to-GDSII Physical Design Script for Cadence Innovus
#               Stylus (Common UI v23.37) targeting Sky130_scl_9T
#               Inputs      : ../synthesis/outputs/APB_SPI_top_netlist.v
#                             apb_spi_mmmc.view (SS/TT/FF + QRC)
#                             ../Sky130_scl_9T/lef/{sky130_scl_9T.tlef,
#                                                   sky130_scl_9T.lef}
#               Run Dir     : Back_End_Design/physical_design/layout/ (Linux)
#               Usage (GUI) : mkdir -p logs && innovus -stylus -log logs/innovus.log -files scripts/innovus.tcl
#               Usage (Bat) : mkdir -p logs && innovus -stylus -batch -log logs/innovus.log -files scripts/innovus.tcl
#==============================================================================

#------------------------------------------------------------------------------
# 0. Setup Directories, Paths & Multi-CPU
#------------------------------------------------------------------------------
set DESIGN       "APB_SPI_top"
set PDK_DIR      "../Sky130_scl_9T"
set SYN_OUT_DIR  "../synthesis/outputs"
set MMMC_FILE    "apb_spi_mmmc.view"

set DB_DIR       "./dbs"
set RPT_DIR      "./reports"
set OUT_DIR      "./outputs"
set LOG_DIR      "./logs"

file mkdir $DB_DIR
file mkdir $RPT_DIR
file mkdir $OUT_DIR
file mkdir $LOG_DIR

set_multi_cpu_usage -local_cpu 4

#------------------------------------------------------------------------------
# 1. Import Design (MMMC, Tech/Cell LEF, Synthesized Netlist)
#------------------------------------------------------------------------------
set_db init_power_nets  VDD
set_db init_ground_nets VSS

read_mmmc $MMMC_FILE

# Thu tu LEF bat buoc: Tech LEF (.tlef) truoc, Cell LEF (.lef) sau
# (sky130_scl_9T.lef cua bo moi da gop san ANTENNA, FILL1..64, TIEHI, TIELO)
read_physical -lef [list \
    $PDK_DIR/lef/sky130_scl_9T.tlef \
    $PDK_DIR/lef/sky130_scl_9T.lef \
]

read_netlist $SYN_OUT_DIR/${DESIGN}_netlist.v
init_design

# Khoa chac chan ICGX1 (dont_use=true) de Innovus khong chen cell loi nguoc cuc tinh latch
if {[llength [get_db base_cells ICGX1]] > 0} {
    set_db [get_db base_cells ICGX1] .dont_use true
    puts "INFO: Da khoa dont_use=true cho base_cell ICGX1."
}

#------------------------------------------------------------------------------
# 2. Floorplan & Automatic Centered Pin Placement (115 I/O Pins)
#------------------------------------------------------------------------------
# Ratio (H/W) = 1.4, Core Utilization = 0.45, Core-to-Die Margin = 15.0 um (4 canh)
create_floorplan \
    -site CoreSite \
    -core_density_size {1.4 0.45 15.0 15.0 15.0 15.0} \
    -match_to_site

# Tu dong tinh khoang cach pin an toan theo kich thuoc die thuc te (tranh tran canh
# khi dien tich core thu nho nho Automatic Clock Gating cho TX_fifo / RX_fifo)
set die_bbox  [lindex [get_db current_design .bbox] 0]
set die_w     [expr {[lindex $die_bbox 2] - [lindex $die_bbox 0]}]
set die_h     [expr {[lindex $die_bbox 3] - [lindex $die_bbox 1]}]
set sp_left   [format "%.2f" [expr {min(10.5, ($die_h - 50.0) / 40.0)}]]
set sp_topbot [format "%.2f" [expr {min(9.0,  ($die_w - 50.0) / 32.0)}]]
set sp_right  [format "%.2f" [expr {min(35.0, ($die_h - 60.0) / 11.0)}]]
puts "INFO: Die = ${die_w} x ${die_h} um | Pin spacing: Left=${sp_left}, Top/Bot=${sp_topbot}, Right=${sp_right} um"

# Nhom pin dieu khien APB & bus dia chi PADDR[31:0] -> canh trai (edge 0), met3 (ngang)
edit_pin -pin {PCLK PRESETn PSEL PENABLE PWRITE PREADY PSLVERR spi_irq PADDR[*]} \
         -edge 0 -layer met3 -spread_type center -spacing $sp_left -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1

# Bus du lieu doc PRDATA[31:0] -> canh tren (edge 1), met2 (doc)
edit_pin -pin {PRDATA[*]} \
         -edge 1 -layer met2 -spread_type center -spacing $sp_topbot -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1

# Bus du lieu ghi PWDATA[31:0] -> canh duoi (edge 3), met2 (doc)
edit_pin -pin {PWDATA[*]} \
         -edge 3 -layer met2 -spread_type center -spacing $sp_topbot -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1

# Toan bo giao dien vat ly SPI (Master/Slave) -> canh phai (edge 2), met3 (ngang)
edit_pin -pin {SCLK_out CS_out[*] MOSI_out MISO_in SCLK_in CS_in MOSI_in MISO_out} \
         -edge 2 -layer met3 -spread_type center -spacing $sp_right -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1

# Kiem tra tinh hop le cua toan bo 115 pin (yeu cau: 115 legal, 0 illegal)
check_pin_assignment -out_file $RPT_DIR/checkPin.rpt

#------------------------------------------------------------------------------
# 3. Global Net Connections & Power Planning (Ring -> Stripe -> Special Route)
#------------------------------------------------------------------------------
connect_global_net VDD -type pg_pin -pin_base_name VDD -inst_base_name *
connect_global_net VSS -type pg_pin -pin_base_name VSS -inst_base_name *
connect_global_net VDD -type tie_hi -inst_base_name *
connect_global_net VSS -type tie_lo -inst_base_name *

# 3.1. Power Ring: met5 (Top/Bottom, ngang) + met4 (Left/Right, doc)
set_db add_rings_target                        default
set_db add_rings_extend_over_row               0
set_db add_rings_ignore_rows                   0
set_db add_rings_avoid_short                   0
set_db add_rings_skip_shared_inner_ring        none
set_db add_rings_stacked_via_top_layer         met5
set_db add_rings_stacked_via_bottom_layer      met1
set_db add_rings_via_using_exact_crossover_size 1
set_db add_rings_orthogonal_only               true
set_db add_rings_skip_via_on_pin               { standardcell }
set_db add_rings_skip_via_on_wire_shape        { noshape }

add_rings -nets {VDD VSS} \
          -type core_rings -follow core \
          -layer   {top met5 bottom met5 left met4 right met4} \
          -width   {top 3    bottom 3    left 3    right 3} \
          -spacing {top 2    bottom 2    left 2    right 2} \
          -offset  {top 1.8  bottom 1.8  left 1.8  right 1.8} \
          -center 1 -threshold 0 -jog_distance 0 -snap_wire_center_to_grid none

# 3.2. Power Stripes: 5 cap met4 doc, rong 1.8 um, cach 1.8 um, le trai/phai 50 um
set_db add_stripes_ignore_block_check             false
set_db add_stripes_break_at                       none
set_db add_stripes_route_over_rows_only           false
set_db add_stripes_rows_without_stripes_only      false
set_db add_stripes_extend_to_closest_target       none
set_db add_stripes_stop_at_last_wire_for_area     false
set_db add_stripes_partial_set_through_domain     false
set_db add_stripes_ignore_non_default_domains     false
set_db add_stripes_trim_antenna_back_to_shape     none
set_db add_stripes_spacing_type                   edge_to_edge
set_db add_stripes_spacing_from_block             0
set_db add_stripes_stripe_min_length              stripe_width
set_db add_stripes_stacked_via_top_layer          met5
set_db add_stripes_stacked_via_bottom_layer       met1
set_db add_stripes_via_using_exact_crossover_size false
set_db add_stripes_split_vias                     false
set_db add_stripes_orthogonal_only                true
set_db add_stripes_allow_jog                      { padcore_ring block_ring }
set_db add_stripes_skip_via_on_pin                { standardcell }
set_db add_stripes_skip_via_on_wire_shape         { noshape }

add_stripes -nets {VDD VSS} \
            -layer met4 -direction vertical \
            -width 1.8 -spacing 1.8 -number_of_sets 5 \
            -start_from left -start_offset 50 -stop_offset 50 \
            -switch_layer_over_obs false -max_same_layer_jog_length 2 \
            -pad_core_ring_top_layer_limit met5 -pad_core_ring_bottom_layer_limit met1 \
            -block_ring_top_layer_limit    met5 -block_ring_bottom_layer_limit    met1 \
            -use_wire_group 0 -snap_wire_center_to_grid none

# 3.3. Special Route (Follow Pins met1 cho tung hang cell + via len stripe met4)
set_db route_special_via_connect_to_shape { stripe }
route_special -connect core_pin \
              -layer_change_range       { met1(1) met5(5) } \
              -block_pin_target         nearest_target \
              -core_pin_target          first_after_row_end \
              -allow_jogging            1 \
              -crossover_via_layer_range { met1(1) met5(5) } \
              -nets                     { VDD VSS } \
              -allow_layer_change       1 \
              -target_via_layer_range   { met1(1) met5(5) }

check_drc -out_file $RPT_DIR/drcfloorplan.rpt
write_db $DB_DIR/01_floorplan.db

#------------------------------------------------------------------------------
# 4. Placement & Pre-CTS Optimization
#------------------------------------------------------------------------------
set_db design_process_node          130
set_db place_global_ignore_scan     true
set_db place_global_reorder_scan    false
set_db place_global_cong_effort     high
set_db place_global_uniform_density true
set_db opt_fix_fanout_load          true

place_opt_design
place_detail
check_place

time_design -pre_cts
report_congestion -overflow

write_db $DB_DIR/02_placeOpt.db

#------------------------------------------------------------------------------
# 5. Clock Tree Synthesis (CTS qua u_clk_gating & khoi Auto Discrete CG FIFO)
#------------------------------------------------------------------------------
# Khai bao buffer & inverter chuyen dung cho cay xung nhip (khong dung ICGX1)
set_db cts_buffer_cells   {CLKBUFX2 CLKBUFX4 CLKBUFX8}
set_db cts_inverter_cells {CLKINVX2 CLKINVX4 CLKINVX8}

# Lop kim loai uu tien cho nhanh than (met3-met4) va nhanh la (met2-met4)
create_route_type -name clk_trunk -top_preferred_layer met4 -bottom_preferred_layer met3
create_route_type -name clk_leaf  -top_preferred_layer met4 -bottom_preferred_layer met2
set_db cts_route_type_top   clk_trunk
set_db cts_route_type_trunk clk_trunk
set_db cts_route_type_leaf  clk_leaf

# Muc tieu do lech xung (skew <= 0.2 ns) va do doc xung (slew <= 0.12 ns < 0.15 ns lib max)
set_db cts_target_skew                0.2
set_db cts_target_max_transition_time 0.12

# Go khoa ideal_network va moi dont_touch con sot tren toan mang clock
# de CCOpt chen buffer & can bang cay clock phia sau toan bo 35 bo Clock Gating
set dt_nets [get_db nets -if {.dont_touch == true}]
if {[llength $dt_nets] > 0} {
    set_db $dt_nets .dont_touch false
}
set_interactive_constraint_modes [all_constraint_modes -active]
reset_ideal_network [get_ports PCLK]
reset_ideal_network [get_nets PCLK]
set_interactive_constraint_modes {}

# Tao dac ta cay clock va tong hop + toi uu cay clock
create_clock_tree_spec
clock_opt_design

report_clock_trees > $RPT_DIR/clock_trees.rpt
report_skew_groups > $RPT_DIR/skew_groups.rpt

# Kiem tra Setup (av_func_ss) & Hold (av_func_ff) sau CTS va sua Hold
time_design -post_cts
time_design -post_cts -hold
opt_design  -post_cts -hold
time_design -post_cts
time_design -post_cts -hold

check_place
write_db $DB_DIR/03_cts.db

#------------------------------------------------------------------------------
# 6. Routing (NanoRoute: Antenna Fixing + Timing Driven + SI Driven)
#------------------------------------------------------------------------------
set_db route_design_detail_fix_antenna      true
set_db route_design_antenna_diode_insertion true
set_db route_design_antenna_cell_name       ANTENNA
set_db route_design_with_timing_driven      true
set_db route_design_with_si_driven          true

route_design

#------------------------------------------------------------------------------
# 7. RC Extraction (tQuantus), OCV/CPPR & Post-Route Optimization
#------------------------------------------------------------------------------
set_db extract_rc_engine       post_route
set_db extract_rc_effort_level medium
extract_rc

set_db timing_analysis_type ocv
set_db timing_analysis_cppr both

time_design -post_route
time_design -post_route -hold

# Chay 2 vong toi uu hau di day (Setup + Hold + DRV) de dong sach timing ca 2 goc SS & FF
# (Neu sau 2 vong Hold WNS van < 0, co the chay them 'opt_design -post_route -hold')
opt_design  -post_route -setup -hold
time_design -post_route
time_design -post_route -hold

opt_design  -post_route -setup -hold
time_design -post_route
time_design -post_route -hold

#------------------------------------------------------------------------------
# 8. Add Fillers (Sky130_scl_9T: FILL64..FILL1) & Post-Route Physical Checks
#------------------------------------------------------------------------------
add_fillers -base_cells {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1}

# Noi chan nguon/dat VDD/VSS cho toan bo cell Filler vua chen
connect_global_net VDD -type pg_pin -pin_base_name VDD -inst_base_name *
connect_global_net VSS -type pg_pin -pin_base_name VSS -inst_base_name *

# Kiem tra 3 tieu chi vat ly hau di day (yeu cau tat ca = 0 violations)
check_drc          -out_file $RPT_DIR/drc.rpt
check_connectivity -out_file $RPT_DIR/connectivity.rpt
check_antenna      -out_file $RPT_DIR/antenna.rpt

#------------------------------------------------------------------------------
# 9. Final Post-Route Reports
#------------------------------------------------------------------------------
report_summary -out_dir $RPT_DIR/summary
report_area                        > $RPT_DIR/area.rpt
report_power                       > $RPT_DIR/power.rpt
report_timing -late  -max_paths 10 > $RPT_DIR/timing_setup.rpt
report_timing -early -max_paths 10 > $RPT_DIR/timing_hold.rpt
report_constraint -all_violators > $RPT_DIR/all_violators.rpt

#------------------------------------------------------------------------------
# 10. Save Final DB, Post-Route Netlists, SDF 2.1 (for GLS), SPEF, DEF & GDSII
#------------------------------------------------------------------------------
write_db $DB_DIR/04_postRouteOpt.db

# Netlist logic cho Gate-Level Simulation (GLS) va netlist vat ly kem VDD/VSS cho LVS
write_netlist                      $OUT_DIR/${DESIGN}_postroute.v
write_netlist -phys -include_pg_ports $OUT_DIR/${DESIGN}_lvs.v

# Xuat file tre SDF 2.1 dung cu phap Innovus Stylus v23.37:
#   -map_recrem split     : tach RECREM thanh RECOVERY + REMOVAL
#   -map_removal          : anh xa REMOVAL thanh HOLD (khop $recovery + $hold trong sky130_scl_9T.v)
#   -map_negative_checks  : loai bo timing check am tranh canh bao SDF-802 khi chay GLS
foreach {corner view_name} {ss av_func_ss ff av_func_ff} {
    set sdf_out "$OUT_DIR/${DESIGN}_${corner}.sdf"
    if {[catch {write_sdf -version 2.1 \
                          -map_recrem split \
                          -map_removal \
                          -map_negative_checks \
                          -recompute_delay_calc \
                          -target_application verilog \
                          -view $view_name \
                          $sdf_out} err1]} {
        puts "WARN: Thu fallback write_sdf co ban cho goc $corner: $err1"
        write_sdf -recompute_delay_calc -view $view_name $sdf_out
    }
}

# Xuat ky sinh SPEF (goc rc_worst) va file DEF
write_parasitics -spef_file $OUT_DIR/${DESIGN}.spef -rc_corner rc_worst
write_def -floorplan -netlist -routing $OUT_DIR/${DESIGN}.def

# Xuat GDSII hop nhat (merge) hinh hoc standard cell that tu Sky130_scl_9T/gds/
write_stream $OUT_DIR/${DESIGN}.gds \
    -map_file $PDK_DIR/gds/sky130_stream.mapFile \
    -merge    [list $PDK_DIR/gds/sky130_scl_9T.gds] \
    -unit     1000

puts "=========================================================================="
puts " Layout Flow Completed for $DESIGN (Sky130_scl_9T)"
puts "   DBs     : $DB_DIR/04_postRouteOpt.db"
puts "   Netlist : $OUT_DIR/${DESIGN}_postroute.v  (GLS)"
puts "             $OUT_DIR/${DESIGN}_lvs.v        (LVS)"
puts "   SDF     : $OUT_DIR/${DESIGN}_ss.sdf & ${DESIGN}_ff.sdf"
puts "   GDSII   : $OUT_DIR/${DESIGN}.gds (merged with sky130_scl_9T.gds)"
puts "   Reports : $RPT_DIR/"
puts "=========================================================================="

