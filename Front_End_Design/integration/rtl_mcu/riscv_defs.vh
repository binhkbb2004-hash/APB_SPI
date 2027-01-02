//==============================================================================
// File        : riscv_defs.vh
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core (IF | ID | EX | MEM+WB)
// Description : Global constant definitions - ISA encodings + microarch codes.
// Usage       : `include "riscv_defs.vh"  (all constants are `define macros,
//               grep-friendly, Verilog-2001 compatible).
// Note        : Module-configurable widths use P_ params; module-local derived
//               constants use PL_ localparams (declared inside each module).
//==============================================================================
`ifndef RISCV_DEFS_VH
`define RISCV_DEFS_VH

//------------------------------------------------------------------------------
// Datapath widths
//------------------------------------------------------------------------------
`define XLEN              32            // architectural register / data width [bit]
`define REG_ADDR_W         5            // register index width (32 GP regs)   [bit]
`define CSR_ADDR_W        12            // CSR address space width (4096 CSR)  [bit]

//------------------------------------------------------------------------------
// Reset vector & bubble instruction
//------------------------------------------------------------------------------
`define RESET_PC          32'h0000_0000 // PC value loaded on reset
`define NOP_INSTR         32'h0000_0013 // addi x0,x0,0 -> harmless pipeline bubble

//------------------------------------------------------------------------------
// Opcode  instr[6:0]
//------------------------------------------------------------------------------
`define OP_R_TYPE          7'b0110011   // ADD/SUB/SLL/.../AND + MUL* (Zmmul)
`define OP_I_ALU           7'b0010011   // ADDI/SLTI/ANDI/.../SRAI
`define OP_LOAD            7'b0000011   // LB/LH/LW/LBU/LHU
`define OP_STORE           7'b0100011   // SB/SH/SW
`define OP_BRANCH          7'b1100011   // BEQ/BNE/BLT/BGE/BLTU/BGEU
`define OP_LUI             7'b0110111   // LUI
`define OP_AUIPC           7'b0010111   // AUIPC
`define OP_JAL             7'b1101111   // JAL
`define OP_JALR            7'b1100111   // JALR
`define OP_SYSTEM          7'b1110011   // CSR* + ECALL/EBREAK/MRET/WFI

//------------------------------------------------------------------------------
// funct3  instr[14:12]  - ALU group (R-Type / I-Type)
//------------------------------------------------------------------------------
`define F3_ADD_SUB         3'b000       // ADD / SUB  (funct7 bit selects)
`define F3_SLL             3'b001       // shift left logical
`define F3_SLT             3'b010       // set-less-than (signed)
`define F3_SLTU            3'b011       // set-less-than (unsigned)
`define F3_XOR             3'b100       // bitwise XOR
`define F3_SR              3'b101       // SRL / SRA  (funct7 bit selects)
`define F3_OR              3'b110       // bitwise OR
`define F3_AND             3'b111       // bitwise AND

//------------------------------------------------------------------------------
// funct3  instr[14:12]  - Branch group
//------------------------------------------------------------------------------
`define F3_BEQ             3'b000       // branch if equal
`define F3_BNE             3'b001       // branch if not equal
`define F3_BLT             3'b100       // branch if less-than (signed)
`define F3_BGE             3'b101       // branch if greater-equal (signed)
`define F3_BLTU            3'b110       // branch if less-than (unsigned)
`define F3_BGEU            3'b111       // branch if greater-equal (unsigned)

//------------------------------------------------------------------------------
// funct3  instr[14:12]  - Load / Store group (size + sign)
//------------------------------------------------------------------------------
`define F3_BYTE            3'b000       // LB  / SB   (8-bit, signed load)
`define F3_HALF            3'b001       // LH  / SH   (16-bit, signed load)
`define F3_WORD            3'b010       // LW  / SW   (32-bit)
`define F3_BYTE_U          3'b100       // LBU        (8-bit, zero-extend)
`define F3_HALF_U          3'b101       // LHU        (16-bit, zero-extend)

//------------------------------------------------------------------------------
// funct3  instr[14:12]  - System / Zicsr group
//------------------------------------------------------------------------------
`define F3_PRIV            3'b000       // ECALL/EBREAK/MRET/WFI (decode via funct12)
`define F3_CSRRW           3'b001       // atomic read/write
`define F3_CSRRS           3'b010       // atomic read & set bits
`define F3_CSRRC           3'b011       // atomic read & clear bits
`define F3_CSRRWI          3'b101       // read/write immediate
`define F3_CSRRSI          3'b110       // read & set bits immediate
`define F3_CSRRCI          3'b111       // read & clear bits immediate

//------------------------------------------------------------------------------
// funct7  instr[31:25]
//------------------------------------------------------------------------------
`define F7_BASE            7'b0000000   // ADD / SRL / default R-I ops
`define F7_ALT             7'b0100000   // SUB / SRA  (alternate)
`define F7_MUL             7'b0000001   // Zmmul: MUL/MULH/MULHSU/MULHU

//------------------------------------------------------------------------------
// funct12  instr[31:20]  - privileged system instructions
//------------------------------------------------------------------------------
`define F12_ECALL          12'h000      // environment call
`define F12_EBREAK         12'h001      // breakpoint
`define F12_MRET           12'h302      // machine-mode trap return
`define F12_WFI            12'h105      // wait for interrupt

