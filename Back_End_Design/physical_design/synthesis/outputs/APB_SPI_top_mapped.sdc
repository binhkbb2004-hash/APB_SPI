# ####################################################################

#  Created by Genus(TM) Synthesis Solution 23.17-s085_1 on Sun Dec 27 06:59:18 +07 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design APB_SPI_top

create_clock -name "PCLK" -period 20.0 -waveform {0.0 10.0} [get_ports PCLK]
set_clock_transition 0.1 [get_clocks PCLK]
set_dont_touch_network [get_clocks PCLK]
group_path -name cg_enable_group_PCLK -through [list \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST33/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST34/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST1/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST2/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST3/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST4/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST5/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST11/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST12/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST13/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST14/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST15/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST16/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST17/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST18/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST19/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST20/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST21/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST22/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST23/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST24/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST25/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST26/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST27/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST28/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST29/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST30/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST31/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST32/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST33/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST34/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST1/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST2/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST3/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST4/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST5/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST11/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST12/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST13/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST14/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST15/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST16/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST17/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST18/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST19/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST20/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST21/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST22/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST23/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST24/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST25/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST26/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST27/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST28/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST29/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST30/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST31/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST32/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST33/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST34/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST1/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST2/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST3/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST4/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST5/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST11/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST12/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST13/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST14/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST15/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST16/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST17/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST18/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST19/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST20/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST21/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST22/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST23/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST24/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST25/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST26/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST27/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST28/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST29/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST30/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST31/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST32/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST33/enable]  \
  [get_pins u_apb_interface/u_register_bank/RC_CG_HIER_INST34/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST1/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST2/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST3/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST4/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST5/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST11/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST12/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST13/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST14/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST15/enable]  \
  [get_pins u_apb_interface/u_rx_fifo/RC_CG_HIER_INST16/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST17/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST18/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST19/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST20/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST21/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST22/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST23/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST24/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST25/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST26/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST27/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST28/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST29/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST30/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST31/enable]  \
  [get_pins u_apb_interface/u_tx_fifo/RC_CG_HIER_INST32/enable] ]
