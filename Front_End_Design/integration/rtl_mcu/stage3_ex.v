//==============================================================================
// Module      : stage3_ex
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : 3 - Execute (streamlined compute stage)
// Description : The arithmetic heart. Resolves operands through the Forwarding
//               MUX (EX<-MEM, 1-bit select), runs the ALU, resolves branches
//               with the dedicated Branch_Comparator, computes the branch
//               target, and prepares the store mask/data (BE_GEN + ST_ALIGN).
//               The forwarded operands a_fwd/b_fwd also feed the MUL unit.
// Note        : Pure combinational. Pass-through control signals are wired
//               ID_EX_Reg -> EX_MEM_Reg directly at the core top, not here.
//==============================================================================
`include "riscv_defs.vh"

module stage3_ex (
    // ---- From ID_EX_Reg : operands & compute control ----
    input  wire [`XLEN-1:0] ex_rs1_data,
    input  wire [`XLEN-1:0] ex_rs2_data,
    input  wire [`XLEN-1:0] ex_imm,
    input  wire [`XLEN-1:0] ex_pc,
    input  wire [`XLEN-1:0] ex_instr,        // for the CSR uimm field / imm select
    input  wire [3:0]       ex_alu_ctrl,
    input  wire             ex_alu_src,      // 0=rs2, 1=imm
    input  wire [1:0]       ex_alu_srcA,     // 00=rs1, 01=PC, 10=0
    input  wire             ex_branch,
    input  wire [2:0]       ex_branch_type,
    input  wire             ex_jump,
    input  wire             ex_jalr_en,
    input  wire [1:0]       ex_mem_size,
    input  wire             ex_mem_write,
    // ---- Forwarding network (from Forwarding_Unit + WB) ----
    input  wire             fwd_a,           // 1 = operand A <- wb_data
    input  wire             fwd_b,           // 1 = operand B <- wb_data
    input  wire [`XLEN-1:0] wb_data,         // forwarded result from MEM
    // ---- Computed outputs ----
    output wire [`XLEN-1:0] ex_alu_result,   // -> EX_MEM_Reg, IF (JALR target)
    output wire [`XLEN-1:0] a_fwd,           // forwarded rs1 -> MUL operand A
    output wire [`XLEN-1:0] b_fwd,           // forwarded rs2 -> MUL operand B
    output wire             branch_taken,    // -> Stage1_IF / Hazard_Unit
    output wire [`XLEN-1:0] branch_target,   // -> Stage1_IF (PC + imm)
    output wire [3:0]       ex_we_mask,      // -> EX_MEM_Reg (raw byte enable)
    output wire [`XLEN-1:0] ex_wdata_pre,    // -> EX_MEM_Reg (aligned store data)
    output wire [`XLEN-1:0] ex_csr_wdata     // -> EX_MEM_Reg (CSR write operand)
);

    // Forwarding MUX : bend wb_data into the operand when a RAW is detected
    wire [`XLEN-1:0] rs1_fwd = fwd_a ? wb_data : ex_rs1_data;
    wire [`XLEN-1:0] rs2_fwd = fwd_b ? wb_data : ex_rs2_data;

    // ALU operand A select (rs1 / PC / zero)
    reg [`XLEN-1:0] alu_a;
    always @(*) begin
        case (ex_alu_srcA)
            `SRCA_RS1  : alu_a = rs1_fwd;
            `SRCA_PC   : alu_a = ex_pc;
            `SRCA_ZERO : alu_a = {`XLEN{1'b0}};
            default    : alu_a = rs1_fwd;
        endcase
    end

    // ALU operand B select (rs2 / immediate)
    wire [`XLEN-1:0] alu_b = ex_alu_src ? ex_imm : rs2_fwd;

    // Arithmetic / logic
    alu u_alu (
        .A        (alu_a),
        .B        (alu_b),
        .alu_ctrl (ex_alu_ctrl),
        .result   (ex_alu_result)
    );

    // Branch resolution (independent of ALU)
    branch_comparator u_branch_comparator (
        .a_fwd          (rs1_fwd),
        .b_fwd          (rs2_fwd),
        .ex_branch_type (ex_branch_type),
        .ex_branch      (ex_branch),
        .ex_jump        (ex_jump),
        .ex_jalr_en     (ex_jalr_en),
        .branch_taken   (branch_taken)
    );

    // Branch / JAL target = PC + immediate (JALR target is formed in IF from ALU)
    assign branch_target = ex_pc + ex_imm;

    // Store byte-enable mask and aligned write data
    be_gen u_be_gen (
        .ex_mem_size  (ex_mem_size),
        .addr_lsb     (ex_alu_result[1:0]),
        .ex_mem_write (ex_mem_write),
        .we_mask      (ex_we_mask)
    );

    st_align u_st_align (
        .addr_lsb      (ex_alu_result[1:0]),
        .ex_rs2_data   (rs2_fwd),
        .mem_wdata_pre (ex_wdata_pre)
    );

    // Forwarded operands also drive the multiplier
    assign a_fwd = rs1_fwd;
    assign b_fwd = rs2_fwd;

    // CSR write operand : resolved here (EX) through the SAME rs1 forwarding path
    // as the ALU, so a CSRRW/S/C reading a just-produced register is correct.
    // Immediate variants (funct3[2]=instr[14]=1) use the zero-extended uimm field.
    assign ex_csr_wdata = ex_instr[14] ? {27'b0, ex_instr[19:15]} : rs1_fwd;

endmodule
