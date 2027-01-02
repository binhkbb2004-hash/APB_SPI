//==============================================================================
// Module      : apb_gpio
// Project     : RV32I_Zicsr_Zmmul SoC
// Description : APB GPIO (Slave) - the sole APB slave. General-purpose I/O with
//               per-pin direction, output/input data, and a configurable
//               level/edge interrupt controller (Bang 5.3 / 5.4).
//               Runs on the ungated clk_in so it can sense external events and
//               wake a WFI-parked CPU. Responds in 1 cycle (pready always 1).
//
//               Register map (offset, paddr_in[4:2]):
//                 0x000 DIR     R/W  direction   (1=output, 0=input)
//                 0x004 OUT_DATA R/W drive value when output
//                 0x008 IN_DATA  R   synchronized pad value
//                 0x00C IE      R/W  interrupt enable
//                 0x010 ITYPE   R/W  0=level, 1=edge
//                 0x014 IPOL    R/W  0=low/falling, 1=high/rising
//                 0x018 IP      R/W1C interrupt pending (HW set, SW write-1-clear)
//
// Note        : Seven functional blocks (APB IF, register file, 2-FF sync,
//               edge/level detector, pending latch (clear-dominant W1C),
//               IRQ generator, pad driver). Byte writes honour pstrb.
//==============================================================================
`include "riscv_defs.vh"

module apb_gpio #(
    parameter P_N_GPIO = 16              // number of physical pins [pin]
) (
    input  wire        pclk,             // APB clock (ungated clk_in)
    input  wire        prst_n,           // async active-low reset
    // ---- APB interface (from Bridge) ----
    input  wire        psel_gpio_in,
    input  wire        penable_in,
    input  wire        pwrite_in,
    input  wire [15:0] paddr_in,         // GPIO offset region
    input  wire [31:0] pwdata_in,
    input  wire [3:0]  pstrb_in,
    output reg  [31:0] prdata_gpio_out,
    output wire        pready_gpio_out,
    // ---- Physical pads ----
    input  wire [P_N_GPIO-1:0] gpio_pad_in,
    output wire [P_N_GPIO-1:0] gpio_pad_out,
    output wire [P_N_GPIO-1:0] gpio_pad_oe,
    // ---- Interrupt to CPU ----
    output wire        gpio_irq_out
);

    // Register-offset word select (0x000,0x004,... -> 0,1,...)
    localparam [2:0] PL_OFF_DIR = 3'd0, PL_OFF_OUT = 3'd1, PL_OFF_IN  = 3'd2,
                     PL_OFF_IE  = 3'd3, PL_OFF_IT  = 3'd4, PL_OFF_POL = 3'd5,
                     PL_OFF_IP  = 3'd6;
    wire [2:0] off = paddr_in[4:2];

    //--------------------------------------------------------------------------
    // Block 1 : APB Slave Interface - phase decode + per-register write enables
    //--------------------------------------------------------------------------
    wire access  = psel_gpio_in & penable_in;      // ACCESS phase
    wire wr      = access &  pwrite_in;            // write transaction
    wire wr_dir  = wr & (off == PL_OFF_DIR);
    wire wr_out  = wr & (off == PL_OFF_OUT);
    wire wr_ie   = wr & (off == PL_OFF_IE);
    wire wr_it   = wr & (off == PL_OFF_IT);
    wire wr_pol  = wr & (off == PL_OFF_POL);
    wire wr_ip   = wr & (off == PL_OFF_IP);        // W1C to IP

    assign pready_gpio_out = 1'b1;                 // 1-cycle slave

    // Byte-strobe merge : write pwdata into old, byte-lane gated by pstrb
    function [P_N_GPIO-1:0] wr_merge;
        input [P_N_GPIO-1:0] old;
        input [31:0]         wd;
        input [3:0]          strb;
        integer b;
        begin
            wr_merge = old;
            for (b = 0; b < P_N_GPIO; b = b + 1)
                if (strb[b/8]) wr_merge[b] = wd[b];
        end
    endfunction

    //--------------------------------------------------------------------------
    // Block 3 : Input synchronizer (2-FF) - async pad -> pclk domain
    //--------------------------------------------------------------------------
    reg [P_N_GPIO-1:0] gpio_in_meta;               // 1st FF : may be metastable
    reg [P_N_GPIO-1:0] gpio_in_sync;               // 2nd FF : stable
    always @(posedge pclk or negedge prst_n) begin
        if (!prst_n) begin
            gpio_in_meta <= {P_N_GPIO{1'b0}};
            gpio_in_sync <= {P_N_GPIO{1'b0}};
        end
        else begin
            gpio_in_meta <= gpio_pad_in;
            gpio_in_sync <= gpio_in_meta;
        end
    end

    //--------------------------------------------------------------------------
    // Block 4 : Edge Detector + Level Normalizer
    //--------------------------------------------------------------------------
    reg  [P_N_GPIO-1:0] dir_reg, out_reg, ie_reg, itype_reg, ipol_reg;
    reg  [P_N_GPIO-1:0] ip_reg;
    reg  [P_N_GPIO-1:0] s_prev;                    // previous synchronized sample
    wire [P_N_GPIO-1:0] s_now = gpio_in_sync;

    reg  [P_N_GPIO-1:0] event_pulse;
    integer k;
    always @(*) begin
        for (k = 0; k < P_N_GPIO; k = k + 1) begin
            case ({itype_reg[k], ipol_reg[k]})
                2'b00  : event_pulse[k] = ~s_now[k];                    // level low
                2'b01  : event_pulse[k] =  s_now[k];                    // level high
                2'b10  : event_pulse[k] =  s_prev[k] & ~s_now[k];       // falling edge
                2'b11  : event_pulse[k] = ~s_prev[k] &  s_now[k];       // rising  edge
                default: event_pulse[k] = 1'b0;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // Block 2 + 5 : Register File (config) and Pending Latch (clear-dominant W1C)
    //--------------------------------------------------------------------------
    always @(posedge pclk or negedge prst_n) begin
        if (!prst_n) begin
            dir_reg   <= {P_N_GPIO{1'b0}};
            out_reg   <= {P_N_GPIO{1'b0}};
            ie_reg    <= {P_N_GPIO{1'b0}};
            itype_reg <= {P_N_GPIO{1'b0}};
            ipol_reg  <= {P_N_GPIO{1'b0}};
            ip_reg    <= {P_N_GPIO{1'b0}};
            s_prev    <= {P_N_GPIO{1'b0}};
        end
        else begin
            // Config registers (byte-strobed writes)
            if (wr_dir) dir_reg   <= wr_merge(dir_reg,   pwdata_in, pstrb_in);
            else        dir_reg   <= dir_reg;
            if (wr_out) out_reg   <= wr_merge(out_reg,   pwdata_in, pstrb_in);
            else        out_reg   <= out_reg;
            if (wr_ie)  ie_reg    <= wr_merge(ie_reg,    pwdata_in, pstrb_in);
            else        ie_reg    <= ie_reg;
            if (wr_it)  itype_reg <= wr_merge(itype_reg, pwdata_in, pstrb_in);
            else        itype_reg <= itype_reg;
            if (wr_pol) ipol_reg  <= wr_merge(ipol_reg,  pwdata_in, pstrb_in);
            else        ipol_reg  <= ipol_reg;

            // Edge history
            s_prev <= s_now;

            // Pending latch : clear-dominant (W1C wins over a new event same cycle)
            for (k = 0; k < P_N_GPIO; k = k + 1) begin
                if (wr_ip & pwdata_in[k]) ip_reg[k] <= 1'b0;        // W1C clear
                else if (event_pulse[k])  ip_reg[k] <= 1'b1;        // HW set
                else                      ip_reg[k] <= ip_reg[k];   // hold
            end
        end
    end

    //--------------------------------------------------------------------------
    // Block 1 (read path) : register read MUX
    //--------------------------------------------------------------------------
    localparam PL_PAD = 32 - P_N_GPIO;             // zero-extension width
    always @(*) begin
        case (off)
            PL_OFF_DIR : prdata_gpio_out = {{PL_PAD{1'b0}}, dir_reg};
            PL_OFF_OUT : prdata_gpio_out = {{PL_PAD{1'b0}}, out_reg};
            PL_OFF_IN  : prdata_gpio_out = {{PL_PAD{1'b0}}, gpio_in_sync};
            PL_OFF_IE  : prdata_gpio_out = {{PL_PAD{1'b0}}, ie_reg};
            PL_OFF_IT  : prdata_gpio_out = {{PL_PAD{1'b0}}, itype_reg};
            PL_OFF_POL : prdata_gpio_out = {{PL_PAD{1'b0}}, ipol_reg};
            PL_OFF_IP  : prdata_gpio_out = {{PL_PAD{1'b0}}, ip_reg};
            default    : prdata_gpio_out = 32'b0;
        endcase
    end

    //--------------------------------------------------------------------------
    // Block 6 : IRQ Generator - OR-reduce (IP & IE)
    //--------------------------------------------------------------------------
    assign gpio_irq_out = |(ip_reg & ie_reg);

    //--------------------------------------------------------------------------
    // Block 7 : Pad Driver - DIR selects output-enable / drive value
    //--------------------------------------------------------------------------
    assign gpio_pad_oe  = dir_reg;                 // 1 = output, 0 = Hi-Z (input)
    assign gpio_pad_out = out_reg;

endmodule
