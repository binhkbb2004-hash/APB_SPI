//==============================================================================
// Module      : if_id_reg
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Boundary    : IF (Stage1) -> ID (Stage2)
// Description : IF/ID pipeline register. Latches {pc, pc+4, instr}. On flush
//               (branch taken / trap) it injects a NOP so the wrong-path
//               instruction becomes a harmless bubble. On stall it freezes.
// Note        : Priority reset > flush > stall > latch (flush dominates stall).
//==============================================================================
`include "riscv_defs.vh"

module if_id_reg (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             flush,          // flush_if   : kill fetched instr -> NOP
    input  wire             stall,          // stall_if_id: hold current instr
    // ---- from Stage1_IF ----
    input  wire [`XLEN-1:0] if_pc,          // aligned PC (pc_delayed)
    input  wire [`XLEN-1:0] if_pc_plus_4,   // link / sequential address
    input  wire [`XLEN-1:0] if_instr,       // fetched machine code
    // ---- to Stage2_ID ----
    output reg  [`XLEN-1:0] id_pc,
    output reg  [`XLEN-1:0] id_pc_plus_4,
    output reg  [`XLEN-1:0] id_instr
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_pc        <= `RESET_PC;
            id_pc_plus_4 <= `RESET_PC;
            id_instr     <= `NOP_INSTR;
        end
        else if (flush) begin               // bubble : NOP instruction
            id_pc        <= `RESET_PC;
            id_pc_plus_4 <= `RESET_PC;
            id_instr     <= `NOP_INSTR;
        end
        else if (stall) begin               // hold
            id_pc        <= id_pc;
            id_pc_plus_4 <= id_pc_plus_4;
            id_instr     <= id_instr;
        end
        else begin                          // advance
            id_pc        <= if_pc;
            id_pc_plus_4 <= if_pc_plus_4;
            id_instr     <= if_instr;
        end
    end

endmodule
