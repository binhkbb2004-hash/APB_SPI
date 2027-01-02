//==============================================================================
// Module      : be_gen
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Stage3)
// Description : Byte-Enable Generator. Decodes the store size and the two low
//               address bits into a 4-bit write mask (we_mask) that selects
//               which byte lanes of the 32-bit SRAM word are actually written.
//               Non-store instructions and misaligned stores force 4'b0000.
// Note        : Pure combinational. ex_mem_write is the master write gate.
//==============================================================================
`include "riscv_defs.vh"

module be_gen (
    input  wire [1:0] ex_mem_size,   // 00=Byte, 01=Half, 10=Word
    input  wire [1:0] addr_lsb,      // alu_result[1:0] (byte offset in word)
    input  wire       ex_mem_write,  // 1 = store instruction (master enable)
    output reg  [3:0] we_mask        // per-byte write strobe to SRAM port B
);

    // Decode mask - default 0000 (no write), full case + default (no latch)
    always @(*) begin
        we_mask = 4'b0000;                                   // default: no write
        if (ex_mem_write) begin
            case (ex_mem_size)
                `SZ_WORD : we_mask = (addr_lsb == 2'b00) ? 4'b1111 : 4'b0000; // SW aligned only
                `SZ_HALF : begin
                    case (addr_lsb)
                        2'b00  : we_mask = 4'b0011;          // SH low  half
                        2'b10  : we_mask = 4'b1100;          // SH high half
                        default: we_mask = 4'b0000;          // misaligned -> trap, no write
                    endcase
                end
                `SZ_BYTE : begin
                    case (addr_lsb)
                        2'b00  : we_mask = 4'b0001;          // SB byte 0
                        2'b01  : we_mask = 4'b0010;          // SB byte 1
                        2'b10  : we_mask = 4'b0100;          // SB byte 2
                        2'b11  : we_mask = 4'b1000;          // SB byte 3
                        default: we_mask = 4'b0000;
                    endcase
                end
                default  : we_mask = 4'b0000;                // reserved size
            endcase
        end
        else begin
            we_mask = 4'b0000;                               // not a store
        end
    end

endmodule
