//==============================================================================
// Module      : hazard_unit
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Scope       : combinational satellite (stall + flush controller)
// Description : Detects the three inherent pipeline hazards and drives the
//               pipeline-register control signals:
//                 - Data   : load-use / mul-use  -> stall 1 cycle + bubble
//                 - Control: branch/JAL/JALR taken -> flush IF/ID + ID/EX
//                 - Trap   : exception/IRQ fire    -> flush IF/ID + ID/EX + EX/MEM
//               Bus-wait (APB) freezes the front-end via stall_pc/stall_if_id.
// Note        : Pure combinational (3 logic layers). bus_stall additionally
//               freezes ID_EX_Reg & EX_MEM_Reg by direct top-level wiring
//               (see MUL stall_mem_advance) - not re-emitted here.
//==============================================================================
`include "riscv_defs.vh"

module hazard_unit (
    // ---- ID-stage consumer (from IF_ID_Reg + Control Unit) -----------------
    input  wire [`REG_ADDR_W-1:0] id_rs1_addr,    // rs1 index of instr in ID
    input  wire [`REG_ADDR_W-1:0] id_rs2_addr,    // rs2 index of instr in ID
    input  wire                   id_uses_rs1,    // 1 = ID instr truly reads rs1
    input  wire                   id_uses_rs2,    // 1 = ID instr truly reads rs2
    // ---- EX-stage producer / branch (from ID_EX_Reg + Stage3) --------------
    input  wire [`REG_ADDR_W-1:0] ex_rd_addr,     // rd index of instr in EX
    input  wire                   ex_mem_read,    // 1 = EX instr is a load
    input  wire                   ex_is_mul,      // 1 = EX instr is MUL (2-cycle)
    input  wire                   ex_reg_write,   // 1 = EX instr will write RF
    input  wire                   branch_taken,   // 1 = branch/JAL/JALR taken
    // ---- MEM / CSR / Bus event flags ---------------------------------------
    input  wire                   exception_flush,// 1 = trap/IRQ fired (CSR_Unit)
    input  wire                   bus_stall,      // 1 = APB transaction busy
    // ---- Stall outputs (hold current value) --------------------------------
    output wire                   stall_pc,       // freeze PC register
    output wire                   stall_if_id,    // freeze IF_ID_Reg
    output wire                   flush_id_ex,    // insert bubble into ID_EX_Reg
    // ---- Flush outputs (force NOP) -----------------------------------------
    output wire                   flush_if,       // kill IF_ID_Reg
    output wire                   flush_id,       // kill ID_EX_Reg
    output wire                   flush_ex        // kill EX_MEM_Reg (trap only)
);

    //--------------------------------------------------------------------------
    // Layer 1 : data hazard detection (RAW : consumer ID vs producer EX)
    //--------------------------------------------------------------------------
    wire raw_rs1 = id_uses_rs1 & ex_reg_write &
                   (ex_rd_addr != {`REG_ADDR_W{1'b0}}) & (ex_rd_addr == id_rs1_addr);
    wire raw_rs2 = id_uses_rs2 & ex_reg_write &
                   (ex_rd_addr != {`REG_ADDR_W{1'b0}}) & (ex_rd_addr == id_rs2_addr);

    wire load_use_hazard = ex_mem_read & (raw_rs1 | raw_rs2); // load data ready only at MEM
    wire mul_use_hazard  = ex_is_mul  & (raw_rs1 | raw_rs2);  // MUL result ready only at MEM

    //--------------------------------------------------------------------------
    // Layer 2 : control hazard detection
    //--------------------------------------------------------------------------
    wire branch_flush_req = branch_taken;      // wrong-path instrs in IF/ID, ID/EX
    wire trap_flush_req   = exception_flush;   // precise-exception / IRQ redirect

    //--------------------------------------------------------------------------
    // Layer 3 : pipeline control synthesis
    //--------------------------------------------------------------------------
    // Front-end freezes on data-wait OR bus-wait
    assign stall_pc    = load_use_hazard | mul_use_hazard | bus_stall;
    assign stall_if_id = load_use_hazard | mul_use_hazard | bus_stall;

    // Bubble into ID_EX while the late (load/mul) result is still in flight
    assign flush_id_ex = load_use_hazard | mul_use_hazard;

    // Kill wrong-path (branch) or pre-trap instructions
    assign flush_if    = branch_flush_req | trap_flush_req;
    assign flush_id    = branch_flush_req | trap_flush_req;
    assign flush_ex    = trap_flush_req;       // only a trap reaches the EX/MEM boundary

endmodule