set_load -pin_load 0.05 [get_ports {PRDATA[31]}]
set_load -pin_load 0.05 [get_ports {PRDATA[30]}]
set_load -pin_load 0.05 [get_ports {PRDATA[29]}]
set_load -pin_load 0.05 [get_ports {PRDATA[28]}]
set_load -pin_load 0.05 [get_ports {PRDATA[27]}]
set_load -pin_load 0.05 [get_ports {PRDATA[26]}]
set_load -pin_load 0.05 [get_ports {PRDATA[25]}]
set_load -pin_load 0.05 [get_ports {PRDATA[24]}]
set_load -pin_load 0.05 [get_ports {PRDATA[23]}]
set_load -pin_load 0.05 [get_ports {PRDATA[22]}]
set_load -pin_load 0.05 [get_ports {PRDATA[21]}]
set_load -pin_load 0.05 [get_ports {PRDATA[20]}]
set_load -pin_load 0.05 [get_ports {PRDATA[19]}]
set_load -pin_load 0.05 [get_ports {PRDATA[18]}]
set_load -pin_load 0.05 [get_ports {PRDATA[17]}]
set_load -pin_load 0.05 [get_ports {PRDATA[16]}]
set_load -pin_load 0.05 [get_ports {PRDATA[15]}]
set_load -pin_load 0.05 [get_ports {PRDATA[14]}]
set_load -pin_load 0.05 [get_ports {PRDATA[13]}]
set_load -pin_load 0.05 [get_ports {PRDATA[12]}]
set_load -pin_load 0.05 [get_ports {PRDATA[11]}]
set_load -pin_load 0.05 [get_ports {PRDATA[10]}]
set_load -pin_load 0.05 [get_ports {PRDATA[9]}]
set_load -pin_load 0.05 [get_ports {PRDATA[8]}]
set_load -pin_load 0.05 [get_ports {PRDATA[7]}]
set_load -pin_load 0.05 [get_ports {PRDATA[6]}]
set_load -pin_load 0.05 [get_ports {PRDATA[5]}]
set_load -pin_load 0.05 [get_ports {PRDATA[4]}]
set_load -pin_load 0.05 [get_ports {PRDATA[3]}]
set_load -pin_load 0.05 [get_ports {PRDATA[2]}]
set_load -pin_load 0.05 [get_ports {PRDATA[1]}]
set_load -pin_load 0.05 [get_ports {PRDATA[0]}]
set_load -pin_load 0.05 [get_ports PREADY]
set_load -pin_load 0.05 [get_ports PSLVERR]
set_load -pin_load 0.05 [get_ports spi_irq]
set_load -pin_load 0.1 [get_ports SCLK_out]
set_load -pin_load 0.1 [get_ports {CS_out[3]}]
set_load -pin_load 0.1 [get_ports {CS_out[2]}]
set_load -pin_load 0.1 [get_ports {CS_out[1]}]
set_load -pin_load 0.1 [get_ports {CS_out[0]}]
set_load -pin_load 0.1 [get_ports MOSI_out]
set_load -pin_load 0.1 [get_ports MISO_out]
set_false_path -from [list \
  [get_ports PRESETn]  \
  [get_ports MOSI_in]  \
  [get_ports CS_in]  \
  [get_ports SCLK_in]  \
  [get_ports MISO_in] ]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports PSEL]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports PENABLE]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports PWRITE]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[31]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[30]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[29]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[28]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[27]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[26]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[25]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[24]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[23]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[22]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[21]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[20]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[19]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[18]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[17]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[16]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[15]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[14]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[13]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[12]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[11]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[10]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[9]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[8]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[7]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[6]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[5]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[4]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[3]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[2]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[1]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PADDR[0]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[31]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[30]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[29]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[28]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[27]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[26]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[25]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[24]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[23]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[22]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[21]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[20]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[19]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[18]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[17]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[16]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[15]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[14]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[13]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[12]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[11]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[10]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[9]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[8]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[7]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[6]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[5]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[4]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[3]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[2]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[1]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PWDATA[0]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports PSEL]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports PENABLE]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports PWRITE]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[31]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[30]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[29]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[28]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[27]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[26]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[25]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[24]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[23]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[22]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[21]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[20]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[19]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[18]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[17]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[16]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[15]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[14]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[13]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[12]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[11]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[10]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[9]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[8]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[7]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[6]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[5]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[4]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[3]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[2]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[1]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PADDR[0]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[31]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[30]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[29]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[28]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[27]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[26]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[25]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[24]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[23]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[22]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[21]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[20]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[19]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[18]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[17]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[16]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[15]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[14]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[13]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[12]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[11]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[10]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[9]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[8]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[7]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[6]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[5]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[4]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[3]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[2]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[1]}]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PWDATA[0]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[31]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[30]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[29]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[28]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[27]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[26]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[25]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[24]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[23]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[22]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[21]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[20]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[19]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[18]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[17]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[16]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[15]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[14]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[13]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[12]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[11]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[10]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[9]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[8]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[7]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[6]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[5]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[4]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[3]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[2]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[1]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {PRDATA[0]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports PREADY]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports PSLVERR]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports spi_irq]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[31]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[30]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[29]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[28]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[27]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[26]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[25]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[24]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[23]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[22]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[21]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[20]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[19]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[18]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[17]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[16]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[15]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[14]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[13]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[12]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[11]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[10]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[9]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[8]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[7]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[6]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[5]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[4]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[3]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[2]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[1]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {PRDATA[0]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports PREADY]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports PSLVERR]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports spi_irq]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports MISO_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports SCLK_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports CS_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports MOSI_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports MISO_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports SCLK_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports CS_in]
set_input_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports MOSI_in]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports SCLK_out]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {CS_out[3]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {CS_out[2]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {CS_out[1]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports {CS_out[0]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports MOSI_out]
set_output_delay -clock [get_clocks PCLK] -add_delay -max 4.0 [get_ports MISO_out]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports SCLK_out]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {CS_out[3]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {CS_out[2]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {CS_out[1]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports {CS_out[0]}]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports MOSI_out]
set_output_delay -clock [get_clocks PCLK] -add_delay -min 0.5 [get_ports MISO_out]
set_max_fanout 16.000 [current_design]
set_max_transition 0.6 [current_design]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports PRESETn]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports PSEL]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports PENABLE]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports PWRITE]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[31]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[30]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[29]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[28]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[27]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[26]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[25]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[24]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[23]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[22]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[21]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[20]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[19]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[18]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[17]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[16]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[15]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[14]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[13]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[12]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[11]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[10]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[9]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[8]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[7]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[6]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[5]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[4]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[3]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[2]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[1]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PADDR[0]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[31]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[30]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[29]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[28]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[27]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[26]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[25]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[24]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[23]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[22]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[21]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[20]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[19]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[18]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[17]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[16]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[15]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[14]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[13]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[12]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[11]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[10]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[9]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[8]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[7]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[6]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[5]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[4]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[3]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[2]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[1]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports {PWDATA[0]}]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports MISO_in]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports SCLK_in]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports CS_in]
set_driving_cell -lib_cell BUFX4 -library sky130_ss_1.62_125 -pin "Y" [get_ports MOSI_in]
set_dont_touch [get_cells u_clk_gating/u_en_latch]
set_dont_use true [get_lib_cells sky130_ss_1.62_125/ICGX1]
set_clock_uncertainty -setup 0.5 [get_clocks PCLK]
set_clock_uncertainty -hold 0.2 [get_clocks PCLK]
