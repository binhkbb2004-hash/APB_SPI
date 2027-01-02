#######################################################
#                                                     
#  Innovus Command Logging File                     
#  Created on Sun Dec 27 07:02:24 2026                
#                                                     
#######################################################

#@(#)CDS: Innovus v23.37-s090_1 (64bit) 02/09/2026 16:09 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: NanoRoute 23.37-s090_1 NR260126-2134/23_17-UB (database version 18.20.682_1) {superthreading v2.20}
#@(#)CDS: AAE 23.17-s025 (64bit) 02/09/2026 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: CTE 23.17-s038_1 () Feb  4 2026 22:23:13 ( )
#@(#)CDS: SYNTECH 23.17-s006_1 () Jan 20 2026 01:15:57 ( )
#@(#)CDS: CPE v23.17-s060
#@(#)CDS: IQuantus/TQuantus 23.1.1-s583 (64bit) Mon Nov 24 21:09:39 PST 2025 (Linux 3.10.0-693.el7.x86_64)

#@ source scripts/innovus.tcl
#@ Begin verbose source (pre): source scripts/innovus.tcl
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
set_db init_power_nets  VDD
set_db init_ground_nets VSS
read_mmmc $MMMC_FILE
#@ Begin verbose source apb_spi_mmmc.view (pre)
create_library_set -name lib_ss \
    -timing [list ../Sky130_scl_9T/lib/sky130_ss_1.62_125_nldm.lib]
create_library_set -name lib_tt \
    -timing [list ../Sky130_scl_9T/lib/sky130_tt_1.8_25_nldm.lib]
create_library_set -name lib_ff \
    -timing [list ../Sky130_scl_9T/lib/sky130_ff_1.98_0_nldm.lib]
create_timing_condition -name tc_ss \
    -library_sets [list lib_ss]
create_timing_condition -name tc_tt \
    -library_sets [list lib_tt]
create_timing_condition -name tc_ff \
    -library_sets [list lib_ff]
create_rc_corner -name rc_worst \
    -temperature 125 \
    -qrc_tech ../Sky130_scl_9T/qrc/qrcTechFile_RCgen
create_rc_corner -name rc_typ \
    -temperature 25 \
    -qrc_tech ../Sky130_scl_9T/qrc/qrcTechFile_RCgen
create_rc_corner -name rc_best \
    -temperature 0 \
    -qrc_tech ../Sky130_scl_9T/qrc/qrcTechFile_RCgen
create_delay_corner -name dc_ss \
    -timing_condition tc_ss \
    -rc_corner        rc_worst
create_delay_corner -name dc_tt \
    -timing_condition tc_tt \
    -rc_corner        rc_typ
create_delay_corner -name dc_ff \
    -timing_condition tc_ff \
    -rc_corner        rc_best
create_constraint_mode -name cm_func \
    -sdc_files [list ../constraints/constraints_layout.sdc]
create_analysis_view -name av_func_ss \
    -constraint_mode cm_func \
    -delay_corner    dc_ss
create_analysis_view -name av_func_tt \
    -constraint_mode cm_func \
    -delay_corner    dc_tt
create_analysis_view -name av_func_ff \
    -constraint_mode cm_func \
    -delay_corner    dc_ff
set_analysis_view \
    -setup [list av_func_ss] \
    -hold  [list av_func_ff]
#@ End verbose source apb_spi_mmmc.view
read_physical -lef [list \
    $PDK_DIR/lef/sky130_scl_9T.tlef \
    $PDK_DIR/lef/sky130_scl_9T.lef \
]
read_netlist $SYN_OUT_DIR/${DESIGN}_netlist.v
init_design
if {[llength [get_db base_cells ICGX1]] > 0} {
set_db [get_db base_cells ICGX1] .dont_use true
puts "INFO: Da khoa dont_use=true cho base_cell ICGX1."
}
create_floorplan \
    -site CoreSite \
    -core_density_size {1.4 0.45 15.0 15.0 15.0 15.0} \
    -match_to_site
set die_bbox  [lindex [get_db current_design .bbox] 0]
set die_w     [expr {[lindex $die_bbox 2] - [lindex $die_bbox 0]}]
set die_h     [expr {[lindex $die_bbox 3] - [lindex $die_bbox 1]}]
set sp_left   [format "%.2f" [expr {min(10.5, ($die_h - 50.0) / 40.0)}]]
set sp_topbot [format "%.2f" [expr {min(9.0,  ($die_w - 50.0) / 32.0)}]]
set sp_right  [format "%.2f" [expr {min(35.0, ($die_h - 60.0) / 11.0)}]]
puts "INFO: Die = ${die_w} x ${die_h} um | Pin spacing: Left=${sp_left}, Top/Bot=${sp_topbot}, Right=${sp_right} um"
edit_pin -pin {PCLK PRESETn PSEL PENABLE PWRITE PREADY PSLVERR spi_irq PADDR[*]} \
         -edge 0 -layer met3 -spread_type center -spacing $sp_left -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1
