//==============================================================================
// Module      : trap_detect_csr
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : MEM (Stage4)
// Description : Combinational bridge between the memory datapath and CSR_Unit.
//               Detects data-access synchronous traps at the commit point:
//                 - mem_misaligned : LW/SW with addr[1:0]!=00, LH/SH addr[0]!=0
//                 - mem_bus_error  : APB access fault (pslverr) pass-through
//               CSR_Unit splits Load vs Store (mcause 4/6 or 5/7) using
//               mem_mem_read / mem_mem_write.
//==============================================================================
`include "riscv_defs.vh"

module trap_detect_csr (
    input  wire [1:0] addr_lsb,       // mem_alu_result[1:0] : byte offset
    input  wire [1:0] mem_mem_size,   // 00=Byte, 01=Half, 10=Word
    input  wire       mem_mem_read,   // 1 = Load
    input  wire       mem_mem_write,  // 1 = Store
    input  wire       bus_error,      // APB pslverr from bus bridge
    output wire       mem_misaligned, // 1 = address-misaligned trap condition
    output wire       mem_bus_error   // 1 = access-fault trap condition
);

    // Misalignment by size : Word needs addr[1:0]=00, Half needs addr[0]=0, Byte free
    reg misalign_raw;
    always @(*) begin
        case (mem_mem_size)
            `SZ_WORD : misalign_raw = (addr_lsb != 2'b00);  // 4-byte align
            `SZ_HALF : misalign_raw = (addr_lsb[0] != 1'b0);// 2-byte align
            `SZ_BYTE : misalign_raw = 1'b0;                 // always aligned
            default  : misalign_raw = 1'b0;                 // reserved size
        endcase
    end

    // Only a real memory access can raise these traps
    assign mem_misaligned = (mem_mem_read | mem_mem_write) & misalign_raw;
    assign mem_bus_error  = bus_error;                      // pass-through from bridge

endmodule
