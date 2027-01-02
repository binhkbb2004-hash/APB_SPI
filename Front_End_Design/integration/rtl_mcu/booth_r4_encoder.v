//==============================================================================
// Module      : booth_r4_encoder
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core (MUL Booth r4 + Wallace)
// Description : Modified Booth radix-4 recoder for ONE overlapping 3-bit group
//               {b[2i+1], b[2i], b[2i-1]}. Recodes the group into one of the
//               five multiples { -2,-1,0,+1,+2 } x A using 3 control bits:
//                 neg = take two's complement (value is negative)
//                 one = select the  1*A  magnitude
//                 two = select the  2*A  magnitude
//               Recoded value = -2*b[2i+1] + b[2i] + b[2i-1]
//
//   b2 b1 b0 | value | neg one two   (algorithm illustration / truth table)
//    0  0  0 |   0   |  0   0   0
//    0  0  1 |  +1   |  0   1   0
//    0  1  0 |  +1   |  0   1   0
//    0  1  1 |  +2   |  0   0   1
//    1  0  0 |  -2   |  1   0   1
//    1  0  1 |  -1   |  1   1   0
//    1  1  0 |  -1   |  1   1   0
//    1  1  1 |   0   |  1   0   0   (magnitude 0 -> neg is don't-care)
// Note        : Pure combinational, gate-level recoding.
//==============================================================================

module booth_r4_encoder (
    input  wire [2:0] group,   // {b[2i+1], b[2i], b[2i-1]} (b[-1]=0 for i=0)
    output wire       neg,     // 1 = negative multiple (two's complement needed)
    output wire       one,     // 1 = select 1*A
    output wire       two      // 1 = select 2*A
);

    // neg = sign bit of the group (MSB)
    assign neg = group[2];

    // |value| == 1  <=>  b[2i] differs from b[2i-1]
    assign one = group[1] ^ group[0];

    // |value| == 2  <=>  group is 011 or 100
    assign two = (group[2] ^ group[1]) & ~(group[1] ^ group[0]);

endmodule
