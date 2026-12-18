set_clock_latency -source -early -max -rise  -1.10271 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -early -max -fall  -1.18914 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -late -max -rise  -1.10271 [get_ports {PCLK}] -clock PCLK 
set_clock_latency -source -late -max -fall  -1.18914 [get_ports {PCLK}] -clock PCLK 
