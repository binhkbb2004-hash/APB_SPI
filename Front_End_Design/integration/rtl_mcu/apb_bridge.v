//==============================================================================
// Module      : apb_bridge
// Project     : RV32I_Zicsr_Zmmul SoC
// Description : APB Bridge (Master). Sole master on the APB bus - translates the
//               core's simple single-cycle memory request into the 3-phase APB
//               handshake (IDLE -> SETUP -> ACCESS), drives the chip-select for
//               the single GPIO slave, and returns the completion / read-data /
//               error back to the core (Bang 5.1, Bang 5.2).
//
//               Protocol map to the core (verified Phase-9 master port) :
//                 apb_request = bus_sel & (read|write)   -> starts a transaction
//                 apb_done    = (ACCESS & pready)        -> core derives bus_stall
//                 bus_error   = (ACCESS & pready & pslverr)
//               The core computes bus_stall = apb_request & ~apb_done, so the
//               freeze is asserted combinationally in the request cycle (the
//               spec's bridge-side bus_stall, with correct first-cycle stall).
//
// Note        : Moore FSM, 3 always blocks. Address/data/control pass through
//               combinationally - held stable by the pipeline stall for the whole
//               transaction, satisfying APB's stable-SETUP/ACCESS requirement.
//==============================================================================
`include "riscv_defs.vh"

module apb_bridge (
    input  wire        clk_in,          // APB clock (== core clk during any access)
    input  wire        rst_n,           // async active-low reset
    // ---- CPU side : core simple-bus master port ----
    input  wire        apb_request,     // bus_sel & (mem_read | mem_write)
    input  wire        bus_read,        // MMIO load
    input  wire        bus_write,       // MMIO store
    input  wire [`XLEN-1:0] bus_addr,   // byte address (mem_alu_result)
    input  wire [`XLEN-1:0] bus_wdata,  // aligned store data (mem_wdata_pre)
    input  wire [3:0]  bus_wstrb,       // byte strobe (mem_we_mask)
    output wire [`XLEN-1:0] bus_rdata,  // read data back to core
    output wire        apb_done,        // transaction complete (-> bus_stall)
    output wire        bus_error,       // pslverr captured (-> trap access fault)
    // ---- APB side : to the GPIO slave ----
    output wire        psel_gpio,       // chip-select (SETUP | ACCESS)
    output wire        penable,         // 0=SETUP, 1=ACCESS
    output wire        pwrite,          // 1=write, 0=read
    output wire [`XLEN-1:0] paddr,      // APB address (slave decodes [15:0])
    output wire [`XLEN-1:0] pwdata,     // APB write data
    output wire [3:0]  pstrb,           // APB byte strobe
    input  wire [`XLEN-1:0] prdata,     // APB read data from slave
    input  wire        pready,          // slave transaction-done
    input  wire        pslverr          // slave error flag
);

    // FSM states
    localparam [1:0] PL_IDLE   = 2'd0,
                     PL_SETUP  = 2'd1,
                     PL_ACCESS = 2'd2;

    reg [1:0] state, next_state;

    // 1) State register (sequential)
    always @(posedge clk_in or negedge rst_n) begin
        if (!rst_n) state <= PL_IDLE;
        else        state <= next_state;
    end

    // 2) Next-state logic (combinational)
    always @(*) begin
        case (state)
            PL_IDLE   : next_state = apb_request ? PL_SETUP : PL_IDLE;
            PL_SETUP  : next_state = PL_ACCESS;                       // always 1 cycle
            PL_ACCESS : next_state = pready ? PL_IDLE : PL_ACCESS;    // wait on slave
            default   : next_state = PL_IDLE;
        endcase
    end

    // 3) Output logic (Moore on state ; completion qualifies pready/pslverr)
    reg r_psel, r_penable;
    always @(*) begin
        case (state)
            PL_SETUP  : begin r_psel = 1'b1; r_penable = 1'b0; end
            PL_ACCESS : begin r_psel = 1'b1; r_penable = 1'b1; end
            default   : begin r_psel = 1'b0; r_penable = 1'b0; end   // IDLE
        endcase
    end

    assign psel_gpio = r_psel;
    assign penable   = r_penable;

    // Address / data / control : pass through (held stable by the pipeline stall)
    assign pwrite    = bus_write;
    assign paddr     = bus_addr;
    assign pwdata    = bus_wdata;
    assign pstrb     = bus_wstrb;

    // Completion back to the core (final ACCESS cycle)
    assign apb_done  = (state == PL_ACCESS) & pready;
    assign bus_error = (state == PL_ACCESS) & pready & pslverr;
    assign bus_rdata = prdata;                 // valid when apb_done (slave ACCESS)

    // Keep read/write status observable (unused combinational guard)
    wire _unused_rd = bus_read;

endmodule
