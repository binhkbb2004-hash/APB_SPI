//==============================================================================
// Module      : extend
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : ID (Stage2)
// Description : Immediate Generator - reassembles the scattered immediate bits
//               of each RV32I format and sign-extends to 32-bit (imm_ext).
//               Drives ALU operand B / branch & jump target computation.
// Note        : Pure combinational. Only instr[31:7] is actually used.
//==============================================================================
`include "riscv_defs.vh"

module extend (
    input  wire [`XLEN-1:0] instr,      // instruction word (only [31:7] used)
    input  wire [      2:0] imm_src,    // format select (IMM_* in riscv_defs.vh)
    output reg  [`XLEN-1:0] imm_ext     // assembled + sign-extended immediate
);

    // Assemble immediate per format - full case + default (no latch)
    always @(*) begin
        case (imm_src)
            // I-Type: imm[11:0] = instr[31:20]                       (lw, addi, jalr)
            `IMM_I  : imm_ext = {{20{instr[31]}}, instr[31:20]};

            // S-Type: imm[11:5]=instr[31:25], imm[4:0]=instr[11:7]   (sw, sh, sb)
            `IMM_S  : imm_ext = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            // B-Type: imm[12|11|10:5|4:1|0]=instr31|7|30:25|11:8|0   (branches)
            `IMM_B  : imm_ext = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};

            // U-Type: imm[31:12]=instr[31:12], low 12 = 0, no sign   (lui, auipc)
            `IMM_U  : imm_ext = {instr[31:12], 12'b0};

            // J-Type: imm[20|19:12|11|10:1|0]=instr31|19:12|20|30:21|0 (jal)
            `IMM_J  : imm_ext = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};

            default : imm_ext = {{20{instr[31]}}, instr[31:20]};  // default -> I-Type
        endcase
    end

endmodule
