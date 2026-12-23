//==============================================================================
// File        : clk_gating.v
// Location    : Back_End_Design/apb_spi/rtl/common/
// Project     : APB-SPI Hardware IP
// Description : Glitch-free Integrated Clock Gating (ICG) wrapper
//               Directly instantiates Sky130 9T standard cell ICGX4
//               (Back-End synthesis & layout RTL for Sky130 9T)
// Version     : 16/12/26
//==============================================================================

module clk_gating (
    input  wire PCLK,           // System clock (50 MHz)
    input  wire CLK_GATE_EN,    // Clock enable from SPI_CTRL[6]
    output wire gated_clk       // Glitch-free gated clock to SPI_Core
);

    // Sky130 9T Integrated Clock Gating cell (latch_posedge)
    ICGX4 u_icg (
        .CK  (PCLK),
        .E   (CLK_GATE_EN),
        .ECK (gated_clk)
    );

endmodule