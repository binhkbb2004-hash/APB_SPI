if {![namespace exists ::IMEX]} { namespace eval ::IMEX {} }
set ::IMEX::dataVar [file dirname [file normalize [info script]]]
set ::IMEX::libVar ${::IMEX::dataVar}/libs

create_library_set -name lib_ss\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_ss_1.62_125_nldm.lib]
create_library_set -name lib_tt\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_tt_1.8_25_nldm.lib]
create_library_set -name lib_ff\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_ff_1.98_0_nldm.lib]
create_timing_condition -name tc_ss\
   -library_sets [list lib_ss]
create_timing_condition -name tc_tt\
   -library_sets [list lib_tt]
create_timing_condition -name tc_ff\
   -library_sets [list lib_ff]
create_rc_corner -name rc_typ\
   -pre_route_res 1\
   -post_route_res 1\
   -pre_route_cap 1\
   -post_route_cap 1\
   -post_route_cross_cap 1\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 25\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/qrcTechFile_RCgen
create_rc_corner -name rc_best\
   -pre_route_res 1\
   -post_route_res 1\
   -pre_route_cap 1\
   -post_route_cap 1\
   -post_route_cross_cap 1\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 0\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/qrcTechFile_RCgen
create_rc_corner -name rc_worst\
   -pre_route_res 1\
   -post_route_res 1\
   -pre_route_cap 1\
   -post_route_cap 1\
   -post_route_cross_cap 1\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 125\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/qrcTechFile_RCgen
create_delay_corner -name dc_ss\
   -timing_condition {tc_ss}\
   -rc_corner rc_worst
create_delay_corner -name dc_tt\
   -timing_condition {tc_tt}\
   -rc_corner rc_typ
create_delay_corner -name dc_ff\
   -timing_condition {tc_ff}\
   -rc_corner rc_best
create_constraint_mode -name cm_func\
   -sdc_files\
    [list ${::IMEX::dataVar}/mmmc/modes/cm_func/cm_func.sdc]
create_analysis_view -name av_func_tt -constraint_mode cm_func -delay_corner dc_tt
create_analysis_view -name av_func_ff -constraint_mode cm_func -delay_corner dc_ff -latency_file ${::IMEX::dataVar}/mmmc/views/av_func_ff/latency.sdc
create_analysis_view -name av_func_ss -constraint_mode cm_func -delay_corner dc_ss -latency_file ${::IMEX::dataVar}/mmmc/views/av_func_ss/latency.sdc
set_analysis_view -setup [list av_func_ss] -hold [list av_func_ff]
