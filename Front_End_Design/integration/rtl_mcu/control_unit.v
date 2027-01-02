//==============================================================================
// Module      : control_unit
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : ID (Stage2)
// Description : Central combinational decoder. Cracks the 32-bit instruction
//               fields into every datapath/control signal: operand routing,
//               ALU op, Zmmul dispatch, memory access, branch/jump, CSR, and
//               Forwarding/Hazard helper flags (uses_rs1/rs2).
// Note        : Pure combinational. Defaults set a NOP-safe state first, then
//               per-opcode overrides -> every signal always assigned (no latch).
//==============================================================================
`include "riscv_defs.vh"

module control_unit (
    // ---- Inputs : raw fields from id_instr ---------------------------------
    input  wire [      6:0] op,          // opcode    instr[6:0]
    input  wire [      2:0] funct3,      // funct3    instr[14:12]
    input  wire [      6:0] funct7,      // funct7    instr[31:25]
    input  wire [     11:0] func12,      // funct12   instr[31:20]  (system)

    // ---- Outputs : compute & operand routing -------------------------------
    output reg  [      3:0] id_alu_ctrl, // ALU operation select
    output reg              id_alu_src,  // ALU operand B : 0=rs2, 1=imm
    output reg  [      1:0] id_alu_srcA, // ALU operand A : 00=rs1, 01=PC, 10=0
    output reg  [      2:0] imm_src,     // immediate format select

    // ---- Outputs : Zmmul multiplier dispatch -------------------------------
    output wire             id_is_mul,   // 1 = dispatch MUL* to Booth unit
    output wire [      1:0] id_mul_op,   // MUL variant = funct3[1:0]

    // ---- Outputs : memory access -------------------------------------------
    output reg              id_mem_read, // 1 = load
    output reg              id_mem_write,// 1 = store
    output wire [      1:0] id_mem_size, // access size (00=B,01=H,10=W)
    output wire             id_mem_uns,  // 1 = unsigned load (LBU/LHU)

    // ---- Outputs : branch / jump / write-back ------------------------------
    output reg              id_branch,   // 1 = conditional branch (B-Type)
    output wire [      2:0] id_branch_type, // branch funct3
    output reg              id_jump,     // 1 = JAL
    output reg              id_jalr_en,  // 1 = JALR
    output reg              id_reg_write,// 1 = write Register File
    output reg  [      1:0] id_result_src,  // WB source select

    // ---- Outputs : Forwarding / Hazard helpers -----------------------------
    output reg              id_uses_rs1, // 1 = instruction truly reads rs1
    output reg              id_uses_rs2, // 1 = instruction truly reads rs2

    // ---- Outputs : system & privilege --------------------------------------
    output reg              id_csr_read, // 1 = CSR read enable
    output reg              id_csr_write,// 1 = CSR write enable
    output wire [      1:0] id_csr_op,   // CSR R-M-W mode = funct3[1:0]
    output reg              id_is_ecall, // 1 = ECALL
    output reg              id_is_ebreak,// 1 = EBREAK
    output reg              id_is_mret,  // 1 = MRET
    output reg              id_illegal,  // 1 = unsupported / illegal instruction
    output reg              sleep_req    // 1 = WFI (request PMU sleep)
);

    //--------------------------------------------------------------------------
    // Part 1 : datapath routing (Level-1 decode by opcode)
    //          defaults = NOP-safe, then per-opcode override
    //--------------------------------------------------------------------------
    always @(*) begin
        // ---- NOP-safe defaults (no architectural side effect) --------------
        id_reg_write  = 1'b0;
        id_alu_src    = `SRCB_RS2;
        id_alu_srcA   = `SRCA_RS1;
        imm_src       = `IMM_I;
        id_result_src = `RES_ALU;
        id_mem_read   = 1'b0;
        id_mem_write  = 1'b0;
        id_branch     = 1'b0;
        id_jump       = 1'b0;
        id_jalr_en    = 1'b0;
        id_uses_rs1   = 1'b0;
        id_uses_rs2   = 1'b0;
        id_csr_read   = 1'b0;
        id_csr_write  = 1'b0;
        id_is_ecall   = 1'b0;
        id_is_ebreak  = 1'b0;
        id_is_mret    = 1'b0;
        sleep_req     = 1'b0;
        id_illegal    = 1'b0;

        case (op)
            // R-Type ALU + Zmmul : rd = rs1 op rs2
            `OP_R_TYPE : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_RS2;
                id_result_src = `RES_ALU;
                id_uses_rs1   = 1'b1;
                id_uses_rs2   = 1'b1;
            end
            // I-Type ALU : rd = rs1 op imm
            `OP_I_ALU : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_IMM;
                imm_src       = `IMM_I;
                id_result_src = `RES_ALU;
                id_uses_rs1   = 1'b1;
            end
            // Load : rd = mem[rs1 + imm]
            `OP_LOAD : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_IMM;
                imm_src       = `IMM_I;
                id_result_src = `RES_MEM;
                id_mem_read   = 1'b1;
                id_uses_rs1   = 1'b1;
            end
            // Store : mem[rs1 + imm] = rs2
            `OP_STORE : begin
                id_alu_src    = `SRCB_IMM;
                imm_src       = `IMM_S;
                id_mem_write  = 1'b1;
                id_uses_rs1   = 1'b1;
                id_uses_rs2   = 1'b1;
            end
            // Branch : compare rs1,rs2 ; target = PC + imm
            `OP_BRANCH : begin
                id_alu_src    = `SRCB_RS2;
                imm_src       = `IMM_B;
                id_branch     = 1'b1;
                id_uses_rs1   = 1'b1;
                id_uses_rs2   = 1'b1;
            end
            // LUI : rd = imm<<12         (A=0 + imm_U)
            `OP_LUI : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_IMM;
                id_alu_srcA   = `SRCA_ZERO;
                imm_src       = `IMM_U;
                id_result_src = `RES_ALU;
            end
            // AUIPC : rd = PC + (imm<<12) (A=PC + imm_U)
            `OP_AUIPC : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_IMM;
                id_alu_srcA   = `SRCA_PC;
                imm_src       = `IMM_U;
                id_result_src = `RES_ALU;
            end
            // JAL : rd = PC+4 ; target = PC + imm_J
            `OP_JAL : begin
                id_reg_write  = 1'b1;
                imm_src       = `IMM_J;
                id_result_src = `RES_PC4;
                id_jump       = 1'b1;
            end
            // JALR : rd = PC+4 ; target = (rs1 + imm_I) & ~1
            `OP_JALR : begin
                id_reg_write  = 1'b1;
                id_alu_src    = `SRCB_IMM;
                imm_src       = `IMM_I;
                id_result_src = `RES_PC4;
                id_jalr_en    = 1'b1;
                id_uses_rs1   = 1'b1;
            end
            // System : Zicsr + ECALL/EBREAK/MRET/WFI
            `OP_SYSTEM : begin
                case (funct3)
                    // privileged : decode funct12
                    `F3_PRIV : begin
                        case (func12)
                            `F12_ECALL  : id_is_ecall  = 1'b1;
                            `F12_EBREAK : id_is_ebreak = 1'b1;
                            `F12_MRET   : id_is_mret   = 1'b1;
                            `F12_WFI    : sleep_req     = 1'b1;
                            default     : id_illegal    = 1'b1; // unknown system
                        endcase
                    end
                    // CSR R-M-W (CSRRW/RS/RC + immediate variants)
                    `F3_CSRRW, `F3_CSRRS, `F3_CSRRC,
                    `F3_CSRRWI, `F3_CSRRSI, `F3_CSRRCI : begin
                        id_reg_write  = 1'b1;          // rd <- old CSR
                        id_result_src = `RES_CSR;
                        id_csr_read   = 1'b1;
                        id_csr_write  = 1'b1;
                        id_uses_rs1   = ~funct3[2];    // rs1 only for non-immediate CSR
                    end
                    default : id_illegal = 1'b1;       // funct3 == 100 : illegal
                endcase
            end
            // Any unsupported opcode
            default : id_illegal = 1'b1;
        endcase
    end

    //--------------------------------------------------------------------------
    // Part 2 : ALU operation decode (Level-2 by funct3/funct7)
    //          non-compute opcodes fall to ADD (address / don't-care)
    //--------------------------------------------------------------------------
    always @(*) begin
        case (op)
            `OP_R_TYPE, `OP_I_ALU : begin
                case (funct3)
                    `F3_ADD_SUB : id_alu_ctrl = ((op == `OP_R_TYPE) && (funct7 == `F7_ALT)) ? `ALU_SUB : `ALU_ADD; // SUB only for R-Type
                    `F3_SLL     : id_alu_ctrl = `ALU_SLL;
                    `F3_SLT     : id_alu_ctrl = `ALU_SLT;
                    `F3_SLTU    : id_alu_ctrl = `ALU_SLTU;
                    `F3_XOR     : id_alu_ctrl = `ALU_XOR;
                    `F3_SR      : id_alu_ctrl = (funct7 == `F7_ALT) ? `ALU_SRA : `ALU_SRL;  // SRA vs SRL / SRAI vs SRLI
                    `F3_OR      : id_alu_ctrl = `ALU_OR;
                    `F3_AND     : id_alu_ctrl = `ALU_AND;
                    default     : id_alu_ctrl = `ALU_ADD;
                endcase
            end
            // LOAD/STORE/LUI/AUIPC/JALR -> add ; BRANCH/JAL/SYSTEM -> don't-care add
            default : id_alu_ctrl = `ALU_ADD;
        endcase
    end

    //--------------------------------------------------------------------------
    // Part 3 : direct field slices (Level-2 trivial derivations)
    //--------------------------------------------------------------------------
    assign id_is_mul      = (op == `OP_R_TYPE) & (funct7 == `F7_MUL); // Zmmul dispatch
    assign id_mul_op      = funct3[1:0];        // 00=MUL,01=MULH,10=MULHSU,11=MULHU
    assign id_mem_size    = funct3[1:0];        // 00=Byte,01=Half,10=Word
    assign id_mem_uns     = funct3[2];          // 1 = unsigned load (LBU/LHU)
    assign id_branch_type = funct3;             // branch condition (valid when id_branch)
    assign id_csr_op      = funct3[1:0];        // 01=RW,10=RS,11=RC (valid when CSR op)

endmodule
