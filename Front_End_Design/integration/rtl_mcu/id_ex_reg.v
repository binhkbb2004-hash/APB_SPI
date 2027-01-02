//==============================================================================
// Module      : id_ex_reg
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Boundary    : ID (Stage2) -> EX (Stage3)
// Description : ID/EX pipeline register. Latches the decoded control bundle,
//               operands, immediate, PC context and source/dest indices. On
//               flush it inserts a bubble (all side-effect control forced 0,
//               instr -> NOP). Flush is driven by (flush_id | flush_id_ex):
//               branch/trap OR load/mul-use stall. Stall freezes (bus_stall).
// Note        : Priority reset > flush > stall > latch.
//==============================================================================
`include "riscv_defs.vh"

module id_ex_reg (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             flush,            // flush_id | flush_id_ex -> bubble
    input  wire             stall,            // bus_stall -> hold

    // ---- Inputs from Stage2_ID : data ----
    input  wire [`XLEN-1:0] id_rs1_data,
    input  wire [`XLEN-1:0] id_rs2_data,
    input  wire [`XLEN-1:0] id_imm_ext,
    input  wire [`XLEN-1:0] id_pc,
    input  wire [`XLEN-1:0] id_pc_plus_4,
    input  wire [`XLEN-1:0] id_instr,
    input  wire [`REG_ADDR_W-1:0] id_rd_addr,
    input  wire [`REG_ADDR_W-1:0] id_rs1_addr,
    input  wire [`REG_ADDR_W-1:0] id_rs2_addr,
    // ---- Inputs from Stage2_ID : control ----
    input  wire             id_uses_rs1,
    input  wire             id_uses_rs2,
    input  wire [3:0]       id_alu_ctrl,
    input  wire             id_alu_src,
    input  wire [1:0]       id_alu_srcA,
    input  wire [1:0]       id_result_src,
    input  wire             id_branch,
    input  wire [2:0]       id_branch_type,
    input  wire             id_jump,
    input  wire             id_jalr_en,
    input  wire             id_mem_read,
    input  wire             id_mem_write,
    input  wire             id_reg_write,
    input  wire [1:0]       id_mem_size,
    input  wire             id_mem_uns,
    input  wire             id_is_mul,
    input  wire [1:0]       id_mul_op,
    input  wire [`CSR_ADDR_W-1:0] id_csr_addr,
    input  wire [1:0]       id_csr_op,
    input  wire             id_csr_read,
    input  wire             id_csr_write,
    input  wire             id_is_ecall,
    input  wire             id_is_ebreak,
    input  wire             id_is_mret,
    input  wire             id_illegal,
    input  wire             id_sleep_req,

    // ---- Outputs to Stage3_EX : data ----
    output reg  [`XLEN-1:0] ex_rs1_data,
    output reg  [`XLEN-1:0] ex_rs2_data,
    output reg  [`XLEN-1:0] ex_imm,
    output reg  [`XLEN-1:0] ex_pc,
    output reg  [`XLEN-1:0] ex_pc_plus_4,
    output reg  [`XLEN-1:0] ex_instr,
    output reg  [`REG_ADDR_W-1:0] ex_rd_addr,
    output reg  [`REG_ADDR_W-1:0] ex_rs1_addr,
    output reg  [`REG_ADDR_W-1:0] ex_rs2_addr,
    // ---- Outputs to Stage3_EX : control ----
    output reg              ex_uses_rs1,
    output reg              ex_uses_rs2,
    output reg  [3:0]       ex_alu_ctrl,
    output reg              ex_alu_src,
    output reg  [1:0]       ex_alu_srcA,
    output reg  [1:0]       ex_result_src,
    output reg              ex_branch,
    output reg  [2:0]       ex_branch_type,
    output reg              ex_jump,
    output reg              ex_jalr_en,
    output reg              ex_mem_read,
    output reg              ex_mem_write,
    output reg              ex_reg_write,
    output reg  [1:0]       ex_mem_size,
    output reg              ex_mem_uns,
    output reg              ex_is_mul,
    output reg  [1:0]       ex_mul_op,
    output reg  [`CSR_ADDR_W-1:0] ex_csr_addr,
    output reg  [1:0]       ex_csr_op,
    output reg              ex_csr_read,
    output reg              ex_csr_write,
    output reg              ex_is_ecall,
    output reg              ex_is_ebreak,
    output reg              ex_is_mret,
    output reg              ex_illegal,
    output reg              ex_sleep_req
);

    // Bubble = NOP : zero every side-effect control (data cleared for determinism)
    task set_bubble;
        begin
            ex_rs1_data   <= {`XLEN{1'b0}};
            ex_rs2_data   <= {`XLEN{1'b0}};
            ex_imm        <= {`XLEN{1'b0}};
            ex_pc         <= `RESET_PC;
            ex_pc_plus_4  <= `RESET_PC;
            ex_instr      <= `NOP_INSTR;
            ex_rd_addr    <= {`REG_ADDR_W{1'b0}};
            ex_rs1_addr   <= {`REG_ADDR_W{1'b0}};
            ex_rs2_addr   <= {`REG_ADDR_W{1'b0}};
            ex_uses_rs1   <= 1'b0;
            ex_uses_rs2   <= 1'b0;
            ex_alu_ctrl   <= `ALU_ADD;
            ex_alu_src    <= `SRCB_RS2;
            ex_alu_srcA   <= `SRCA_RS1;
            ex_result_src <= `RES_ALU;
            ex_branch     <= 1'b0;
            ex_branch_type<= 3'b000;
            ex_jump       <= 1'b0;
            ex_jalr_en    <= 1'b0;
            ex_mem_read   <= 1'b0;
            ex_mem_write  <= 1'b0;
            ex_reg_write  <= 1'b0;
            ex_mem_size   <= `SZ_WORD;
            ex_mem_uns    <= 1'b0;
            ex_is_mul     <= 1'b0;
            ex_mul_op     <= `MULOP_MUL;
            ex_csr_addr   <= {`CSR_ADDR_W{1'b0}};
            ex_csr_op     <= `CSROP_NONE;
            ex_csr_read   <= 1'b0;
            ex_csr_write  <= 1'b0;
            ex_is_ecall   <= 1'b0;
            ex_is_ebreak  <= 1'b0;
            ex_is_mret    <= 1'b0;
            ex_illegal    <= 1'b0;
            ex_sleep_req  <= 1'b0;
        end
    endtask

    task load_new;
        begin
            ex_rs1_data   <= id_rs1_data;
            ex_rs2_data   <= id_rs2_data;
            ex_imm        <= id_imm_ext;
            ex_pc         <= id_pc;
            ex_pc_plus_4  <= id_pc_plus_4;
            ex_instr      <= id_instr;
            ex_rd_addr    <= id_rd_addr;
            ex_rs1_addr   <= id_rs1_addr;
            ex_rs2_addr   <= id_rs2_addr;
            ex_uses_rs1   <= id_uses_rs1;
            ex_uses_rs2   <= id_uses_rs2;
            ex_alu_ctrl   <= id_alu_ctrl;
            ex_alu_src    <= id_alu_src;
            ex_alu_srcA   <= id_alu_srcA;
            ex_result_src <= id_result_src;
            ex_branch     <= id_branch;
            ex_branch_type<= id_branch_type;
            ex_jump       <= id_jump;
            ex_jalr_en    <= id_jalr_en;
            ex_mem_read   <= id_mem_read;
            ex_mem_write  <= id_mem_write;
            ex_reg_write  <= id_reg_write;
            ex_mem_size   <= id_mem_size;
            ex_mem_uns    <= id_mem_uns;
            ex_is_mul     <= id_is_mul;
            ex_mul_op     <= id_mul_op;
            ex_csr_addr   <= id_csr_addr;
            ex_csr_op     <= id_csr_op;
            ex_csr_read   <= id_csr_read;
            ex_csr_write  <= id_csr_write;
            ex_is_ecall   <= id_is_ecall;
            ex_is_ebreak  <= id_is_ebreak;
            ex_is_mret    <= id_is_mret;
            ex_illegal    <= id_illegal;
            ex_sleep_req  <= id_sleep_req;
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)        set_bubble;       // reset -> bubble
        else if (flush)    set_bubble;       // branch/trap/load-mul-use bubble
        else if (stall)    ;                 // hold : keep all regs (no assignment)
        else               load_new;         // advance
    end

endmodule
