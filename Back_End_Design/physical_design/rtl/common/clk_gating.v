//==============================================================================
// File        : clk_gating.v
// Location    : Back_End_Design/physical_design/rtl/common/
// Project     : APB-SPI Hardware IP
// Description : Glitch-free Integrated Clock Gating (ICG) wrapper built from
//               verified Sky130 9T clock/latch standard cells:
//                 CLKINVX2 (pclk_n = ~PCLK)
//               + TLATX1   (active-high latch enabled on pclk_n -> transparent
//                           when PCLK=0, latches cleanly on posedge PCLK)
//               + CLKAND2X2 (low-skew clock AND: gated_clk = PCLK & en_latched)
//               Avoids the Sky130_scl_9T ICGX1 PDK cell whose CDL/LIB latch
//               polarity is inverted (transparent on CK=1) and Verilog port
//               list (Y, D, G) mismatches LIB/LEF (ECK, E, CK).
//==============================================================================

module clk_gating (
    input  wire PCLK,           // System clock (50 MHz)
    input  wire CLK_GATE_EN,    // Clock enable from register_bank (SPI_CTRL[6] | SPI_EN | spi_en_d1)
    output wire gated_clk       // Glitch-free gated clock to SPI_Core
);

    wire pclk_n;
    wire en_latched;

    // 1. Dedicated clock inverter to derive active-low latch enable (~PCLK)
    CLKINVX2 u_clk_inv (
        .A (PCLK),
        .Y (pclk_n)
    );

    // 2. Latch transparent when PCLK=0 (pclk_n=1), holds when PCLK=1
    TLATX1 u_en_latch (
        .D  (CLK_GATE_EN),
        .G  (pclk_n),
        .Q  (en_latched),
        .QN ()
    );

    // 3. Dedicated low-skew clock AND gate
    CLKAND2X2 u_clk_and (
        .A (PCLK),
        .B (en_latched),
        .Y (gated_clk)
    );

endmodule
