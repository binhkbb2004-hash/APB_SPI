//==============================================================================
// Module      : st_align
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Stage3)
// Description : Store Aligner. Left-shifts the raw rs2 data so the byte/half
//               word lands on the target byte lane selected by addr_lsb, then
//               packs it onto the 32-bit write bus. The byte-enable mask from
//               BE_GEN decides which of those lanes actually commit.
// Note        : Pure combinational. Shift amount = addr_lsb * 8 (only addr_lsb
//               is needed; the access size is resolved by the BE_GEN mask).
//==============================================================================
`include "riscv_defs.vh"

module st_align (
    input  wire [1:0]        addr_lsb,        // alu_result[1:0] (byte offset)
    input  wire [`XLEN-1:0]  ex_rs2_data,     // raw store data (forwarded rs2)
    output wire [`XLEN-1:0]  mem_wdata_pre    // byte-aligned data to SRAM/APB
);

    // Left-shift by addr_lsb*8  -> {addr_lsb,3'b000} wires the barrel shifter
    assign mem_wdata_pre = ex_rs2_data << {addr_lsb, 3'b000};

endmodule
