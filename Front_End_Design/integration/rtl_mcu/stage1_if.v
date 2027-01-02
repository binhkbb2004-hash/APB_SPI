//==============================================================================
// Module      : stage1_if
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : 1 - Instruction Fetch
// Description : Holds the PC, drives the SRAM port-A fetch address, and routes
//               the next PC through a 4-level Priority Next-PC Cascaded MUX:
//                 1 (highest) Trap/IRQ  : csr_pc_sel -> csr_pc (mtvec/mepc)
//                 2           JALR       : ex_jalr_en -> {alu_result[31:1],0}
//                 3           Branch/JAL : branch_taken -> branch_target
//                 4 (lowest)  Sequential : pc_reg + 4
//               pc_delayed re-times the PC by one cycle to match the 1-cycle
//               synchronous SRAM read, so {pc, instr} stay aligned at IF/ID.
// Note        : stall_if freezes both PC and pc_delayed. Flush of the fetched
//               instruction is done by IF_ID_Reg (NOP inject), not here.
//==============================================================================
`include "riscv_defs.vh"

module stage1_if (
    input  wire             clk,
    input  wire             rst_n,
    // ---- Hazard control ----
    input  wire             stall_if,        // freeze PC + pc_delayed
    // ---- Branch / Jump feedback (from EX) ----
    input  wire             branch_taken,    // Branch condition met or JAL
    input  wire [`XLEN-1:0] branch_target,   // ex_pc + ex_imm
    input  wire             ex_jalr_en,       // JALR active
    input  wire [`XLEN-1:0] alu_result,      // JALR target = rs1 + imm (from ALU)
    // ---- Trap redirect (from CSR_Unit at MEM) ----
    input  wire             csr_pc_sel,      // 1 = force trap/MRET redirect
    input  wire [`XLEN-1:0] csr_pc,          // mtvec (trap) or mepc (MRET)
    // ---- Unified memory port A ----
    input  wire [`XLEN-1:0] instr_from_mem,  // SRAM rdata_A (1-cycle latency)
    output wire [`XLEN-1:0] addr_A,          // SRAM fetch address = pc_reg
    // ---- To IF_ID_Reg ----
    output wire [`XLEN-1:0] if_pc,           // aligned PC   (pc_delayed)
    output wire [`XLEN-1:0] if_pc_plus_4,    // link address (pc_delayed + 4)
    output wire [`XLEN-1:0] if_instr         // fetched instruction
);

    reg [`XLEN-1:0] pc_reg;       // program counter (fetch pointer)
    reg [`XLEN-1:0] pc_delayed;   // PC re-timed 1 cycle to align with instr

    // Sequential and JALR candidate addresses
    wire [`XLEN-1:0] seq_pc  = pc_reg + 32'd4;
    wire [`XLEN-1:0] jalr_pc = {alu_result[`XLEN-1:1], 1'b0}; // clear LSB per spec

    // Priority Next-PC Cascaded MUX (level 1 highest -> level 4 lowest)
    wire [`XLEN-1:0] next_pc = csr_pc_sel  ? csr_pc        :
                               ex_jalr_en  ? jalr_pc       :
                               branch_taken? branch_target :
                                             seq_pc;

    // PC register + alignment buffer (both frozen by stall_if)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc_reg     <= `RESET_PC;
            pc_delayed <= `RESET_PC;
        end
        else if (stall_if) begin
            pc_reg     <= pc_reg;          // hold address
            pc_delayed <= pc_delayed;      // hold aligned PC
        end
        else begin
            pc_reg     <= next_pc;
            pc_delayed <= pc_reg;          // 1-cycle delay to match SRAM read
        end
    end

    assign addr_A       = pc_reg;              // fetch this cycle
    assign if_pc        = pc_delayed;          // aligned with instr_from_mem
    assign if_pc_plus_4 = pc_delayed + 32'd4;  // JAL/JALR link address
    assign if_instr     = instr_from_mem;      // instruction of pc_delayed

endmodule
