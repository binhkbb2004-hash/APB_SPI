//==============================================================================
// Module      : riscv_core_top
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Description : CPU core : the 4 pipeline stages, the 3 pipeline registers and
//               every satellite block (Register File, Forwarding, Hazard, CSR,
//               Booth MUL). The Unified SRAM and the PMU are SoC-level siblings
//               (see RISCV_SoC_Top), so this core exposes an instruction-memory
//               port, a 1R1W data-memory port, a simple APB master port, the
//               gated clock input and the WFI sleep-commit output.
//
//               Datapath : IF | ID | EX | MEM(+WB)
//                 Stage1_IF  -> IF_ID_Reg -> Stage2_ID -> ID_EX_Reg
//                            -> Stage3_EX -> EX_MEM_Reg -> Stage4_MEM
//               Clocking   : clk is the PMU-gated clock (clk). sleep_commit
//                            goes to the PMU; the PMU wakes on any pending IRQ.
//
// Note        : Pass-through control signals bypass Stage3 - wired ID_EX_Reg ->
//               EX_MEM_Reg directly here. The data load read is issued one stage
//               early (EX address) through the 1R1W port B. Fetch faults are tied
//               off : the SRAM only serves word-aligned fetches (review note).
//==============================================================================
`include "riscv_defs.vh"

module riscv_core_top (
    input  wire             clk,             // PMU-gated clock (clk)
    input  wire             rst_n,           // async active-low reset
    // ---- Interrupt request lines (level, active high) ----
    input  wire             irq_external,    // external  -> MEIP
    input  wire             irq_timer,       // timer     -> MTIP
    input  wire             irq_soft,        // software  -> MSIP
    output wire             sleep_commit,    // committed WFI -> PMU
    // ---- Instruction memory port (to Unified_Memory port A) ----
    output wire [`XLEN-1:0] imem_addr,       // fetch byte address (PC)
    output wire             imem_stall,      // freeze fetch (front-end stall)
    input  wire [`XLEN-1:0] imem_rdata,      // fetched word (1-cycle latency)
    // ---- Data memory port (to Unified_Memory port B, 1R1W) ----
    output wire [`XLEN-1:0] dmem_raddr,      // load read address (issued @EX)
    output wire             dmem_re,         // load read enable
    input  wire [`XLEN-1:0] dmem_rdata,      // load word (1-cycle latency)
    output wire [`XLEN-1:0] dmem_waddr,      // store write address (@MEM)
    output wire [3:0]       dmem_we,         // store byte-write strobe
    output wire [`XLEN-1:0] dmem_wdata,      // store data
    // ---- Simple bus master port (to APB bridge @ SoC) ----
    output wire             apb_request,     // 1 = MMIO access this cycle
    output wire             bus_read,        // 1 = MMIO load
    output wire             bus_write,       // 1 = MMIO store
    output wire [3:0]       bus_wstrb,       // byte strobe for MMIO store
    output wire [`XLEN-1:0] bus_addr,        // MMIO byte address
    output wire [`XLEN-1:0] bus_wdata,       // MMIO write data
    input  wire [`XLEN-1:0] bus_rdata,       // MMIO read data
    input  wire             apb_done,        // 1 = MMIO transaction complete
    input  wire             bus_error,       // 1 = MMIO access fault (pslverr)
    // ---- Commit/retire debug observation ----
    output wire [`XLEN-1:0] dbg_commit_pc,   // PC of the instruction in MEM
    output wire [`XLEN-1:0] dbg_commit_instr,// its machine code
    output wire             dbg_wb_en,       // 1 = this commit writes the RF
    output wire [`REG_ADDR_W-1:0] dbg_wb_addr,// destination register
    output wire [`XLEN-1:0] dbg_wb_data      // value written back
);

    //==========================================================================
    // Clock + wake
    //==========================================================================
    wire exception_flush;                                       // from CSR_Unit
    wire bus_stall;                                             // from Stage4_MEM
    wire mem_sleep_req_w;                                       // from EX_MEM_Reg

    // WFI sleep request committed at MEM (cancelled by a trap) -> PMU @ SoC
    assign sleep_commit = mem_sleep_req_w & ~exception_flush;

    //==========================================================================
    // Hazard / flush control net declarations
    //==========================================================================
    wire stall_pc, stall_if_id, flush_id_ex, flush_if, flush_id, flush_ex;

    //==========================================================================
    // Stage 1 : Instruction Fetch
    //==========================================================================
    wire [`XLEN-1:0] if_addr_A, if_pc, if_pc_plus_4, if_instr;

    // EX feedback consumed by IF (declared with the ID_EX / Stage3 nets below)
    wire             ex_branch_taken;
    wire [`XLEN-1:0] ex_branch_target;
    wire             ex_jalr_en_w;
    wire [`XLEN-1:0] ex_alu_result_w;
    wire [`XLEN-1:0] csr_trap_vector;

    stage1_if u_stage1_if (
        .clk            (clk),
        .rst_n          (rst_n),
        .stall_if       (stall_pc),
        .branch_taken   (ex_branch_taken),
        .branch_target  (ex_branch_target),
        .ex_jalr_en     (ex_jalr_en_w),
        .alu_result     (ex_alu_result_w),
        .csr_pc_sel     (exception_flush),
        .csr_pc         (csr_trap_vector),
        .instr_from_mem (imem_rdata),
        .addr_A         (if_addr_A),
        .if_pc          (if_pc),
        .if_pc_plus_4   (if_pc_plus_4),
        .if_instr       (if_instr)
    );

    //==========================================================================
    // IF/ID pipeline register
    //==========================================================================
    wire [`XLEN-1:0] id_pc, id_pc_plus_4, id_instr;

    // Synchronous-fetch redirect shadow : a taken branch / trap resolves in EX,
    // but the instruction already in flight through the 1-cycle SRAM read pipe
    // only arrives the NEXT cycle. flush_if alone (1 cycle) misses it, so extend
    // the IF kill by one cycle after every redirect (held across a front stall).
    reg  flush_fetch_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)           flush_fetch_d <= 1'b0;
        else if (stall_if_id) flush_fetch_d <= flush_fetch_d;   // hold over stall
        else                  flush_fetch_d <= flush_if;        // = branch|trap redirect
    end
    wire flush_if_total = flush_if | flush_fetch_d;

    if_id_reg u_if_id_reg (
        .clk          (clk),
        .rst_n        (rst_n),
        .flush        (flush_if_total),
        .stall        (stall_if_id),
        .if_pc        (if_pc),
        .if_pc_plus_4 (if_pc_plus_4),
        .if_instr     (if_instr),
        .id_pc        (id_pc),
        .id_pc_plus_4 (id_pc_plus_4),
        .id_instr     (id_instr)
    );

    //==========================================================================
    // Stage 2 : Instruction Decode + Register fetch
    //==========================================================================
    wire [`REG_ADDR_W-1:0] id_rs1_addr, id_rs2_addr, id_rd_addr;
    wire [`XLEN-1:0] rf_rd1, rf_rd2;
    wire [`XLEN-1:0] id_rs1_data, id_rs2_data, id_imm_ext;
    wire [`XLEN-1:0] id_pc_o, id_pc_plus_4_o, id_instr_o;
    wire [3:0]       id_alu_ctrl;
    wire             id_alu_src;
    wire [1:0]       id_alu_srcA, id_result_src;
    wire             id_branch;
    wire [2:0]       id_branch_type;
    wire             id_jump, id_jalr_en, id_mem_read, id_mem_write, id_reg_write;
    wire [1:0]       id_mem_size;
    wire             id_mem_uns, id_is_mul;
    wire [1:0]       id_mul_op;
    wire             id_uses_rs1, id_uses_rs2;
    wire [`CSR_ADDR_W-1:0] id_csr_addr;
    wire [1:0]       id_csr_op;
    wire             id_csr_read, id_csr_write;
    wire             id_is_ecall, id_is_ebreak, id_is_mret, id_illegal, id_sleep_req;

    stage2_id u_stage2_id (
        .id_instr       (id_instr),
        .id_pc          (id_pc),
        .id_pc_plus_4   (id_pc_plus_4),
        .rd1            (rf_rd1),
        .rd2            (rf_rd2),
        .id_rs1_addr    (id_rs1_addr),
        .id_rs2_addr    (id_rs2_addr),
        .id_rs1_data    (id_rs1_data),
        .id_rs2_data    (id_rs2_data),
        .id_imm_ext     (id_imm_ext),
        .id_pc_o        (id_pc_o),
        .id_pc_plus_4_o (id_pc_plus_4_o),
        .id_instr_o     (id_instr_o),
        .id_rd_addr     (id_rd_addr),
        .id_alu_ctrl    (id_alu_ctrl),
        .id_alu_src     (id_alu_src),
        .id_alu_srcA    (id_alu_srcA),
        .id_result_src  (id_result_src),
        .id_branch      (id_branch),
        .id_branch_type (id_branch_type),
        .id_jump        (id_jump),
        .id_jalr_en     (id_jalr_en),
        .id_mem_read    (id_mem_read),
        .id_mem_write   (id_mem_write),
        .id_reg_write   (id_reg_write),
        .id_mem_size    (id_mem_size),
        .id_mem_uns     (id_mem_uns),
        .id_is_mul      (id_is_mul),
        .id_mul_op      (id_mul_op),
        .id_uses_rs1    (id_uses_rs1),
        .id_uses_rs2    (id_uses_rs2),
        .id_csr_addr    (id_csr_addr),
        .id_csr_op      (id_csr_op),
        .id_csr_read    (id_csr_read),
        .id_csr_write   (id_csr_write),
        .id_is_ecall    (id_is_ecall),
        .id_is_ebreak   (id_is_ebreak),
        .id_is_mret     (id_is_mret),
        .id_illegal     (id_illegal),
        .id_sleep_req   (id_sleep_req)
    );

    //==========================================================================
    // ID/EX pipeline register
    //==========================================================================
    wire [`XLEN-1:0] ex_rs1_data, ex_rs2_data, ex_imm, ex_pc, ex_pc_plus_4, ex_instr;
    wire [`REG_ADDR_W-1:0] ex_rd_addr, ex_rs1_addr, ex_rs2_addr;
    wire             ex_uses_rs1, ex_uses_rs2;
    wire [3:0]       ex_alu_ctrl;
    wire             ex_alu_src;
    wire [1:0]       ex_alu_srcA, ex_result_src;
    wire             ex_branch;
    wire [2:0]       ex_branch_type;
    wire             ex_jump, ex_mem_read, ex_mem_write, ex_reg_write;
    wire [1:0]       ex_mem_size;
    wire             ex_mem_uns, ex_is_mul;
    wire [1:0]       ex_mul_op;
    wire [`CSR_ADDR_W-1:0] ex_csr_addr;
    wire [1:0]       ex_csr_op;
    wire             ex_csr_read, ex_csr_write;
    wire [`XLEN-1:0] ex_csr_wdata;
    wire             ex_is_ecall, ex_is_ebreak, ex_is_mret, ex_illegal, ex_sleep_req;

    // ID/EX bubbles on a branch/trap flush (flush_id) OR a load/mul-use stall
    // (flush_id_ex); it holds on a bus-wait (bus_stall).
    wire id_ex_flush = flush_id | flush_id_ex;

    id_ex_reg u_id_ex_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .flush          (id_ex_flush),
        .stall          (bus_stall),
        .id_rs1_data    (id_rs1_data),
        .id_rs2_data    (id_rs2_data),
        .id_imm_ext     (id_imm_ext),
        .id_pc          (id_pc_o),
        .id_pc_plus_4   (id_pc_plus_4_o),
        .id_instr       (id_instr_o),
        .id_rd_addr     (id_rd_addr),
        .id_rs1_addr    (id_rs1_addr),
        .id_rs2_addr    (id_rs2_addr),
        .id_uses_rs1    (id_uses_rs1),
        .id_uses_rs2    (id_uses_rs2),
        .id_alu_ctrl    (id_alu_ctrl),
        .id_alu_src     (id_alu_src),
        .id_alu_srcA    (id_alu_srcA),
        .id_result_src  (id_result_src),
        .id_branch      (id_branch),
        .id_branch_type (id_branch_type),
        .id_jump        (id_jump),
        .id_jalr_en     (id_jalr_en),
        .id_mem_read    (id_mem_read),
        .id_mem_write   (id_mem_write),
        .id_reg_write   (id_reg_write),
        .id_mem_size    (id_mem_size),
        .id_mem_uns     (id_mem_uns),
        .id_is_mul      (id_is_mul),
        .id_mul_op      (id_mul_op),
        .id_csr_addr    (id_csr_addr),
        .id_csr_op      (id_csr_op),
        .id_csr_read    (id_csr_read),
        .id_csr_write   (id_csr_write),
        .id_is_ecall    (id_is_ecall),
        .id_is_ebreak   (id_is_ebreak),
        .id_is_mret     (id_is_mret),
        .id_illegal     (id_illegal),
        .id_sleep_req   (id_sleep_req),
        .ex_rs1_data    (ex_rs1_data),
        .ex_rs2_data    (ex_rs2_data),
        .ex_imm         (ex_imm),
        .ex_pc          (ex_pc),
        .ex_pc_plus_4   (ex_pc_plus_4),
        .ex_instr       (ex_instr),
        .ex_rd_addr     (ex_rd_addr),
        .ex_rs1_addr    (ex_rs1_addr),
        .ex_rs2_addr    (ex_rs2_addr),
        .ex_uses_rs1    (ex_uses_rs1),
        .ex_uses_rs2    (ex_uses_rs2),
        .ex_alu_ctrl    (ex_alu_ctrl),
        .ex_alu_src     (ex_alu_src),
        .ex_alu_srcA    (ex_alu_srcA),
        .ex_result_src  (ex_result_src),
        .ex_branch      (ex_branch),
        .ex_branch_type (ex_branch_type),
        .ex_jump        (ex_jump),
        .ex_jalr_en     (ex_jalr_en_w),
        .ex_mem_read    (ex_mem_read),
        .ex_mem_write   (ex_mem_write),
        .ex_reg_write   (ex_reg_write),
        .ex_mem_size    (ex_mem_size),
        .ex_mem_uns     (ex_mem_uns),
        .ex_is_mul      (ex_is_mul),
        .ex_mul_op      (ex_mul_op),
        .ex_csr_addr    (ex_csr_addr),
        .ex_csr_op      (ex_csr_op),
        .ex_csr_read    (ex_csr_read),
        .ex_csr_write   (ex_csr_write),
        .ex_is_ecall    (ex_is_ecall),
        .ex_is_ebreak   (ex_is_ebreak),
        .ex_is_mret     (ex_is_mret),
        .ex_illegal     (ex_illegal),
        .ex_sleep_req   (ex_sleep_req)
    );

    //==========================================================================
    // Stage 3 : Execute  (+ Forwarding Unit + Booth MUL)
    //==========================================================================
    wire             fwd_a, fwd_b;
    wire [`XLEN-1:0] ex_a_fwd, ex_b_fwd;
    wire [3:0]       ex_we_mask;
    wire [`XLEN-1:0] ex_wdata_pre;
    wire [`XLEN-1:0] wb_data;                  // WB result forwarded from MEM
    wire             wb_commit;                // gated RF write enable (from Stage4)
    wire [`REG_ADDR_W-1:0] mem_rd_addr;        // fwd ref : EX/MEM dest (used by Forwarding)

    forwarding_unit u_forwarding_unit (
        .ex_rs1_addr   (ex_rs1_addr),
        .ex_rs2_addr   (ex_rs2_addr),
        .ex_uses_rs1   (ex_uses_rs1),
        .ex_uses_rs2   (ex_uses_rs2),
        .mem_rd_addr   (mem_rd_addr),
        .mem_reg_write (wb_commit),
        .fwd_a         (fwd_a),
        .fwd_b         (fwd_b)
    );

    stage3_ex u_stage3_ex (
        .ex_rs1_data   (ex_rs1_data),
        .ex_rs2_data   (ex_rs2_data),
        .ex_imm        (ex_imm),
        .ex_pc         (ex_pc),
        .ex_instr      (ex_instr),
        .ex_alu_ctrl   (ex_alu_ctrl),
        .ex_alu_src    (ex_alu_src),
        .ex_alu_srcA   (ex_alu_srcA),
        .ex_branch     (ex_branch),
        .ex_branch_type(ex_branch_type),
        .ex_jump       (ex_jump),
        .ex_jalr_en    (ex_jalr_en_w),
        .ex_mem_size   (ex_mem_size),
        .ex_mem_write  (ex_mem_write),
        .fwd_a         (fwd_a),
        .fwd_b         (fwd_b),
        .wb_data       (wb_data),
        .ex_alu_result (ex_alu_result_w),
        .a_fwd         (ex_a_fwd),
        .b_fwd         (ex_b_fwd),
        .branch_taken  (ex_branch_taken),
        .branch_target (ex_branch_target),
        .ex_we_mask    (ex_we_mask),
        .ex_wdata_pre  (ex_wdata_pre),
        .ex_csr_wdata  (ex_csr_wdata)
    );

    // Booth radix-4 + Wallace 2-cycle multiplier (self-contained IP)
    wire [`XLEN-1:0] mem_mul_result;
    wire             mem_mul_valid;             // observation only
    mul_boothr4_wallace u_mul (
        .clk               (clk),
        .rst_n             (rst_n),
        .stall_mem_advance (bus_stall),
        .flush_mem         (flush_ex),
        .ex_a              (ex_a_fwd),
        .ex_b              (ex_b_fwd),
        .ex_mul_op         (ex_mul_op),
        .ex_is_mul         (ex_is_mul),
        .mem_mul_result    (mem_mul_result),
        .mem_mul_valid     (mem_mul_valid)
    );

    //==========================================================================
    // EX/MEM pipeline register
    //==========================================================================
    wire [`XLEN-1:0] mem_alu_result, mem_wdata_pre, mem_next_commit_pc, mem_pc, mem_pc_plus_4;
    wire [3:0]       mem_we_mask;
    wire             mem_reg_write;
    wire [1:0]       mem_result_src;
    wire             mem_mem_read, mem_mem_write;
    wire [1:0]       mem_mem_size;
    wire             mem_mem_uns, mem_is_mul;
    wire [`CSR_ADDR_W-1:0] mem_csr_addr;
    wire [1:0]       mem_csr_op;
    wire             mem_csr_read, mem_csr_write;
    wire [`XLEN-1:0] mem_csr_wdata;
    wire             mem_is_ecall, mem_is_ebreak, mem_is_mret, mem_illegal;
    wire [`XLEN-1:0] mem_instr;

    ex_mem_reg u_ex_mem_reg (
        .clk               (clk),
        .rst_n             (rst_n),
        .flush             (flush_ex),
        .stall             (bus_stall),
        .ex_alu_result     (ex_alu_result_w),
        .ex_wdata_pre      (ex_wdata_pre),
        .ex_we_mask        (ex_we_mask),
        .ex_next_commit_pc (ex_pc_plus_4),        // next sequential PC (IRQ -> mepc)
        .ex_pc             (ex_pc),
        .ex_pc_plus_4      (ex_pc_plus_4),
        .ex_rd_addr        (ex_rd_addr),
        .ex_reg_write      (ex_reg_write),
        .ex_result_src     (ex_result_src),
        .ex_mem_read       (ex_mem_read),
        .ex_mem_write      (ex_mem_write),
        .ex_mem_size       (ex_mem_size),
        .ex_mem_uns        (ex_mem_uns),
        .ex_is_mul         (ex_is_mul),
        .ex_csr_addr       (ex_csr_addr),
        .ex_csr_op         (ex_csr_op),
        .ex_csr_read       (ex_csr_read),
        .ex_csr_write      (ex_csr_write),
        .ex_csr_wdata      (ex_csr_wdata),
        .ex_is_ecall       (ex_is_ecall),
        .ex_is_ebreak      (ex_is_ebreak),
        .ex_is_mret        (ex_is_mret),
        .ex_illegal        (ex_illegal),
        .ex_instr          (ex_instr),
        .ex_sleep_req      (ex_sleep_req),
        .mem_alu_result    (mem_alu_result),
        .mem_wdata_pre     (mem_wdata_pre),
        .mem_we_mask       (mem_we_mask),
        .mem_next_commit_pc(mem_next_commit_pc),
        .mem_pc            (mem_pc),
        .mem_pc_plus_4     (mem_pc_plus_4),
        .mem_rd_addr       (mem_rd_addr),
        .mem_reg_write     (mem_reg_write),
        .mem_result_src    (mem_result_src),
        .mem_mem_read      (mem_mem_read),
        .mem_mem_write     (mem_mem_write),
        .mem_mem_size      (mem_mem_size),
        .mem_mem_uns       (mem_mem_uns),
        .mem_is_mul        (mem_is_mul),
        .mem_csr_addr      (mem_csr_addr),
        .mem_csr_op        (mem_csr_op),
        .mem_csr_read      (mem_csr_read),
        .mem_csr_write     (mem_csr_write),
        .mem_csr_wdata     (mem_csr_wdata),
        .mem_is_ecall      (mem_is_ecall),
        .mem_is_ebreak     (mem_is_ebreak),
        .mem_is_mret       (mem_is_mret),
        .mem_illegal       (mem_illegal),
        .mem_instr         (mem_instr),
        .mem_sleep_req     (mem_sleep_req_w)
    );

    //==========================================================================
    // Stage 4 : Memory Access + Write-Back
    //==========================================================================
    wire [3:0]       sram_we_B;
    wire [`XLEN-1:0] sram_wdata_B;
    wire [`REG_ADDR_W-1:0] wb_rd_addr;
    wire [`XLEN-1:0] csr_rdata;
    wire             mem_misaligned, mem_bus_error;
    wire [`XLEN-1:0] mtval_src;

    stage4_mem u_stage4_mem (
        .mem_alu_result  (mem_alu_result),
        .mem_wdata_pre   (mem_wdata_pre),
        .mem_we_mask     (mem_we_mask),
        .mem_rd_addr     (mem_rd_addr),
        .mem_reg_write   (mem_reg_write),
        .mem_result_src  (mem_result_src),
        .mem_mem_read    (mem_mem_read),
        .mem_mem_write   (mem_mem_write),
        .mem_mem_size    (mem_mem_size),
        .mem_mem_uns     (mem_mem_uns),
        .mem_is_mul      (mem_is_mul),
        .mem_pc_plus_4   (mem_pc_plus_4),
        .mem_instr       (mem_instr),
        .mem_illegal     (mem_illegal),
        .mem_rdata_B     (dmem_rdata),
        .bus_rdata       (bus_rdata),
        .bus_error       (bus_error),
        .apb_done        (apb_done),
        .mem_mul_result  (mem_mul_result),
        .csr_rdata       (csr_rdata),
        .exception_flush (exception_flush),
        .wb_rd_addr      (wb_rd_addr),
        .wb_data         (wb_data),
        .wb_reg_write    (wb_commit),
        .ram_we          (sram_we_B),
        .mem_wdata_out   (sram_wdata_B),
        .apb_request     (apb_request),
        .bus_read        (bus_read),
        .bus_write       (bus_write),
        .bus_wstrb       (bus_wstrb),
        .bus_addr        (bus_addr),
        .bus_wdata       (bus_wdata),
        .bus_stall       (bus_stall),
        .mem_misaligned  (mem_misaligned),
        .mem_bus_error   (mem_bus_error),
        .mtval_src       (mtval_src)
    );

    //==========================================================================
    // Register File (read @ ID, write @ MEM) - own 3-condition write guard
    //==========================================================================
    register_file u_register_file (
        .clk             (clk),
        .wb_reg_write    (mem_reg_write),       // raw request (RF re-applies guard)
        .exception_flush (exception_flush),
        .bus_stall       (bus_stall),
        .A1              (id_rs1_addr),
        .A2              (id_rs2_addr),
        .A3              (mem_rd_addr),
        .WD3             (wb_data),
        .RD1             (rf_rd1),
        .RD2             (rf_rd2)
    );

    //==========================================================================
    // CSR Unit (machine-mode trap controller @ MEM)
    //==========================================================================
    csr_unit u_csr_unit (
        .clk                    (clk),
        .rst_n                  (rst_n),
        .mem_csr_addr           (mem_csr_addr),
        .mem_csr_op             (mem_csr_op),
        .mem_csr_read           (mem_csr_read),
        .mem_csr_write          (mem_csr_write),
        .mem_csr_wdata          (mem_csr_wdata),
        .is_ecall               (mem_is_ecall),
        .is_mret                (mem_is_mret),
        .is_ebreak              (mem_is_ebreak),
        .mem_misaligned         (mem_misaligned),
        .mem_bus_error          (mem_bus_error),
        .mem_illegal_instr      (mem_illegal),
        .mem_instr_misaligned   (1'b0),         // internal SRAM : aligned fetch only
        .mem_instr_access_fault (1'b0),         // internal SRAM : no fetch fault
        .mem_mem_read           (mem_mem_read),
        .mem_mem_write          (mem_mem_write),
        .irq_pending            (irq_external),
        .timer_irq              (irq_timer),
        .soft_irq               (irq_soft),
        .mem_pc                 (mem_pc),
        .next_commit_pc         (mem_next_commit_pc),
        .mtval_src              (mtval_src),
        .csr_rdata              (csr_rdata),
        .exception_flush        (exception_flush),
        .trap_vector            (csr_trap_vector)
    );

    //==========================================================================
    // Hazard Unit (stall + flush controller)
    //==========================================================================
    hazard_unit u_hazard_unit (
        .id_rs1_addr     (id_rs1_addr),
        .id_rs2_addr     (id_rs2_addr),
        .id_uses_rs1     (id_uses_rs1),
        .id_uses_rs2     (id_uses_rs2),
        .ex_rd_addr      (ex_rd_addr),
        .ex_mem_read     (ex_mem_read),
        .ex_is_mul       (ex_is_mul),
        .ex_reg_write    (ex_reg_write),
        .branch_taken    (ex_branch_taken),
        .exception_flush (exception_flush),
        .bus_stall       (bus_stall),
        .stall_pc        (stall_pc),
        .stall_if_id     (stall_if_id),
        .flush_id_ex     (flush_id_ex),
        .flush_if        (flush_if),
        .flush_id        (flush_id),
        .flush_ex        (flush_ex)
    );

    //==========================================================================
    // Memory ports -> Unified_Memory (instantiated at SoC level)
    //   Port A : fetch          Port B : 1R1W (read @EX, write @MEM)
    //==========================================================================
    wire ex_is_periph = (ex_alu_result_w[31:24] == `MMIO_TAG);

    assign imem_addr  = if_addr_A;
    assign imem_stall = stall_if_id;             // freeze fetch with the front-end
    assign dmem_raddr = ex_alu_result_w;         // load address issued one stage early
    assign dmem_re    = ex_mem_read & ~ex_is_periph;
    assign dmem_waddr = mem_alu_result;          // store address at commit
    assign dmem_we    = sram_we_B;
    assign dmem_wdata = sram_wdata_B;

    //==========================================================================
    // Commit/retire debug observation
    //==========================================================================
    assign dbg_commit_pc    = mem_pc;
    assign dbg_commit_instr = mem_instr;
    assign dbg_wb_en        = wb_commit;
    assign dbg_wb_addr      = wb_rd_addr;
    assign dbg_wb_data      = wb_data;

endmodule
