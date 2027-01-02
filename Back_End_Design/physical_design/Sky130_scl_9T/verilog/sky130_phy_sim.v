//==============================================================================
// File        : sky130_phy_sim.v
// Location    : Back_End_Design/physical_design/Sky130_scl_9T/verilog/
// Project     : APB-SPI Hardware IP
// Description : Empty Verilog simulation stubs for physical-only standard cells
//               present in sky130_scl_9T.lef (ANTENNA diode and FILL cells)
//               so Post-Route Gate-Level Simulation (GLS) compiles cleanly
//               alongside sky130_scl_9T.v without modifying the original PDK.
//==============================================================================

`timescale 1ns/10ps

`celldefine
module ANTENNA (A);
    input A;
endmodule
`endcelldefine

`celldefine
module FILL1 ();
endmodule
`endcelldefine

`celldefine
module FILL2 ();
endmodule
`endcelldefine

`celldefine
module FILL4 ();
endmodule
`endcelldefine

`celldefine
module FILL8 ();
endmodule
`endcelldefine

`celldefine
module FILL16 ();
endmodule
`endcelldefine

`celldefine
module FILL32 ();
endmodule
`endcelldefine

`celldefine
module FILL64 ();
endmodule
`endcelldefine
