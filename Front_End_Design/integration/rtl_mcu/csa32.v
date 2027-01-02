//==============================================================================
// Module      : csa32
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core (MUL Booth r4 + Wallace)
// Description : Carry-Save Adder 3:2 compressor (a row of full-adders). Takes
//               three operand vectors and compresses them into a sum vector and
//               a carry vector (already weighted x2) such that:
//                   a + b + c  ==  sum + carry
//               This is the building block of the Wallace Tree reduction.
// Note        : Pure combinational, 1 full-adder delay (~2 gates) regardless of
//               width - carry does NOT ripple horizontally. The top carry bit
//               falls off at the MSB (guard bits [65:64] are discarded later).
//==============================================================================

module csa32 #(
    parameter P_W = 66               // vector width [bit]
) (
    input  wire [P_W-1:0] a,         // operand vector 1
    input  wire [P_W-1:0] b,         // operand vector 2
    input  wire [P_W-1:0] c,         // operand vector 3
    output wire [P_W-1:0] sum,       // per-column sum   = a ^ b ^ c
    output wire [P_W-1:0] carry      // per-column carry = majority(a,b,c) << 1
);

    // Full-adder sum at each column weight
    assign sum   = a ^ b ^ c;

    // Full-adder carry pushed to the next higher column (x2 weight)
    assign carry = ((a & b) | (b & c) | (a & c)) << 1;

endmodule
