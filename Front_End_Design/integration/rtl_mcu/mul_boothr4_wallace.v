//==============================================================================
// Module      : mul_boothr4_wallace
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Phase 1) -> MEM (Phase 2), pipelined 2 cycles
// Description : 32x32 integer multiplier for the Zmmul extension.
//               Phase 1 (EX, combinational):
//                 (1) sign/zero extend both operands to 33-bit per mul_op
//                 (2) Booth radix-4 recode the multiplier into 17 groups
//                 (3) generate 17 partial products (0 / +-A / +-2A, two's-comp)
//                 (4) Wallace Tree : reduce 17 -> 2 vectors with CSA 3:2
//               Internal pipeline register latches {sum_q, carry_q, mul_op_q,
//               valid_q}.
//               Phase 2 (MEM, combinational):
//                 (5) CPA : product = sum_q + carry_q
//                 (6) Hi/Lo MUX : low 32-bit (MUL) or high 32-bit (MULH*)
// Note        : Baugh-Wooley sign-ext-prevention is intentionally NOT hand
//               coded - full sign-extension + two's-complement negate is used
//               (functionally identical, gate-level optimization left to synth).
//==============================================================================
`include "riscv_defs.vh"

module mul_boothr4_wallace (
    input  wire             clk,                // gated CPU clock
    input  wire             rst_n,              // async active-low reset
    input  wire             stall_mem_advance,  // 1 = hold pipe reg (bus_stall)
    input  wire             flush_mem,          // 1 = cancel in-flight (trap)
    input  wire [`XLEN-1:0] ex_a,               // operand A = rs1 (forwarded)
    input  wire [`XLEN-1:0] ex_b,               // operand B = rs2 (forwarded)
    input  wire [      1:0] ex_mul_op,          // 00=MUL,01=MULH,10=MULHSU,11=MULHU
    input  wire             ex_is_mul,          // 1 = a MUL is dispatched this cycle
    output wire [`XLEN-1:0] mem_mul_result,     // 32-bit product (ready at MEM)
    output wire             mem_mul_valid       // 1 = MEM holds a valid MUL result
);

    //==========================================================================
    // Phase 1 (EX) - combinational multiply front-end
    //==========================================================================

    //--------------------------------------------------------------------------
    // (1) Operand sign/zero extension to 33-bit (unify signed/unsigned core)
    //--------------------------------------------------------------------------
    wire sign_a = (ex_mul_op != `MULOP_MULHU); // A signed except MULHU
    wire sign_b = ~ex_mul_op[1];               // B signed for MUL/MULH only

    wire [32:0] a_ext = sign_a ? {ex_a[`XLEN-1], ex_a} : {1'b0, ex_a}; // multiplicand
    wire [32:0] b_ext = sign_b ? {ex_b[`XLEN-1], ex_b} : {1'b0, ex_b}; // multiplier

    //--------------------------------------------------------------------------
    // (2) Multiplicand multiples and padded multiplier for Booth grouping
    //--------------------------------------------------------------------------
    wire [33:0] a1 = {a_ext[32], a_ext};       // +1*A  (34-bit, sign-extended)
    wire [33:0] a2 = {a_ext, 1'b0};            // +2*A  (34-bit, shift left 1)

    // q[j] = Q[j-1] : pad Q[-1]=0 at LSB, copy sign Q[32] to Q[33] at MSB
    wire [34:0] q  = {b_ext[32], b_ext, 1'b0};

    //--------------------------------------------------------------------------
    // (3) 17 Booth cells -> 17 partial products (66-bit, aligned to column 2i)
    //--------------------------------------------------------------------------
    wire [65:0] pp [0:16];

    genvar i;
    generate
        for (i = 0; i < 17; i = i + 1) begin : g_booth
            wire        neg_i, one_i, two_i;
            wire [33:0] mag_i;
            wire [33:0] ppm_i;

            booth_r4_encoder u_enc (
                .group (q[2*i +: 3]),          // {Q[2i+1],Q[2i],Q[2i-1]}
                .neg   (neg_i),
                .one   (one_i),
                .two   (two_i)
            );

            assign mag_i = two_i ? a2 : (one_i ? a1 : 34'd0);       // 0 / A / 2A
            assign ppm_i = neg_i ? (~mag_i + 34'd1) : mag_i;        // two's-comp if negative
            assign pp[i] = {{32{ppm_i[33]}}, ppm_i} << (2*i);       // sign-extend + place at col 2i
        end
    endgenerate

    //--------------------------------------------------------------------------
    // (4) Wallace Tree : CSA 3:2 reduction 17 -> 12 -> 8 -> 6 -> 4 -> 3 -> 2
    //--------------------------------------------------------------------------
    // Level 1 : 17 -> 12  (5 CSA, pp[15],pp[16] pass through)
    wire [65:0] s1_0,c1_0, s1_1,c1_1, s1_2,c1_2, s1_3,c1_3, s1_4,c1_4;
    csa32 u_l1_0 (.a(pp[0]),  .b(pp[1]),  .c(pp[2]),  .sum(s1_0), .carry(c1_0));
    csa32 u_l1_1 (.a(pp[3]),  .b(pp[4]),  .c(pp[5]),  .sum(s1_1), .carry(c1_1));
    csa32 u_l1_2 (.a(pp[6]),  .b(pp[7]),  .c(pp[8]),  .sum(s1_2), .carry(c1_2));
    csa32 u_l1_3 (.a(pp[9]),  .b(pp[10]), .c(pp[11]), .sum(s1_3), .carry(c1_3));
    csa32 u_l1_4 (.a(pp[12]), .b(pp[13]), .c(pp[14]), .sum(s1_4), .carry(c1_4));

    // Level 2 : 12 -> 8  (4 CSA)
    wire [65:0] s2_0,c2_0, s2_1,c2_1, s2_2,c2_2, s2_3,c2_3;
    csa32 u_l2_0 (.a(s1_0), .b(c1_0),  .c(s1_1),  .sum(s2_0), .carry(c2_0));
    csa32 u_l2_1 (.a(c1_1), .b(s1_2),  .c(c1_2),  .sum(s2_1), .carry(c2_1));
    csa32 u_l2_2 (.a(s1_3), .b(c1_3),  .c(s1_4),  .sum(s2_2), .carry(c2_2));
    csa32 u_l2_3 (.a(c1_4), .b(pp[15]),.c(pp[16]),.sum(s2_3), .carry(c2_3));

    // Level 3 : 8 -> 6  (2 CSA, s2_3,c2_3 pass through)
    wire [65:0] s3_0,c3_0, s3_1,c3_1;
    csa32 u_l3_0 (.a(s2_0), .b(c2_0), .c(s2_1), .sum(s3_0), .carry(c3_0));
    csa32 u_l3_1 (.a(c2_1), .b(s2_2), .c(c2_2), .sum(s3_1), .carry(c3_1));

    // Level 4 : 6 -> 4  (2 CSA)
    wire [65:0] s4_0,c4_0, s4_1,c4_1;
    csa32 u_l4_0 (.a(s3_0), .b(c3_0), .c(s3_1), .sum(s4_0), .carry(c4_0));
    csa32 u_l4_1 (.a(c3_1), .b(s2_3), .c(c2_3), .sum(s4_1), .carry(c4_1));

    // Level 5 : 4 -> 3  (1 CSA, c4_1 pass through)
    wire [65:0] s5_0,c5_0;
    csa32 u_l5_0 (.a(s4_0), .b(c4_0), .c(s4_1), .sum(s5_0), .carry(c5_0));

    // Level 6 : 3 -> 2  (1 CSA) -> final carry-save pair
    wire [65:0] sum_final, carry_final;
    csa32 u_l6_0 (.a(s5_0), .b(c5_0), .c(c4_1), .sum(sum_final), .carry(carry_final));

    //==========================================================================
    // Internal pipeline register (EX -> MEM) : latch carry-save pair + control
    //==========================================================================
    reg [65:0] sum_q, carry_q;
    reg [1:0]  mul_op_q;
    reg        valid_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_q    <= 66'd0;
            carry_q  <= 66'd0;
            mul_op_q <= 2'b00;
            valid_q  <= 1'b0;
        end
        else if (stall_mem_advance) begin
            sum_q    <= sum_q;          // freeze while MEM is bus-stalled
            carry_q  <= carry_q;
            mul_op_q <= mul_op_q;
            valid_q  <= valid_q;
        end
        else if (flush_mem) begin
            sum_q    <= 66'd0;          // cancel in-flight MUL on trap
            carry_q  <= 66'd0;
            mul_op_q <= 2'b00;
            valid_q  <= 1'b0;
        end
        else begin
            sum_q    <= sum_final;
            carry_q  <= carry_final;
            mul_op_q <= ex_mul_op;
            valid_q  <= ex_is_mul;      // valid only when a MUL was dispatched
        end
    end

    //==========================================================================
    // Phase 2 (MEM) - CPA + Hi/Lo select
    //==========================================================================
    // (5) single carry-propagate add of the saved pair -> full 66-bit product
    wire [65:0] product_full = sum_q + carry_q;

    // (6) MUL -> low word ; MULH/MULHSU/MULHU -> high word (bits[65:64] guard dropped)
    assign mem_mul_result = (mul_op_q == `MULOP_MUL) ? product_full[31:0]
                                                     : product_full[63:32];
    assign mem_mul_valid  = valid_q;

endmodule
