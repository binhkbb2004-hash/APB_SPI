//==============================================================================
// Module      : branch_comparator
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Stage3)
// Description : Dedicated branch-resolution unit (independent of the ALU).
//               Generates eq / lt_s / lt_u directly from the forwarded
//               operands, selects the condition by funct3, then ORs the
//               unconditional jumps to produce a single branch_taken.
// Note        : Pure combinational. Equality needs no carry chain -> short path.
//==============================================================================
`include "riscv_defs.vh"

module branch_comparator (
    input  wire [`XLEN-1:0] a_fwd,          // operand A (rs1, forwarded)
    input  wire [`XLEN-1:0] b_fwd,          // operand B (rs2, forwarded)
    input  wire [      2:0] ex_branch_type, // funct3 of the branch instruction
    input  wire             ex_branch,      // 1 = conditional branch (OP_BRANCH)
    input  wire             ex_jump,        // 1 = JAL  (always taken)
    input  wire             ex_jalr_en,     // 1 = JALR (always taken)
    output wire             branch_taken    // 1 = redirect PC to branch target
);

    // Parallel comparison primitives from the forwarded operands
    wire eq   = (a_fwd == b_fwd);                   // equal
    wire lt_s = ($signed(a_fwd) < $signed(b_fwd));  // less-than, signed
    wire lt_u = (a_fwd < b_fwd);                    // less-than, unsigned

    // Condition select by funct3 - full case + default (no latch)
    reg cond_taken;
    always @(*) begin
        case (ex_branch_type)
            `F3_BEQ  : cond_taken =  eq;    // A == B
            `F3_BNE  : cond_taken = ~eq;    // A != B
            `F3_BLT  : cond_taken =  lt_s;  // A <  B  (signed)
            `F3_BGE  : cond_taken = ~lt_s;  // A >= B  (signed)
            `F3_BLTU : cond_taken =  lt_u;  // A <  B  (unsigned)
            `F3_BGEU : cond_taken = ~lt_u;  // A >= B  (unsigned)
            default  : cond_taken = 1'b0;   // non-branch funct3 -> not taken
        endcase
    end

    // Conditional branch fires only when its test passes; JAL/JALR always fire
    assign branch_taken = (ex_branch & cond_taken) | ex_jump | ex_jalr_en;

endmodule
