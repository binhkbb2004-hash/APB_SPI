#==============================================================================
# File        : disable_sync_tcheck.do
# Location    : Back_End_Design/gate_level_sim/sim/scripts/
# Project     : APB-SPI Hardware IP
# Description : Disable timing checks ONLY on the asynchronous-boundary
#               synchronizer Flip-Flops (PRESETn -> reset_sync; external async
#               SPI pins -> 1st-stage meta_* FFs in input_conditioner) to avoid
#               synthetic X-propagation during deliberate async corner tests.
#               All remaining 1,212 FFs and 35 clock-gating latches retain full
#               SDF timing checks!
#==============================================================================

set SYNC_FFS [list \
    /tb_top/u_dut/u_reset_sync/meta_dff_q_reg \
    /tb_top/u_dut/u_reset_sync/sync_dff_q_reg \
    /tb_top/u_dut/u_spi_core/u_input_conditioner/meta_sclk_reg \
    /tb_top/u_dut/u_spi_core/u_input_conditioner/meta_cs_reg \
    /tb_top/u_dut/u_spi_core/u_input_conditioner/meta_mosi_reg \
    /tb_top/u_dut/u_spi_core/u_input_conditioner/meta_miso_reg \
]

foreach ff $SYNC_FFS {
    if {[catch {tcheck_set $ff OFF} err]} {
        echo "WARN: tcheck_set OFF bo qua cho $ff ($err)"
    } else {
        echo "INFO: Da tat timing check cho async synchronizer FF: $ff"
    }
}
