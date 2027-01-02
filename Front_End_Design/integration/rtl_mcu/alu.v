//==============================================================================
// Module      : alu
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Stage3)
// Description : Pure combinational arithmetic/logic unit for RV32I base ops.
//               Operand A/B arrive already resolved through the Forwarding MUX.
//               Branch condition flags are NOT generated here - the dedicated
//               Branch_Comparator handles them. Zmmul (MUL*) bypasses the ALU.
// Note        : Single combinational MUX, full case + default (no latch).
//==============================================================================
`include "riscv_defs.vh"

module alu (
    input  wire [`XLEN-1:0] A,          // operand A (Forwarding MUX A: rs1 / PC / 0)
    input  wire [`XLEN-1:0] B,          // operand B (Forwarding MUX B: rs2 / imm_ext)
    input  wire [      3:0] alu_ctrl,   // operation select (ALU_* in riscv_defs.vh)
    output reg  [`XLEN-1:0] result      // combinational result
);

    // Shift amount = low 5 bits of B  (log2(XLEN) = 5, RV32 shamt range 0..31)
    wire [4:0] shamt = B[4:0];

    // Operation MUX - one op per line, full case + default guards against latch
    always @(*) begin
        case (alu_ctrl)
            `ALU_ADD  : result = A + B;                               // add
            `ALU_SUB  : result = A - B;                               // subtract (A + ~B + 1)
            `ALU_SLL  : result = A << shamt;                          // shift left  logical
            `ALU_SRL  : result = A >> shamt;                          // shift right logical
            `ALU_SRA  : result = $signed(A) >>> shamt;                // shift right arithmetic
            `ALU_AND  : result = A & B;                               // bitwise AND
            `ALU_OR   : result = A | B;                               // bitwise OR
            `ALU_XOR  : result = A ^ B;                               // bitwise XOR
            `ALU_SLT  : result = {31'b0, ($signed(A) < $signed(B))};  // set-less-than signed   -> 0/1
            `ALU_SLTU : result = {31'b0, (A < B)};                    // set-less-than unsigned -> 0/1
            default   : result = A + B;                               // safe default -> ADD (addr calc)
        endcase
    end

endmodule
