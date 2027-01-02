//==============================================================================
// Module      : riscv_soc_top
// Project     : RV32I_Zicsr_Zmmul SoC
// Description : System-on-Chip integration top. Wires the CPU core, the unified
//               instruction+data SRAM, the PMU clock root, and the APB
//               peripheral subsystem (Bridge master + GPIO slave) into a
//               complete microcontroller (matches RISCV_SoC_Top_Tree).
//
//               Hierarchy :
//                 riscv_soc_top
//                 +- riscv_core_top   (clk_gated)   : 4-stage CPU + satellites
//                 +- imem_sram        (clk_gated)   : instruction SRAM (1RW macro)
//                 +- dmem_sram        (clk_gated)   : data SRAM (1RW1R macro)
//                 +- pmu              (clk_in)      : clock gating root
//                 +- apb_bridge       (clk_in)      : APB master FSM
//                 +- apb_gpio         (clk_in)      : APB GPIO slave
//
//               Memory is split IMEM/DMEM so each maps onto an available
//               SKY130/OpenRAM macro port-config (unified 2R1W has none). Code
//               lives in IMEM, data in DMEM; the data path never fetches and the
//               fetch path never loads, so the split is transparent to the ISA
//               for code-vs-data-separated images.
//
//               Clock domains : the core and SRAM run on the PMU-gated clock;
//               the PMU, bridge and GPIO run on the free-running clk_in. During
//               any MMIO access the core is awake (clk_gated == clk_in), so the
//               bridge handshake is synchronous; the GPIO stays alive on clk_in
//               to detect events and wake a WFI-parked CPU via its interrupt.
//==============================================================================
`include "riscv_defs.vh"

module riscv_soc_top #(
    parameter P_N_GPIO   = 16,                   // GPIO pin count   [pin]
    parameter P_INIT_FILE = "memfile.hex"        // SRAM program image
) (
    input  wire                 clk_in,          // free-running source clock
    input  wire                 rst_n,           // async active-low reset
    // ---- External interrupt sources (GPIO drives MEIP internally) ----
    input  wire                 irq_timer,       // timer    -> MTIP
    input  wire                 irq_soft,        // software -> MSIP
    // ---- GPIO physical pads ----
    input  wire [P_N_GPIO-1:0]  gpio_pad_in,
    output wire [P_N_GPIO-1:0]  gpio_pad_out,
    output wire [P_N_GPIO-1:0]  gpio_pad_oe,
    // ---- Commit/retire debug observation (from the core) ----
    output wire [`XLEN-1:0]     dbg_commit_pc,
    output wire [`XLEN-1:0]     dbg_commit_instr,
    output wire                 dbg_wb_en,
    output wire [`REG_ADDR_W-1:0] dbg_wb_addr,
    output wire [`XLEN-1:0]     dbg_wb_data
);

    //==========================================================================
    // Clock root : PMU gates clk_in -> clk_gated (core + SRAM)
    //==========================================================================
    wire clk_gated;
    wire sleep_commit;                            // committed WFI, from core
    wire gpio_irq;                                // GPIO -> MEIP
    wire irq_any = gpio_irq | irq_timer | irq_soft;   // any IRQ wakes the PMU

    pmu u_pmu (
        .clk_in       (clk_in),
        .rst_n        (rst_n),
        .sleep_commit (sleep_commit),
        .irq_pending  (irq_any),
        .clk_gated    (clk_gated)
    );

    //==========================================================================
    // Core <-> memory port nets
    //==========================================================================
    wire [`XLEN-1:0] imem_addr,  imem_rdata;
    wire             imem_stall;
    wire [`XLEN-1:0] dmem_raddr, dmem_rdata, dmem_waddr, dmem_wdata;
    wire             dmem_re;
    wire [3:0]       dmem_we;

    //==========================================================================
    // Core <-> APB bridge master-port nets
    //==========================================================================
    wire             apb_request, bus_read, bus_write;
    wire [3:0]       bus_wstrb;
    wire [`XLEN-1:0] bus_addr, bus_wdata, bus_rdata;
    wire             apb_done, bus_error;

    //==========================================================================
    // APB bus nets (Bridge master <-> GPIO slave)
    //==========================================================================
    wire             psel_gpio, penable, pwrite, pready;
    wire [`XLEN-1:0] paddr, pwdata, prdata;
    wire [3:0]       pstrb;

    //==========================================================================
    // CPU core
    //==========================================================================
    riscv_core_top u_core (
        .clk              (clk_gated),
        .rst_n            (rst_n),
        .irq_external     (gpio_irq),             // GPIO is the sole MEIP source
        .irq_timer        (irq_timer),
        .irq_soft         (irq_soft),
        .sleep_commit     (sleep_commit),
        .imem_addr        (imem_addr),
        .imem_stall       (imem_stall),
        .imem_rdata       (imem_rdata),
        .dmem_raddr       (dmem_raddr),
        .dmem_re          (dmem_re),
        .dmem_rdata       (dmem_rdata),
        .dmem_waddr       (dmem_waddr),
        .dmem_we          (dmem_we),
        .dmem_wdata       (dmem_wdata),
        .apb_request      (apb_request),
        .bus_read         (bus_read),
        .bus_write        (bus_write),
        .bus_wstrb        (bus_wstrb),
        .bus_addr         (bus_addr),
        .bus_wdata        (bus_wdata),
        .bus_rdata        (bus_rdata),
        .apb_done         (apb_done),
        .bus_error        (bus_error),
        .dbg_commit_pc    (dbg_commit_pc),
        .dbg_commit_instr (dbg_commit_instr),
        .dbg_wb_en        (dbg_wb_en),
        .dbg_wb_addr      (dbg_wb_addr),
        .dbg_wb_data      (dbg_wb_data)
    );

    //==========================================================================
    // Instruction memory (IMEM) : 1RW macro - fetch port (clk_gated)
    //==========================================================================
    imem_sram #(
        .P_INIT_FILE (P_INIT_FILE)                // program image
    ) u_imem (
        .clk   (clk_gated),
        .rst_n (rst_n),
        .addr  (imem_addr),
        .stall (imem_stall),
        .rdata (imem_rdata)
    );

    //==========================================================================
    // Data memory (DMEM) : 1RW1R macro - read @EX, write @MEM (clk_gated)
    //   Loads the same image here so literals/pre-init data at non-code
    //   addresses are present; a real build uses a separate data image.
    //==========================================================================
    dmem_sram #(
        .P_INIT_FILE (P_INIT_FILE)
    ) u_dmem (
        .clk   (clk_gated),
        .rst_n (rst_n),
        .raddr (dmem_raddr),
        .re    (dmem_re),
        .rdata (dmem_rdata),
        .waddr (dmem_waddr),
        .we    (dmem_we),
        .wdata (dmem_wdata)
    );

    //==========================================================================
    // APB Bridge (Master) - clk_in domain
    //==========================================================================
    apb_bridge u_apb_bridge (
        .clk_in      (clk_in),
        .rst_n       (rst_n),
        .apb_request (apb_request),
        .bus_read    (bus_read),
        .bus_write   (bus_write),
        .bus_addr    (bus_addr),
        .bus_wdata   (bus_wdata),
        .bus_wstrb   (bus_wstrb),
        .bus_rdata   (bus_rdata),
        .apb_done    (apb_done),
        .bus_error   (bus_error),
        .psel_gpio   (psel_gpio),
        .penable     (penable),
        .pwrite      (pwrite),
        .paddr       (paddr),
        .pwdata      (pwdata),
        .pstrb       (pstrb),
        .prdata      (prdata),
        .pready      (pready),
        .pslverr     (1'b0)                       // GPIO never errors
    );

    //==========================================================================
    // APB GPIO (Slave) - clk_in domain (ungated : senses events, wakes CPU)
    //==========================================================================
    apb_gpio #(
        .P_N_GPIO (P_N_GPIO)
    ) u_apb_gpio (
        .pclk            (clk_in),
        .prst_n          (rst_n),
        .psel_gpio_in    (psel_gpio),
        .penable_in      (penable),
        .pwrite_in       (pwrite),
        .paddr_in        (paddr[15:0]),
        .pwdata_in       (pwdata),
        .pstrb_in        (pstrb),
        .prdata_gpio_out (prdata),
        .pready_gpio_out (pready),
        .gpio_pad_in     (gpio_pad_in),
        .gpio_pad_out    (gpio_pad_out),
        .gpio_pad_oe     (gpio_pad_oe),
        .gpio_irq_out    (gpio_irq)
    );

endmodule
