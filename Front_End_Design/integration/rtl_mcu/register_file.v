//==============================================================================
// Module      : register_file
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : read @ ID (Stage2) , write @ MEM (Stage4)
// Description : 32 x 32-bit general-purpose register file.
//               - Asynchronous (combinational) dual read ports RD1/RD2.
//               - Synchronous single write port (clk already PMU-gated).
//               - x0 hardwired to 0 (never stored, read returns 0).
//               - Write-Port Guard : WE_Real = wb_reg_write & ~exception_flush
//                 & ~bus_stall (block garbage write on trap / bus-wait).
//               - Internal write-first bypass resolves distance-2 RAW
//                 (write in MEM forwarded to read in ID same cycle).
//==============================================================================
`include "riscv_defs.vh"

module register_file (
    input  wire                   clk,             // gated CPU clock
    input  wire                   wb_reg_write,    // WB write request (from MEM)
    input  wire                   exception_flush, // 1 = trap -> block write
    input  wire                   bus_stall,       // 1 = APB busy -> block write
    input  wire [`REG_ADDR_W-1:0] A1,              // rs1 read index (ID)
    input  wire [`REG_ADDR_W-1:0] A2,              // rs2 read index (ID)
    input  wire [`REG_ADDR_W-1:0] A3,              // rd  write index (MEM)
    input  wire [`XLEN-1:0]       WD3,             // write data = wb_data (MEM)
    output wire [`XLEN-1:0]       RD1,             // rs1 read data
    output wire [`XLEN-1:0]       RD2              // rs2 read data
);

    // 32 physical registers (index 0 present but never written / read as 0)
    reg [`XLEN-1:0] regs [0:31];

    // Write-Port Guard : only a clean, non-x0 write commits
    wire we_real = wb_reg_write & ~exception_flush & ~bus_stall;
    wire wr_en   = we_real & (A3 != {`REG_ADDR_W{1'b0}});

    // Synchronous write with explicit hold (flop-with-enable)
    always @(posedge clk) begin
        if (wr_en) begin
            regs[A3] <= WD3;             // commit result to rd
        end
        else begin
            regs[A3] <= regs[A3];        // hold (no architectural change)
        end
    end

    // Async read : x0 -> 0 ; write-first bypass ; else stored value
    assign RD1 = (A1 == {`REG_ADDR_W{1'b0}}) ? {`XLEN{1'b0}} :
                 (wr_en && (A1 == A3))       ? WD3           : regs[A1];
    assign RD2 = (A2 == {`REG_ADDR_W{1'b0}}) ? {`XLEN{1'b0}} :
                 (wr_en && (A2 == A3))       ? WD3           : regs[A2];

endmodule
