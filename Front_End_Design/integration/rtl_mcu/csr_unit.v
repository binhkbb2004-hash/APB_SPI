//==============================================================================
// Module      : csr_unit
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : MEM (Stage4) - the single commit point (precise exception)
// Description : Machine-mode privilege controller. Five logic layers:
//   L1 Read MUX        : csr_addr -> csr_rdata (8:1, default 0)
//   L2 Write Encoder   : CSRRW/RS/RC -> csr_new_value
//   L3 Trap Priority   : pick one cause (IRQ > sync-exc > MRET) per RISC-V
//   L4 Bank Update     : posedge update of 8 CSRs (trap > mret > csr-write)
//   L5 Output Control  : exception_flush, trap_vector
// Bank (8 x 32-bit) : mstatus/mie/mtvec/mscratch/mepc/mcause/mtval/mip.
// Note        : mie/mip use STANDARD RISC-V bit positions (MSIE/P=3,
//               MTIE/P=7, MEIE/P=11) - full 32-bit, not the compact
//               {29'd0,reg[2:0]} of report Bang 3.18 (see review note).
//               mip is a read-only reflection of the incoming IRQ lines.
//==============================================================================
`include "riscv_defs.vh"

module csr_unit (
    input  wire             clk,
    input  wire             rst_n,
    // ---- CSR access (CSRRW/S/C) ----
    input  wire [`CSR_ADDR_W-1:0] mem_csr_addr,
    input  wire [1:0]       mem_csr_op,
    input  wire             mem_csr_read,
    input  wire             mem_csr_write,
    input  wire [`XLEN-1:0] mem_csr_wdata,
    // ---- Synchronous trap conditions ----
    input  wire             is_ecall,
    input  wire             is_mret,
    input  wire             is_ebreak,
    input  wire             mem_misaligned,
    input  wire             mem_bus_error,
    input  wire             mem_illegal_instr,
    input  wire             mem_instr_misaligned,
    input  wire             mem_instr_access_fault,
    input  wire             mem_mem_read,
    input  wire             mem_mem_write,
    // ---- Asynchronous interrupts ----
    input  wire             irq_pending,     // external  (MEIP)
    input  wire             timer_irq,       // timer     (MTIP)
    input  wire             soft_irq,        // software  (MSIP)
    // ---- PC context ----
    input  wire [`XLEN-1:0] mem_pc,          // faulting PC  (sync -> mepc)
    input  wire [`XLEN-1:0] next_commit_pc,  // next PC      (irq  -> mepc)
    input  wire [`XLEN-1:0] mtval_src,       // faulting addr / illegal instr word
    // ---- Main outputs ----
    output reg  [`XLEN-1:0] csr_rdata,       // read data -> WB Result MUX
    output wire             exception_flush, // flush pipeline + block RF commit
    output wire [`XLEN-1:0] trap_vector      // redirect PC (mtvec / mepc)
);

    // Bit positions (standard M-mode)
    localparam PL_MIE   = 3;    // mstatus.MIE
    localparam PL_MPIE  = 7;    // mstatus.MPIE
    localparam PL_SI    = 3;    // mie/mip software-interrupt bit
    localparam PL_TI    = 7;    // mie/mip timer-interrupt bit
    localparam PL_EI     = 11;  // mie/mip external-interrupt bit

    //--------------------------------------------------------------------------
    // CSR bank (7 writable regs + mip read-only reflection)
    //--------------------------------------------------------------------------
    reg [`XLEN-1:0] mstatus_reg, mie_reg, mtvec_reg, mscratch_reg;
    reg [`XLEN-1:0] mepc_reg, mcause_reg, mtval_reg;

    // mip : read-only view of pending interrupt lines (MEIP/MTIP/MSIP)
    wire [`XLEN-1:0] mip_val = {20'b0, irq_pending, 3'b0, timer_irq, 3'b0, soft_irq, 3'b0};

    //--------------------------------------------------------------------------
    // L1 : Read MUX (combinational, default 0 for unimplemented CSR)
    //--------------------------------------------------------------------------
    always @(*) begin
        case (mem_csr_addr)
            `CSR_MSTATUS : csr_rdata = mstatus_reg;
            `CSR_MIE     : csr_rdata = mie_reg;
            `CSR_MTVEC   : csr_rdata = mtvec_reg;
            `CSR_MSCRATCH: csr_rdata = mscratch_reg;
            `CSR_MEPC    : csr_rdata = mepc_reg;
            `CSR_MCAUSE  : csr_rdata = mcause_reg;
            `CSR_MTVAL   : csr_rdata = mtval_reg;
            `CSR_MIP     : csr_rdata = mip_val;
            default      : csr_rdata = {`XLEN{1'b0}};
        endcase
    end

    //--------------------------------------------------------------------------
    // L2 : Write-Data Encoder (CSRRW / CSRRS / CSRRC)
    //--------------------------------------------------------------------------
    reg [`XLEN-1:0] csr_new_value;
    always @(*) begin
        case (mem_csr_op)
            `CSROP_RW : csr_new_value = mem_csr_wdata;                 // overwrite
            `CSROP_RS : csr_new_value = csr_rdata |  mem_csr_wdata;    // set bits
            `CSROP_RC : csr_new_value = csr_rdata & ~mem_csr_wdata;    // clear bits
            default   : csr_new_value = csr_rdata;                     // no change
        endcase
    end

    //--------------------------------------------------------------------------
    // L3 : Trap Priority Encoder (IRQ async > sync exception > MRET)
    //--------------------------------------------------------------------------
    wire mie_global = mstatus_reg[PL_MIE];

    // enabled + pending interrupts
    wire irq_mei = mie_global & mie_reg[PL_EI] & irq_pending;
    wire irq_msi = mie_global & mie_reg[PL_SI] & soft_irq;
    wire irq_mti = mie_global & mie_reg[PL_TI] & timer_irq;

    // synchronous exceptions (always fire when present)
    wire exc_iam   = mem_instr_misaligned;               // instr addr misaligned
    wire exc_iaf   = mem_instr_access_fault;             // instr access fault
    wire exc_ill   = mem_illegal_instr;                  // illegal instruction
    wire exc_bkpt  = is_ebreak;                          // breakpoint
    wire exc_lam   = mem_misaligned & mem_mem_read;      // load  addr misaligned
    wire exc_laf   = mem_bus_error  & mem_mem_read;      // load  access fault
    wire exc_sam   = mem_misaligned & mem_mem_write;     // store addr misaligned
    wire exc_saf   = mem_bus_error  & mem_mem_write;     // store access fault
    wire exc_ecall = is_ecall;                           // ECALL from M-mode

    wire irq_any = irq_mei | irq_msi | irq_mti;
    wire exc_any = exc_iam | exc_iaf | exc_ill | exc_bkpt |
                   exc_lam | exc_laf | exc_sam | exc_saf | exc_ecall;

    wire trap_fire = irq_any | exc_any;
    wire mret_fire = is_mret & ~trap_fire;

    // Priority-select the single active cause
    reg [`XLEN-1:0] sel_mcause;
    reg             sel_is_irq;
    always @(*) begin
        if      (irq_mei)   begin sel_mcause = `MC_IRQ_EXT;        sel_is_irq = 1'b1; end
        else if (irq_msi)   begin sel_mcause = `MC_IRQ_SOFT;       sel_is_irq = 1'b1; end
        else if (irq_mti)   begin sel_mcause = `MC_IRQ_TIMER;      sel_is_irq = 1'b1; end
        else if (exc_iam)   begin sel_mcause = `MC_INST_MISALIGN;  sel_is_irq = 1'b0; end
        else if (exc_iaf)   begin sel_mcause = `MC_INST_ACCESS;    sel_is_irq = 1'b0; end
        else if (exc_ill)   begin sel_mcause = `MC_ILLEGAL;        sel_is_irq = 1'b0; end
        else if (exc_bkpt)  begin sel_mcause = `MC_BREAKPOINT;     sel_is_irq = 1'b0; end
        else if (exc_lam)   begin sel_mcause = `MC_LOAD_MISALIGN;  sel_is_irq = 1'b0; end
        else if (exc_laf)   begin sel_mcause = `MC_LOAD_ACCESS;    sel_is_irq = 1'b0; end
        else if (exc_sam)   begin sel_mcause = `MC_STORE_MISALIGN; sel_is_irq = 1'b0; end
        else if (exc_saf)   begin sel_mcause = `MC_STORE_ACCESS;   sel_is_irq = 1'b0; end
        else if (exc_ecall) begin sel_mcause = `MC_ECALL_M;        sel_is_irq = 1'b0; end
        else                begin sel_mcause = {`XLEN{1'b0}};      sel_is_irq = 1'b0; end
    end

    // mepc source : sync -> faulting PC ; async IRQ -> next uncommitted PC
    wire [`XLEN-1:0] mepc_next = sel_is_irq ? next_commit_pc : mem_pc;

    // mtval : faulting addr / illegal instr word ; 0 for ecall/ebreak/irq
    reg [`XLEN-1:0] mtval_next;
    always @(*) begin
        case (sel_mcause)
            `MC_INST_MISALIGN, `MC_INST_ACCESS, `MC_ILLEGAL,
            `MC_LOAD_MISALIGN, `MC_LOAD_ACCESS,
            `MC_STORE_MISALIGN, `MC_STORE_ACCESS : mtval_next = mtval_src;
            default                              : mtval_next = {`XLEN{1'b0}};
        endcase
    end

    //--------------------------------------------------------------------------
    // L4 : CSR Bank Update (posedge) - priority trap > mret > csr-write
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mstatus_reg  <= 32'h0000_1800;   // MPP=11, MIE=0, MPIE=0
            mie_reg      <= {`XLEN{1'b0}};
            mtvec_reg    <= {`XLEN{1'b0}};
            mscratch_reg <= {`XLEN{1'b0}};
            mepc_reg     <= {`XLEN{1'b0}};
            mcause_reg   <= {`XLEN{1'b0}};
            mtval_reg    <= {`XLEN{1'b0}};
        end
        else if (trap_fire) begin            // enter trap : save context
            mepc_reg           <= mepc_next;
            mcause_reg         <= sel_mcause;
            mtval_reg          <= mtval_next;
            mstatus_reg[PL_MPIE] <= mstatus_reg[PL_MIE]; // MPIE <- MIE
            mstatus_reg[PL_MIE]  <= 1'b0;                // MIE  <- 0
            mstatus_reg[12:11]   <= 2'b11;               // MPP  <- M
        end
        else if (mret_fire) begin            // return from trap : restore
            mstatus_reg[PL_MIE]  <= mstatus_reg[PL_MPIE];// MIE  <- MPIE
            mstatus_reg[PL_MPIE] <= 1'b1;                // MPIE <- 1
            mstatus_reg[12:11]   <= 2'b11;               // MPP  <- M
        end
        else if (mem_csr_write) begin        // CSRRW/S/C commit
            case (mem_csr_addr)
                `CSR_MSTATUS : mstatus_reg  <= csr_new_value;
                `CSR_MIE     : mie_reg      <= csr_new_value;
                `CSR_MTVEC   : mtvec_reg    <= csr_new_value;
                `CSR_MSCRATCH: mscratch_reg <= csr_new_value;
                `CSR_MEPC    : mepc_reg     <= csr_new_value;
                `CSR_MCAUSE  : mcause_reg   <= csr_new_value;
                `CSR_MTVAL   : mtval_reg    <= csr_new_value;
                default      : mstatus_reg  <= mstatus_reg;  // mip/unknown : read-only hold
            endcase
        end
        else begin
            mstatus_reg <= mstatus_reg;      // hold
        end
    end

    //--------------------------------------------------------------------------
    // L5 : Output Pipeline Control (combinational)
    //--------------------------------------------------------------------------
    assign exception_flush = trap_fire | mret_fire;
    assign trap_vector     = trap_fire ? mtvec_reg :
                             mret_fire ? mepc_reg  : {`XLEN{1'b0}};

endmodule
