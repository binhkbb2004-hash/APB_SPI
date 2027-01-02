//==============================================================================
// Module      : stage2_id
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : 2 - Instruction Decode & Register Fetch
// Description : Decodes the instruction (control_unit), builds the immediate
//               (extend), exposes the hardwired register/CSR index taps, and
//               selects the CSR write-data source (rs1 vs zero-extended uimm).
//               Register File read is external (core top) : rs1/rs2 addresses
//               go out, rd1/rd2 come back and pass on to ID_EX_Reg.
// Note        : Pure combinational stage (state lives in RegFile + IF_ID_Reg).
//==============================================================================
`include "riscv_defs.vh"

module stage2_id (
    // ---- From IF_ID_Reg ----
    input  wire [`XLEN-1:0] id_instr,
    input  wire [`XLEN-1:0] id_pc,
    input  wire [`XLEN-1:0] id_pc_plus_4,
    // ---- From Register File (async read) ----
    input  wire [`XLEN-1:0] rd1,              // rs1 data
    input  wire [`XLEN-1:0] rd2,              // rs2 data
    // ---- Register File read address taps ----
    output wire [`REG_ADDR_W-1:0] id_rs1_addr,
    output wire [`REG_ADDR_W-1:0] id_rs2_addr,
    // ---- To ID_EX_Reg : data ----
    output wire [`XLEN-1:0] id_rs1_data,
    output wire [`XLEN-1:0] id_rs2_data,
    output wire [`XLEN-1:0] id_imm_ext,
    output wire [`XLEN-1:0] id_pc_o,
    output wire [`XLEN-1:0] id_pc_plus_4_o,
    output wire [`XLEN-1:0] id_instr_o,
    output wire [`REG_ADDR_W-1:0] id_rd_addr,
    // ---- To ID_EX_Reg : control ----
    output wire [3:0]       id_alu_ctrl,
    output wire             id_alu_src,
    output wire [1:0]       id_alu_srcA,
    output wire [1:0]       id_result_src,
    output wire             id_branch,
    output wire [2:0]       id_branch_type,
    output wire             id_jump,
    output wire             id_jalr_en,
    output wire             id_mem_read,
    output wire             id_mem_write,
    output wire             id_reg_write,
    output wire [1:0]       id_mem_size,
    output wire             id_mem_uns,
    output wire             id_is_mul,
    output wire [1:0]       id_mul_op,
    output wire             id_uses_rs1,
    output wire             id_uses_rs2,
    // ---- To ID_EX_Reg : CSR / system ----
    output wire [`CSR_ADDR_W-1:0] id_csr_addr,
    output wire [1:0]       id_csr_op,
    output wire             id_csr_read,
    output wire             id_csr_write,
    output wire             id_is_ecall,
    output wire             id_is_ebreak,
    output wire             id_is_mret,
    output wire             id_illegal,
    output wire             id_sleep_req
);

    wire [2:0] imm_src;   // format select : control_unit -> extend

    // Hardwired field taps
    assign id_rs1_addr = id_instr[19:15];
    assign id_rs2_addr = id_instr[24:20];
    assign id_rd_addr  = id_instr[11:7];
    assign id_csr_addr = id_instr[31:20];

    // Central decoder
    control_unit u_control_unit (
        .op            (id_instr[6:0]),
        .funct3        (id_instr[14:12]),
        .funct7        (id_instr[31:25]),
        .func12        (id_instr[31:20]),
        .id_alu_ctrl   (id_alu_ctrl),
        .id_alu_src    (id_alu_src),
        .id_alu_srcA   (id_alu_srcA),
        .imm_src       (imm_src),
        .id_is_mul     (id_is_mul),
        .id_mul_op     (id_mul_op),
        .id_mem_read   (id_mem_read),
        .id_mem_write  (id_mem_write),
        .id_mem_size   (id_mem_size),
        .id_mem_uns    (id_mem_uns),
        .id_branch     (id_branch),
        .id_branch_type(id_branch_type),
        .id_jump       (id_jump),
        .id_jalr_en    (id_jalr_en),
        .id_reg_write  (id_reg_write),
        .id_result_src (id_result_src),
        .id_uses_rs1   (id_uses_rs1),
        .id_uses_rs2   (id_uses_rs2),
        .id_csr_read   (id_csr_read),
        .id_csr_write  (id_csr_write),
        .id_csr_op     (id_csr_op),
        .id_is_ecall   (id_is_ecall),
        .id_is_ebreak  (id_is_ebreak),
        .id_is_mret    (id_is_mret),
        .id_illegal    (id_illegal),
        .sleep_req     (id_sleep_req)
    );

    // Immediate generator
    extend u_extend (
        .instr   (id_instr),
        .imm_src (imm_src),
        .imm_ext (id_imm_ext)
    );

    // Note : the CSR write operand is resolved in Stage3_EX (through the rs1
    // forwarding path), not here, so a CSRRW/S/C can read a just-produced reg.

    // Pass data / operands forward
    assign id_rs1_data    = rd1;
    assign id_rs2_data    = rd2;
    assign id_pc_o        = id_pc;
    assign id_pc_plus_4_o = id_pc_plus_4;
    assign id_instr_o     = id_instr;

endmodule
