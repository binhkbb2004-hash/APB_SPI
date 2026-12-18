set_clock_latency -source -early -min -rise  -0.450146 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -early -min -fall  -0.474031 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -late -min -rise  -0.450146 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -late -min -fall  -0.474031 [get_ports {PCLK}] -clock PCLK 
