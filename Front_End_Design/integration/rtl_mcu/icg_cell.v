//==============================================================================
// Module      : icg_cell
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core (PMU)
// Description : Behavioral model of a standard Integrated Clock-Gating cell.
//               A low (active) transparent latch samples 'enable' only while
//               clk_in is low, so the AND gate never chops a clock pulse ->
//               glitch-free gated clock.
// Note        : The latch here is INTENTIONAL (it is what a real ICG cell is).
//               For ASIC synthesis, replace with the library ICG primitive
//               (e.g. CKLNQD*); this model is for simulation / portability.
//==============================================================================

module icg_cell (
    input  wire clk_in,     // free-running source clock
    input  wire enable,     // active-high clock enable (from PMU)
    output wire clk_out     // gated clock
);

    reg en_latched;         // EN captured on the low phase of clk_in

    // Low-level transparent latch : update while clk_in=0, hold while clk_in=1
    always @(*) begin
        if (!clk_in) en_latched = enable;
        else         en_latched = en_latched;   // hold (intentional latch)
    end

    // AND the stable latched enable with the clock
    assign clk_out = clk_in & en_latched;

endmodule
