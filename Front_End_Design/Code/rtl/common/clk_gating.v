//==============================================================================
// File        : clk_gating.v
// Location    : Code/rtl/common/
// Project     : APB-SPI Hardware IP
// Description : Glitch-free Integrated Clock Gating (ICG) cell
//               Active-low D-Latch + AND gate
// Version     : 25/11/26
//==============================================================================

module clk_gating (
    input  wire PCLK,           // System clock (50 MHz)
    input  wire CLK_GATE_EN,    // Clock enable from SPI_CTRL[6]
    output wire gated_clk       // Glitch-free gated clock to SPI_Core
);

    reg en_latched;

    always @(PCLK or CLK_GATE_EN) begin
        if (!PCLK) begin
            en_latched <= CLK_GATE_EN;
        end
    end

    assign gated_clk = PCLK & en_latched;

endmodule