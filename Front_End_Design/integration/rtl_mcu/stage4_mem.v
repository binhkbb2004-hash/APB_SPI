//==============================================================================
// Module      : stage4_mem
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Stage       : 4 - Memory Access + Write-Back (single commit stage)
// Description : Routes the data access to SRAM or the APB bridge by MMIO tag,
//               formats load data (LA_Formatter), detects data-access traps
//               (Trap_Detect), builds the APB request, generates the global
//               bus_stall, and selects the 5-source Write-Back result
//               (MUL > ALU/Load/PC+4/CSR). The 3-condition Write-Back Gate
//               produces the final RF write enable.
// Note        : Pure combinational. CSR_Unit, the MUL unit and the SRAM/APB
//               blocks are instantiated at the core top and wired here.
//               The SRAM data read is issued one stage early (EX) via a 1R1W
//               port B; this stage drives only the store-write side.
//==============================================================================
`include "riscv_defs.vh"

module stage4_mem (
    // ---- From EX_MEM_Reg ----
    input  wire [`XLEN-1:0] mem_alu_result,
    input  wire [`XLEN-1:0] mem_wdata_pre,
    input  wire [3:0]       mem_we_mask,
    input  wire [`REG_ADDR_W-1:0] mem_rd_addr,
    input  wire             mem_reg_write,
    input  wire [1:0]       mem_result_src,
    input  wire             mem_mem_read,
    input  wire             mem_mem_write,
    input  wire [1:0]       mem_mem_size,
    input  wire             mem_mem_uns,
    input  wire             mem_is_mul,
    input  wire [`XLEN-1:0] mem_pc_plus_4,
    input  wire [`XLEN-1:0] mem_instr,
    input  wire             mem_illegal,
    // ---- From memory / peripherals / satellites ----
    input  wire [`XLEN-1:0] mem_rdata_B,     // SRAM port-B read data (1-cycle)
    input  wire [`XLEN-1:0] bus_rdata,       // APB read data
    input  wire             bus_error,       // APB pslverr
    input  wire             apb_done,        // APB transaction complete
    input  wire [`XLEN-1:0] mem_mul_result,  // MUL Phase-2 result
    input  wire [`XLEN-1:0] csr_rdata,       // CSR read data
    input  wire             exception_flush, // trap/MRET fired (from CSR_Unit)
    // ---- Write-Back -> Register File ----
    output wire [`REG_ADDR_W-1:0] wb_rd_addr,
    output wire [`XLEN-1:0] wb_data,
    output wire             wb_reg_write,
    // ---- SRAM port-B write side ----
    output wire [3:0]       ram_we,          // byte write-enable (gated)
    output wire [`XLEN-1:0] mem_wdata_out,   // store data to SRAM
    // ---- APB bridge control ----
    output wire             apb_request,
    output wire             bus_read,
    output wire             bus_write,
    output wire [3:0]       bus_wstrb,
    output wire [`XLEN-1:0] bus_addr,
    output wire [`XLEN-1:0] bus_wdata,
    output wire             bus_stall,       // global pipeline freeze
    // ---- To CSR_Unit ----
    output wire             mem_misaligned,
    output wire             mem_bus_error,
    output wire [`XLEN-1:0] mtval_src
);

    // MMIO decode + SRAM write-enable gating (reuse EX decoder block)
    wire w_is_periph;
    address_decoder u_address_decoder (
        .addr_hi      (mem_alu_result[31:24]),
        .we_mask      (mem_we_mask),
        .bus_sel      (w_is_periph),
        .dmem_we_pre  (ram_we)
    );

    assign mem_wdata_out = mem_wdata_pre;          // to SRAM wdata_B

    // APB peripheral transaction
    assign apb_request = (mem_mem_read | mem_mem_write) & w_is_periph;
    assign bus_read    = mem_mem_read  & w_is_periph;
    assign bus_write   = mem_mem_write & w_is_periph;
    assign bus_wstrb   = mem_we_mask;              // byte strobe for APB write
    assign bus_addr    = mem_alu_result;
    assign bus_wdata   = mem_wdata_pre;
    assign bus_stall   = apb_request & ~apb_done;  // freeze until slave responds

    // Load data : peripheral vs SRAM, then align + extend
    wire [`XLEN-1:0] load_data_raw = w_is_periph ? bus_rdata : mem_rdata_B;
    wire [`XLEN-1:0] load_data_formatted;
    la_formatter u_la_formatter (
        .load_data_raw       (load_data_raw),
        .addr_lsb            (mem_alu_result[1:0]),
        .mem_mem_size        (mem_mem_size),
        .mem_mem_uns         (mem_mem_uns),
        .load_data_formatted (load_data_formatted)
    );

    // Data-access trap detection
    trap_detect_csr u_trap_detect_csr (
        .addr_lsb       (mem_alu_result[1:0]),
        .mem_mem_size   (mem_mem_size),
        .mem_mem_read   (mem_mem_read),
        .mem_mem_write  (mem_mem_write),
        .bus_error      (bus_error),
        .mem_misaligned (mem_misaligned),
        .mem_bus_error  (mem_bus_error)
    );

    // mtval : illegal -> instruction word ; faults -> effective address
    assign mtval_src = mem_illegal ? mem_instr : mem_alu_result;

    // Write-Back Result MUX (5 sources, MUL has priority)
    reg [`XLEN-1:0] wb_data_r;
    always @(*) begin
        if (mem_is_mul) begin
            wb_data_r = mem_mul_result;
        end
        else begin
            case (mem_result_src)
                `RES_ALU : wb_data_r = mem_alu_result;
                `RES_MEM : wb_data_r = load_data_formatted;
                `RES_PC4 : wb_data_r = mem_pc_plus_4;
                `RES_CSR : wb_data_r = csr_rdata;
                default  : wb_data_r = mem_alu_result;
            endcase
        end
    end
    assign wb_data = wb_data_r;

    // Write-Back Gate : 3 conditions (clean commit only)
    assign wb_rd_addr   = mem_rd_addr;
    assign wb_reg_write = mem_reg_write & ~exception_flush & ~bus_stall;

endmodule
