//==============================================================================
// Module      : dmem_sram
// Project     : RV32I_Zicsr_Zmmul SoC
// Description : Data memory - synchronous 1R1W SRAM. The load read address is
//               issued one stage early (EX) so load data lands at MEM; the store
//               write (byte-masked) commits at MEM. Separate read/write ports
//               remove the load-in-EX vs store-in-MEM structural conflict.
//               Behavioural stand-in for a SKY130/OpenRAM 1RW1R macro.
//
// Macro map   : write side -> port0 (RW used as write) : csb0/web0/addr0/din0 ;
//               read  side -> port1 (R)                : csb1/addr1/dout1.
//
// Note        : A byte-wise write-first bypass handles an adjacent store-then-
//               load to the SAME word (store->load forwarding). In silicon this
//               is a read-data bypass mux around the macro, not a cell property.
//==============================================================================
`include "riscv_defs.vh"

module dmem_sram #(
    parameter     P_WORD_AW   = 11,              // word-address width (2048 words) [bit]
    parameter     P_DEPTH     = 2048,            // depth                           [word]
    parameter     P_INIT_FILE = "memfile.hex"    // optional data image (hex)
) (
    input  wire        clk,                      // synchronous read/write clock
    input  wire        rst_n,                    // async low -> prime read reg to 0
    // ---- Read port (address from EX, 1-cycle) ----
    input  wire [31:0] raddr,                    // load byte address (ex_alu_result)
    input  wire        re,                       // read enable (0 on MMIO / no load)
    output reg  [31:0] rdata,                    // load word (1-cycle latency)
    // ---- Write port (address from MEM, byte-masked) ----
    input  wire [31:0] waddr,                    // store byte address (mem_alu_result)
    input  wire [3:0]  we,                       // per-byte write strobe
    input  wire [31:0] wdata                     // aligned store data
);

    reg [31:0] mem [0:P_DEPTH-1];
    wire [P_WORD_AW-1:0] word_r = raddr[P_WORD_AW+1:2];
    wire [P_WORD_AW-1:0] word_w = waddr[P_WORD_AW+1:2];

    initial begin
        $readmemh(P_INIT_FILE, mem);
    end

    // Store->Load write-first bypass : same-word read-during-write merges the
    // just-written bytes into the read data (byte-wise, honouring we).
    wire        bwd = re & (word_r == word_w);
    reg [31:0]  rdata_n;
    always @(*) begin
        rdata_n = mem[word_r];
        if (bwd & we[0]) rdata_n[ 7: 0] = wdata[ 7: 0];
        if (bwd & we[1]) rdata_n[15: 8] = wdata[15: 8];
        if (bwd & we[2]) rdata_n[23:16] = wdata[23:16];
        if (bwd & we[3]) rdata_n[31:24] = wdata[31:24];
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rdata <= {32{1'b0}};
        end
        else begin
            // Byte-masked write (store)
            if (we[0]) mem[word_w][ 7: 0] <= wdata[ 7: 0];
            if (we[1]) mem[word_w][15: 8] <= wdata[15: 8];
            if (we[2]) mem[word_w][23:16] <= wdata[23:16];
            if (we[3]) mem[word_w][31:24] <= wdata[31:24];
            // Gated read (load) with write-first bypass
            if (re) rdata <= rdata_n;            // sync read, 1-cycle latency
            else    rdata <= rdata;              // hold when no read requested
        end
    end

endmodule
