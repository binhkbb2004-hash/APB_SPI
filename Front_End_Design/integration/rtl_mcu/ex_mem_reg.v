//==============================================================================
// Module      : ex_mem_reg
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Boundary    : EX (Stage3) -> MEM (Stage4)
// Description : EX/MEM pipeline register. Latches the ALU result / store data /
//               byte mask / PC context and the control bundle the commit stage
//               needs. On flush (flush_ex, trap only) it bubbles. On stall
//               (bus_stall) it holds the in-flight memory instruction in MEM.
// Note        : Priority reset > flush > stall > latch.  mem_mem_write is
//               carried (needed for the store write / APB request at MEM;
//               the EX-output table in the report omits it - see review note).
//==============================================================================
`include "riscv_defs.vh"

module ex_mem_reg (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             flush,             // flush_ex (trap) -> bubble
    input  wire             stall,             // bus_stall -> hold

    // ---- Inputs from Stage3_EX : data ----
    input  wire [`XLEN-1:0] ex_alu_result,
    input  wire [`XLEN-1:0] ex_wdata_pre,      // aligned store data (ST_ALIGN)
    input  wire [3:0]       ex_we_mask,
    input  wire [`XLEN-1:0] ex_next_commit_pc,
    input  wire [`XLEN-1:0] ex_pc,
    input  wire [`XLEN-1:0] ex_pc_plus_4,
    // ---- Inputs from Stage3_EX : control ----
    input  wire [`REG_ADDR_W-1:0] ex_rd_addr,
    input  wire             ex_reg_write,
    input  wire [1:0]       ex_result_src,
    input  wire             ex_mem_read,
    input  wire             ex_mem_write,
    input  wire [1:0]       ex_mem_size,
    input  wire             ex_mem_uns,
    input  wire             ex_is_mul,
    input  wire [`CSR_ADDR_W-1:0] ex_csr_addr,
    input  wire [1:0]       ex_csr_op,
    input  wire             ex_csr_read,
    input  wire             ex_csr_write,
    input  wire [`XLEN-1:0] ex_csr_wdata,
    input  wire             ex_is_ecall,
    input  wire             ex_is_ebreak,
    input  wire             ex_is_mret,
    input  wire             ex_illegal,
    input  wire [`XLEN-1:0] ex_instr,
    input  wire             ex_sleep_req,

    // ---- Outputs to Stage4_MEM : data ----
    output reg  [`XLEN-1:0] mem_alu_result,
    output reg  [`XLEN-1:0] mem_wdata_pre,
    output reg  [3:0]       mem_we_mask,
    output reg  [`XLEN-1:0] mem_next_commit_pc,
    output reg  [`XLEN-1:0] mem_pc,
    output reg  [`XLEN-1:0] mem_pc_plus_4,
    // ---- Outputs to Stage4_MEM : control ----
    output reg  [`REG_ADDR_W-1:0] mem_rd_addr,
    output reg              mem_reg_write,
    output reg  [1:0]       mem_result_src,
    output reg              mem_mem_read,
    output reg              mem_mem_write,
    output reg  [1:0]       mem_mem_size,
    output reg              mem_mem_uns,
    output reg              mem_is_mul,
    output reg  [`CSR_ADDR_W-1:0] mem_csr_addr,
    output reg  [1:0]       mem_csr_op,
    output reg              mem_csr_read,
    output reg              mem_csr_write,
    output reg  [`XLEN-1:0] mem_csr_wdata,
    output reg              mem_is_ecall,
    output reg              mem_is_ebreak,
    output reg              mem_is_mret,
    output reg              mem_illegal,
    output reg  [`XLEN-1:0] mem_instr,
    output reg              mem_sleep_req
);

    // Bubble : zero every side-effect control (data cleared for determinism)
    task set_bubble;
        begin
            mem_alu_result     <= {`XLEN{1'b0}};
            mem_wdata_pre      <= {`XLEN{1'b0}};
            mem_we_mask        <= 4'b0000;
            mem_next_commit_pc <= `RESET_PC;
            mem_pc             <= `RESET_PC;
            mem_pc_plus_4      <= `RESET_PC;
            mem_rd_addr        <= {`REG_ADDR_W{1'b0}};
            mem_reg_write      <= 1'b0;
            mem_result_src     <= `RES_ALU;
            mem_mem_read       <= 1'b0;
            mem_mem_write      <= 1'b0;
            mem_mem_size       <= `SZ_WORD;
            mem_mem_uns        <= 1'b0;
            mem_is_mul         <= 1'b0;
            mem_csr_addr       <= {`CSR_ADDR_W{1'b0}};
            mem_csr_op         <= `CSROP_NONE;
            mem_csr_read       <= 1'b0;
            mem_csr_write      <= 1'b0;
            mem_csr_wdata      <= {`XLEN{1'b0}};
            mem_is_ecall       <= 1'b0;
            mem_is_ebreak      <= 1'b0;
            mem_is_mret        <= 1'b0;
            mem_illegal        <= 1'b0;
            mem_instr          <= `NOP_INSTR;
            mem_sleep_req      <= 1'b0;
        end
    endtask

    task load_new;
        begin
            mem_alu_result     <= ex_alu_result;
            mem_wdata_pre      <= ex_wdata_pre;
            mem_we_mask        <= ex_we_mask;
            mem_next_commit_pc <= ex_next_commit_pc;
            mem_pc             <= ex_pc;
            mem_pc_plus_4      <= ex_pc_plus_4;
            mem_rd_addr        <= ex_rd_addr;
            mem_reg_write      <= ex_reg_write;
            mem_result_src     <= ex_result_src;
            mem_mem_read       <= ex_mem_read;
            mem_mem_write      <= ex_mem_write;
            mem_mem_size       <= ex_mem_size;
            mem_mem_uns        <= ex_mem_uns;
            mem_is_mul         <= ex_is_mul;
            mem_csr_addr       <= ex_csr_addr;
            mem_csr_op         <= ex_csr_op;
            mem_csr_read       <= ex_csr_read;
            mem_csr_write      <= ex_csr_write;
            mem_csr_wdata      <= ex_csr_wdata;
            mem_is_ecall       <= ex_is_ecall;
            mem_is_ebreak      <= ex_is_ebreak;
            mem_is_mret        <= ex_is_mret;
            mem_illegal        <= ex_illegal;
            mem_instr          <= ex_instr;
            mem_sleep_req      <= ex_sleep_req;
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)        set_bubble;        // reset -> bubble
        else if (flush)    set_bubble;        // trap bubble (precise exception)
        else if (stall)    ;                  // hold in-flight MEM instruction
        else               load_new;          // advance
    end

endmodule