//------------------------------------------------------------------------------
// ALUControl  (4-bit) - drives the ALU operation MUX (branch flags removed)
//------------------------------------------------------------------------------
`define ALU_ADD            4'b0000      // A + B
`define ALU_SUB            4'b1000      // A - B
`define ALU_SLL            4'b0001      // A << B[4:0]
`define ALU_SLT            4'b0010      // signed (A < B) ? 1 : 0
`define ALU_SLTU           4'b0011      // unsigned (A < B) ? 1 : 0
`define ALU_XOR            4'b0100      // A ^ B
`define ALU_SRL            4'b0101      // A >> B[4:0] (logical)
`define ALU_OR             4'b0110      // A | B
`define ALU_AND            4'b0111      // A & B
`define ALU_SRA            4'b1101      // A >>> B[4:0] (arithmetic)

//------------------------------------------------------------------------------
// mul_op  (2-bit) = funct3[1:0] - Zmmul variant select
//------------------------------------------------------------------------------
`define MULOP_MUL          2'b00        // low  32-bit, signed x signed
`define MULOP_MULH         2'b01        // high 32-bit, signed x signed
`define MULOP_MULHSU       2'b10        // high 32-bit, signed x unsigned
`define MULOP_MULHU        2'b11        // high 32-bit, unsigned x unsigned

//------------------------------------------------------------------------------
// result_src  (2-bit) - Write-Back source MUX (MUL forced via mem_is_mul flag)
//------------------------------------------------------------------------------
`define RES_ALU            2'b00        // ALU result
`define RES_MEM            2'b01        // formatted load data
`define RES_PC4            2'b10        // PC+4 (JAL/JALR link address)
`define RES_CSR            2'b11        // CSR read data

//------------------------------------------------------------------------------
// imm_src  (3-bit) - Immediate Generator format select
//------------------------------------------------------------------------------
`define IMM_I              3'b000       // I-Type  (lw, addi, jalr)
`define IMM_S              3'b001       // S-Type  (sw, sh, sb)
`define IMM_B              3'b010       // B-Type  (branches)
`define IMM_U              3'b011       // U-Type  (lui, auipc)
`define IMM_J              3'b100       // J-Type  (jal)

//------------------------------------------------------------------------------
// alu_srcA (2-bit) / alu_srcB (1-bit) - ALU operand source select
//------------------------------------------------------------------------------
`define SRCA_RS1           2'b00        // operand A = rs1 (forwarded)
`define SRCA_PC            2'b01        // operand A = PC  (AUIPC)
`define SRCA_ZERO          2'b10        // operand A = 0   (LUI)
`define SRCB_RS2           1'b0         // operand B = rs2 (forwarded)
`define SRCB_IMM           1'b1         // operand B = imm_ext

//------------------------------------------------------------------------------
// mem_size (2-bit) - memory access width
//------------------------------------------------------------------------------
`define SZ_BYTE            2'b00        // 8-bit
`define SZ_HALF            2'b01        // 16-bit
`define SZ_WORD            2'b10        // 32-bit

//------------------------------------------------------------------------------
// csr_op (2-bit) - CSR read-modify-write mode at commit (Stage4)
//------------------------------------------------------------------------------
`define CSROP_NONE         2'b00        // not a CSR R-M-W instruction
`define CSROP_RW           2'b01        // write new = wdata
`define CSROP_RS           2'b10        // write new = old | wdata
`define CSROP_RC           2'b11        // write new = old & ~wdata

//------------------------------------------------------------------------------
// CSR addresses (12-bit) - M-mode bank (8 implemented registers)
//------------------------------------------------------------------------------
`define CSR_MSTATUS        12'h300      // global status (MIE, MPIE, MPP)
`define CSR_MIE            12'h304      // interrupt enable (MEIE/MTIE/MSIE)
`define CSR_MTVEC          12'h305      // trap handler base address
`define CSR_MSCRATCH       12'h340      // scratch for handler
`define CSR_MEPC           12'h341      // exception program counter
`define CSR_MCAUSE         12'h342      // trap cause
`define CSR_MTVAL          12'h343      // trap value (faulting addr / instr)
`define CSR_MIP            12'h344      // interrupt pending (MEIP/MTIP/MSIP)

//------------------------------------------------------------------------------
// mcause codes - synchronous exceptions (bit[31]=0)
//------------------------------------------------------------------------------
`define MC_INST_MISALIGN   32'd0        // instruction address misaligned
`define MC_INST_ACCESS     32'd1        // instruction access fault
`define MC_ILLEGAL         32'd2        // illegal instruction
`define MC_BREAKPOINT      32'd3        // breakpoint (EBREAK)
`define MC_LOAD_MISALIGN   32'd4        // load address misaligned
`define MC_LOAD_ACCESS     32'd5        // load access fault
`define MC_STORE_MISALIGN  32'd6        // store address misaligned
`define MC_STORE_ACCESS    32'd7        // store access fault
`define MC_ECALL_M         32'd11       // environment call from M-mode

//------------------------------------------------------------------------------
// mcause codes - asynchronous interrupts (bit[31]=1)
//------------------------------------------------------------------------------
`define MC_IRQ_SOFT        32'h8000_0003 // machine software interrupt
`define MC_IRQ_TIMER       32'h8000_0007 // machine timer interrupt
`define MC_IRQ_EXT         32'h8000_000B // machine external interrupt

//------------------------------------------------------------------------------
// Address map - MMIO region decode (compare addr[31:24])
//------------------------------------------------------------------------------
`define MMIO_TAG           8'h40        // 0x4000_0000 - 0x40FF_FFFF -> APB bridge

`endif // RISCV_DEFS_VH
