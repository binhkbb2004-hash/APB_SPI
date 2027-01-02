//==============================================================================
// Module      : forwarding_unit
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Scope       : combinational satellite (EX <- MEM data forwarding)
// Description : Resolves distance-1 RAW hazards without stalling. Compares the
//               EX-stage source registers against the MEM-stage destination;
//               when they match, raises fwd_a/fwd_b so the EX Forwarding MUX
//               bends wb_data straight into the ALU operand port.
// Note        : Distance-2 RAW (ID vs MEM) is handled by the Register File
//               internal write-first bypass, NOT here.
//==============================================================================
`include "riscv_defs.vh"

module forwarding_unit (
    // ---- EX-stage source operands (latched in ID_EX_Reg) -------------------
    input  wire [`REG_ADDR_W-1:0] ex_rs1_addr,   // rs1 index of instr in EX
    input  wire [`REG_ADDR_W-1:0] ex_rs2_addr,   // rs2 index of instr in EX
    input  wire                   ex_uses_rs1,   // 1 = EX instr truly reads rs1
    input  wire                   ex_uses_rs2,   // 1 = EX instr truly reads rs2
    // ---- MEM-stage producer (latched in EX_MEM_Reg) ------------------------
    input  wire [`REG_ADDR_W-1:0] mem_rd_addr,   // rd index of instr in MEM
    input  wire                   mem_reg_write, // 1 = MEM instr will write RF
    // ---- Forward selects to the EX Forwarding MUX --------------------------
    output wire                   fwd_a,         // 1 = operand A <- wb_data (MEM)
    output wire                   fwd_b          // 1 = operand B <- wb_data (MEM)
);

    // MEM producer writes a real (non-x0) register -> forwarding is meaningful
    wire mem_fwd_valid = mem_reg_write & (mem_rd_addr != {`REG_ADDR_W{1'b0}});

    // Forward only when that operand is actually read and the index matches
    assign fwd_a = ex_uses_rs1 & mem_fwd_valid & (mem_rd_addr == ex_rs1_addr);
    assign fwd_b = ex_uses_rs2 & mem_fwd_valid & (mem_rd_addr == ex_rs2_addr);

endmodule