edit_pin -pin {PRDATA[*]} \
         -edge 1 -layer met2 -spread_type center -spacing $sp_topbot -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1
edit_pin -pin {PWDATA[*]} \
         -edge 3 -layer met2 -spread_type center -spacing $sp_topbot -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1
edit_pin -pin {SCLK_out CS_out[*] MOSI_out MISO_in SCLK_in CS_in MOSI_in MISO_out} \
         -edge 2 -layer met3 -spread_type center -spacing $sp_right -unit micron \
         -snap track -fix_overlap 1 -fixed_pin 1
check_pin_assignment -out_file $RPT_DIR/checkPin.rpt
connect_global_net VDD -type pg_pin -pin_base_name VDD -inst_base_name *
connect_global_net VSS -type pg_pin -pin_base_name VSS -inst_base_name *
connect_global_net VDD -type tie_hi -inst_base_name *
connect_global_net VSS -type tie_lo -inst_base_name *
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
set_db cts_buffer_cells   {CLKBUFX2 CLKBUFX4 CLKBUFX8}
set_db cts_inverter_cells {CLKINVX2 CLKINVX4 CLKINVX8}
create_route_type -name clk_trunk -top_preferred_layer met4 -bottom_preferred_layer met3
create_route_type -name clk_leaf  -top_preferred_layer met4 -bottom_preferred_layer met2
set_db cts_route_type_top   clk_trunk
set_db cts_route_type_trunk clk_trunk
set_db cts_route_type_leaf  clk_leaf
set_db cts_target_skew                0.2
set_db cts_target_max_transition_time 0.12
set dt_nets [get_db nets -if {.dont_touch == true}]
if {[llength $dt_nets] > 0} {...}
set_interactive_constraint_modes [all_constraint_modes -active]
reset_ideal_network [get_ports PCLK]
reset_ideal_network [get_nets PCLK]
set_interactive_constraint_modes {}
create_clock_tree_spec
clock_opt_design
report_clock_trees > $RPT_DIR/clock_trees.rpt
report_skew_groups > $RPT_DIR/skew_groups.rpt
time_design -post_cts
time_design -post_cts -hold
opt_design  -post_cts -hold
time_design -post_cts
time_design -post_cts -hold
check_place
write_db $DB_DIR/03_cts.db
set_db route_design_detail_fix_antenna      true
set_db route_design_antenna_diode_insertion true
set_db route_design_antenna_cell_name       ANTENNA
set_db route_design_with_timing_driven      true
set_db route_design_with_si_driven          true
route_design
set_db extract_rc_engine       post_route
set_db extract_rc_effort_level medium
extract_rc
set_db timing_analysis_type ocv
set_db timing_analysis_cppr both
time_design -post_route
time_design -post_route -hold
opt_design  -post_route -setup -hold
time_design -post_route
time_design -post_route -hold
opt_design  -post_route -setup -hold
time_design -post_route
time_design -post_route -hold
add_fillers -base_cells {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1}
connect_global_net VDD -type pg_pin -pin_base_name VDD -inst_base_name *
connect_global_net VSS -type pg_pin -pin_base_name VSS -inst_base_name *
check_drc          -out_file $RPT_DIR/drc.rpt
check_connectivity -out_file $RPT_DIR/connectivity.rpt
check_antenna      -out_file $RPT_DIR/antenna.rpt
report_summary -out_dir $RPT_DIR/summary
report_area                        > $RPT_DIR/area.rpt
report_power                       > $RPT_DIR/power.rpt
report_timing -late  -max_paths 10 > $RPT_DIR/timing_setup.rpt
report_timing -early -max_paths 10 > $RPT_DIR/timing_hold.rpt
report_constraint -all_violators > $RPT_DIR/all_violators.rpt
write_db $DB_DIR/04_postRouteOpt.db
write_netlist                      $OUT_DIR/${DESIGN}_postroute.v
write_netlist -phys -include_pg_ports $OUT_DIR/${DESIGN}_lvs.v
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
write_parasitics -spef_file $OUT_DIR/${DESIGN}.spef -rc_corner rc_worst
write_def -floorplan -netlist -routing $OUT_DIR/${DESIGN}.def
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
#@ End verbose source: scripts/innovus.tcl
