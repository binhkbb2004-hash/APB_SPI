//==============================================================================
// Module      : address_decoder
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : EX (Stage3)
// Description : MMIO space decoder. Inspects the high byte of the effective
//               address to classify SRAM vs peripheral (APB) region, and gates
//               the raw byte-enable so a store aimed at MMIO never corrupts the
//               internal SRAM (the transaction is routed to the APB bridge at
//               Stage4 instead).
// Note        : Pure combinational. MEM-stage routing (w_is_periph / apb_request
//               / load-data MUX) lives inside Stage4_MEM, reusing the same tag.
//==============================================================================
`include "riscv_defs.vh"

module address_decoder (
    input  wire [7:0] addr_hi,       // alu_result[31:24] : effective address high byte
    input  wire [3:0] we_mask,       // raw byte-enable from BE_GEN
    output wire       bus_sel,       // 0 = SRAM region, 1 = MMIO (APB) region
    output wire [3:0] dmem_we_pre    // SRAM byte-enable, forced 0 on MMIO access
);

    // MMIO region = 0x40xx_xxxx  -> match high byte against the tag
    assign bus_sel     = (addr_hi == `MMIO_TAG);

    // Pass the mask to SRAM only for the SRAM region; block it for MMIO stores
    assign dmem_we_pre = bus_sel ? 4'b0000 : we_mask;

endmodule
