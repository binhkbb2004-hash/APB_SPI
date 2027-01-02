//==============================================================================
// Module      : imem_sram
// Project     : RV32I_Zicsr_Zmmul SoC
// Description : Instruction memory - synchronous read SRAM serving the fetch
//               port (read-only during operation). Behavioural stand-in for a
//               SKY130/OpenRAM 1RW macro (its write port is used only for boot/
//               program load; here the image is pre-loaded via $readmemh).
//
// Macro map   : clk  -> clk0 ; addr[word] -> addr0 ; rdata -> dout0 ;
//               stall -> csb0 (chip-select / clock-enable : when stalled the
//               macro is deselected so dout0 holds the in-flight instruction).
//
// Note        : 1-cycle sync read. On reset the output is primed to NOP so the
//               first fetched word is a clean bubble (no stale mem[0] leak).
//==============================================================================
`include "riscv_defs.vh"

module imem_sram #(
    parameter     P_WORD_AW   = 11,              // word-address width (2048 words) [bit]
    parameter     P_DEPTH     = 2048,            // depth                           [word]
    parameter     P_INIT_FILE = "memfile.hex"    // program image (hex, one word/line)
) (
    input  wire        clk,                      // synchronous read clock
    input  wire        rst_n,                    // async low -> prime output to NOP
    input  wire [31:0] addr,                     // byte fetch address (PC)
    input  wire        stall,                    // 1 = freeze fetch (hold output)
    output reg  [31:0] rdata                     // fetched word (1-cycle latency)
);

    reg [31:0] mem [0:P_DEPTH-1];
    wire [P_WORD_AW-1:0] word_a = addr[P_WORD_AW+1:2];

    initial begin
        $readmemh(P_INIT_FILE, mem);
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)      rdata <= `NOP_INSTR;    // reset prime : clean NOP bubble
        else if (stall)  rdata <= rdata;         // hold in-flight instruction
        else             rdata <= mem[word_a];   // sync read, 1-cycle latency
    end

endmodule
