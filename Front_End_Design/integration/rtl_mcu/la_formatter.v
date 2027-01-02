//==============================================================================
// Module      : la_formatter
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : MEM (Stage4)
// Description : Load Align + Format. Right-shifts the raw 32-bit word read from
//               SRAM / APB so the target byte/half lands on the LSB, then
//               sign- or zero-extends it to 32-bit per the load variant before
//               feeding the Write-Back Result MUX.
// Note        : Pure combinational. Shift amount = addr_lsb * 8.
//==============================================================================
`include "riscv_defs.vh"

module la_formatter (
    input  wire [`XLEN-1:0] load_data_raw,       // raw word from SRAM or APB bridge
    input  wire [1:0]       addr_lsb,            // mem_alu_result[1:0] (byte offset)
    input  wire [1:0]       mem_mem_size,        // 00=Byte, 01=Half, 10=Word
    input  wire             mem_mem_uns,         // 1 = zero-extend (LBU/LHU), 0 = sign
    output reg  [`XLEN-1:0] load_data_formatted  // aligned + extended load result
);

    // Step 1 : right-shift target byte/half down to the LSB position
    wire [`XLEN-1:0] shifted = load_data_raw >> {addr_lsb, 3'b000};

    // Step 2 : size select + sign/zero extension - full case + default (no latch)
    always @(*) begin
        case (mem_mem_size)
            `SZ_BYTE : load_data_formatted = mem_mem_uns ? {24'b0, shifted[7:0]}              // LBU
                                                         : {{24{shifted[7]}},  shifted[7:0]}; // LB
            `SZ_HALF : load_data_formatted = mem_mem_uns ? {16'b0, shifted[15:0]}             // LHU
                                                         : {{16{shifted[15]}}, shifted[15:0]};// LH
            `SZ_WORD : load_data_formatted = shifted;                                         // LW
            default  : load_data_formatted = shifted;                                         // safe default
        endcase
    end

endmodule
