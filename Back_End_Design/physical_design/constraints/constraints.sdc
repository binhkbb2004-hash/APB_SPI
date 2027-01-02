#==============================================================================
# File        : constraints.sdc
# Location    : Back_End_Design/physical_design/constraints/
# Project     : APB-SPI Hardware IP
# Description : Synopsys Design Constraints (SDC) for Cadence Genus Synthesis
#               Target Library : Sky130_scl_9T (Units: Time = 1ns, Cap = 1pF)
#               System Clock   : PCLK = 50 MHz (Period = 20.0 ns)
#               Covers PCLK / gated_clk propagation (u_clk_gating + Auto FIFO CG),
#               APB 3.0 I/O timing, asynchronous PRESETn & SPI external inputs,
#               driving cell & load
# Version     : 16/12/26
#==============================================================================

set sdc_version 2.0

#------------------------------------------------------------------------------
# 1. Clock Definition (PCLK = 50 MHz -> Period = 20.0 ns, 50% Duty Cycle)
#------------------------------------------------------------------------------
set CLK_PERIOD      20.0
set CLK_HALF_PERIOD [expr {$CLK_PERIOD / 2.0}]

create_clock -name PCLK -period $CLK_PERIOD -waveform [list 0.0 $CLK_HALF_PERIOD] [get_ports PCLK]

# Pre-CTS clock uncertainty (bao gom jitter + uoc luong skew CTS + OCV margin)
set_clock_uncertainty -setup 0.50 [get_clocks PCLK]
set_clock_uncertainty -hold  0.20 [get_clocks PCLK]

# Clock transition phai <= 0.15 ns (max_transition tren chan CK cua cell Sky130 9T)
set_clock_transition 0.10 [get_clocks PCLK]

# Giu nguyen mang clock o buoc pre-CTS synthesis (CTS se do Innovus CCOpt xu ly)
set_dont_touch_network [get_clocks PCLK]

#------------------------------------------------------------------------------
# 2. Asynchronous Reset (PRESETn -> 2-FF Reset Synchronizer u_reset_sync)
#------------------------------------------------------------------------------
# PRESETn duoc dong bo hoa noi bo qua u_reset_sync (Async Assert, Sync De-assert)
set_false_path -from [get_ports PRESETn]

#------------------------------------------------------------------------------
# 3. Input / Output Delay Constraints (tuong ung 20% chu ky = 4.0 ns cho max)
#------------------------------------------------------------------------------
# 3.1. Nhom ngo vao dong bo AMBA 3 APB Bus (mien PCLK)
set apb_inputs [get_ports {PSEL PENABLE PWRITE PADDR[*] PWDATA[*]}]
set_input_delay -clock PCLK -max 4.0 $apb_inputs
set_input_delay -clock PCLK -min 0.5 $apb_inputs

# 3.2. Nhom ngo ra dong bo AMBA 3 APB Bus & Interrupt (mien PCLK)
# (Combinational path PSEL/PENABLE/PWRITE/PADDR -> PRDATA/PSLVERR co budget ~11.5 ns)
set apb_outputs [get_ports {PRDATA[*] PREADY PSLVERR spi_irq}]
set_output_delay -clock PCLK -max 4.0 $apb_outputs
set_output_delay -clock PCLK -min 0.5 $apb_outputs

# 3.3. Nhom ngo vao vat ly SPI bat dong bo (qua 2-FF synchronizer input_conditioner)
# Luu y: SCLK_in duoc lay mau du lieu (oversampling) theo gated_clk, khong phai clock
set spi_async_inputs [get_ports {MISO_in SCLK_in CS_in MOSI_in}]
set_input_delay -clock PCLK -max 4.0 $spi_async_inputs
set_input_delay -clock PCLK -min 0.5 $spi_async_inputs
set_false_path -from $spi_async_inputs

# 3.4. Nhom ngo ra vat ly SPI Master/Slave (phat tu mien gated_clk dong bo PCLK)
set spi_outputs [get_ports {SCLK_out CS_out[*] MOSI_out MISO_out}]
set_output_delay -clock PCLK -max 4.0 $spi_outputs
set_output_delay -clock PCLK -min 0.5 $spi_outputs

#------------------------------------------------------------------------------
# 4. Input Driving Cell & Output Capacitive Load (Sky130 9T: cap unit = 1 pF)
#------------------------------------------------------------------------------
# Gan cell lai chuan BUFX4 (chan ra Y) cho tat ca ngo vao tru PCLK
set all_data_inputs [remove_from_collection [all_inputs] [get_ports PCLK]]
set_driving_cell -lib_cell BUFX4 -pin Y $all_data_inputs

# Tai dien dung ngo ra (on-chip APB/IRQ = 0.05 pF; giao dien SPI = 0.10 pF)
set_load 0.05 $apb_outputs
set_load 0.10 $spi_outputs

#------------------------------------------------------------------------------
# 5. Design Rule Constraints (DRC)
#------------------------------------------------------------------------------
# Gioi han max transition cho tin hieu data (lib default_max_transition = 0.60 ns)
set_max_transition 0.60 [current_design]

# Gioi han fanout toi da de tranh nghen tai & ho tro dat chan/di day tot trong Innovus
set_max_fanout 16 [current_design]
