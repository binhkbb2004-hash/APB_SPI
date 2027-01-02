//==============================================================================
// File        : riscv_spi_soc_top.v
// Location    : Front_End_Design/integration/soc_spi/rtl/
// Project     : APB-SPI Hardware IP - RISC-V MCU SoC Integration
// Description : Extended RISC-V RV32I_Zicsr_Zmmul SoC integrating APB_SPI_top
//               as AMBA 3 APB Slave #1 alongside the original APB GPIO (Slave #0)
//               without modifying either rtl_mcu/ or Code/rtl/.
//
// APB MMIO Address Map (0x4000_0000 - 0x40FF_FFFF, decoded by paddr[15:12]):
//   - 0x4000_0000 - 0x4000_0FFF : Slave 0 - apb_gpio    (GPIO DIR/OUT/IN/IRQ)
//   - 0x4000_1000 - 0x4000_1FFF : Slave 1 - APB_SPI_top (SPI_CTRL..SPI_RXDATA)
//       * 0x4000_1000 : SPI_CTRL   (R/W)
//       * 0x4000_1004 : SPI_STATUS (R/W1C)
//       * 0x4000_1008 : SPI_BAUD   (R/W)
//       * 0x4000_100C : SPI_TXDATA (WO)
//       * 0x4000_1010 : SPI_RXDATA (RO)
//
// Interrupt Integration:
//   - ext_irq = gpio_irq | spi_irq -> feeds both u_core.irq_external (MEIP)
//     and u_pmu.irq_pending (wakes CPU from WFI low-power sleep).
//==============================================================================
`include "riscv_defs.vh"

module riscv_spi_soc_top #(
    parameter P_N_GPIO    = 16,
    parameter P_INIT_FILE = "memfile.hex"
) (
    // Clock và Reset hệ thống (50 MHz)
    input  wire                   clk_in,
    input  wire                   rst_n,

    // Nguồn ngắt ngoài bổ sung (Timer / Software)
    input  wire                   irq_timer,
    input  wire                   irq_soft,

    // Giao diện vật lý GPIO (16-bit)
    input  wire [P_N_GPIO-1:0]    gpio_pad_in,
    output wire [P_N_GPIO-1:0]    gpio_pad_out,
    output wire [P_N_GPIO-1:0]    gpio_pad_oe,

    // Giao diện vật lý SPI Master (từ APB_SPI_top)
    output wire                   spi_sclk_out,
    output wire [3:0]             spi_cs_out,
    output wire                   spi_mosi_out,
    input  wire                   spi_miso_in,

    // Giao diện vật lý SPI Slave (của APB_SPI_top)
    input  wire                   spi_sclk_in,
    input  wire                   spi_cs_in,
    input  wire                   spi_mosi_in,
    output wire                   spi_miso_out,

    // Tín hiệu quan sát ngắt SPI & trạng thái ngủ PMU phục vụ kiểm thử
    output wire                   spi_irq_obs,
    output wire                   clk_gated_obs,

    // Tín hiệu quan sát commit/retire từ lõi RISC-V
    output wire [`XLEN-1:0]       dbg_commit_pc,
    output wire [`XLEN-1:0]       dbg_commit_instr,
    output wire                   dbg_wb_en,
    output wire [`REG_ADDR_W-1:0] dbg_wb_addr,
    output wire [`XLEN-1:0]       dbg_wb_data
);

    //==========================================================================
    // 1. Khối PMU cấp xung nhịp có cổng (clk_gated) cho lõi CPU và SRAM
    //    Ngắt ngoài MEIP gộp cả gpio_irq và spi_irq để có thể đánh thức WFI
    //==========================================================================
    wire clk_gated;
    wire sleep_commit;
    wire gpio_irq;
    wire spi_irq;
    wire ext_irq = gpio_irq | spi_irq;
    wire irq_any = ext_irq  | irq_timer | irq_soft;

    assign spi_irq_obs   = spi_irq;
    assign clk_gated_obs = clk_gated;

    pmu u_pmu (
        .clk_in       (clk_in),
        .rst_n        (rst_n),
        .sleep_commit (sleep_commit),
        .irq_pending  (irq_any),
        .clk_gated    (clk_gated)
    );

    //==========================================================================
    // 2. Đường nối bộ nhớ IMEM / DMEM và Simple Bus của lõi RISC-V
    //==========================================================================
    wire [`XLEN-1:0] imem_addr,  imem_rdata;
    wire             imem_stall;
    wire [`XLEN-1:0] dmem_raddr, dmem_rdata, dmem_waddr, dmem_wdata;
    wire             dmem_re;
    wire [3:0]       dmem_we;

    wire             apb_request, bus_read, bus_write;
    wire [3:0]       bus_wstrb;
    wire [`XLEN-1:0] bus_addr, bus_wdata, bus_rdata;
    wire             apb_done, bus_error;

    //==========================================================================
    // 3. Lõi vi xử lý RISC-V RV32I_Zicsr_Zmmul (4-stage pipeline)
    //==========================================================================
    riscv_core_top u_core (
        .clk              (clk_gated),
        .rst_n            (rst_n),
        .irq_external     (ext_irq),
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
    // 4. Bộ nhớ lệnh IMEM (8 KB) và bộ nhớ dữ liệu DMEM (8 KB)
    //==========================================================================
    imem_sram #(
        .P_INIT_FILE (P_INIT_FILE)
    ) u_imem (
        .clk   (clk_gated),
        .rst_n (rst_n),
        .addr  (imem_addr),
        .stall (imem_stall),
        .rdata (imem_rdata)
    );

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
    // 5. Cầu nối AMBA 3 APB Bridge (Master) & Bộ giải mã 2 Slave (GPIO + SPI)
    //==========================================================================
    wire             psel_apb, penable, pwrite;
    wire [`XLEN-1:0] paddr, pwdata;
    wire [3:0]       pstrb;

    wire [`XLEN-1:0] prdata_gpio, prdata_spi;
    wire             pready_gpio, pready_spi;
    wire             pslverr_spi;

    // Giải mã 2 vùng địa chỉ 4 KB bằng paddr[15:12]
    wire psel_gpio_s = psel_apb & (paddr[15:12] == 4'h0); // 0x4000_0000 - 0x4000_0FFF
    wire psel_spi_s  = psel_apb & (paddr[15:12] == 4'h1); // 0x4000_1000 - 0x4000_1FFF

    // Bộ MUX dữ liệu đọc, tín hiệu sẵn sàng và báo lỗi quay về APB Bridge
    wire [`XLEN-1:0] prdata_mux  = psel_spi_s  ? prdata_spi  :
                                   psel_gpio_s ? prdata_gpio : 32'h0000_0000;
    wire             pready_mux  = psel_spi_s  ? pready_spi  :
                                   psel_gpio_s ? pready_gpio : 1'b1;
    wire             pslverr_mux = psel_spi_s  ? pslverr_spi : 1'b0;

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
        .psel_gpio   (psel_apb),
        .penable     (penable),
        .pwrite      (pwrite),
        .paddr       (paddr),
        .pwdata      (pwdata),
        .pstrb       (pstrb),
        .prdata      (prdata_mux),
        .pready      (pready_mux),
        .pslverr     (pslverr_mux)
    );

    //==========================================================================
    // 6. APB Slave 0: Ngoại vi GPIO (0x4000_0000)
    //==========================================================================
    apb_gpio #(
        .P_N_GPIO (P_N_GPIO)
    ) u_apb_gpio (
        .pclk            (clk_in),
        .prst_n          (rst_n),
        .psel_gpio_in    (psel_gpio_s),
        .penable_in      (penable),
        .pwrite_in       (pwrite),
        .paddr_in        (paddr[15:0]),
        .pwdata_in       (pwdata),
        .pstrb_in        (pstrb),
        .prdata_gpio_out (prdata_gpio),
        .pready_gpio_out (pready_gpio),
        .gpio_pad_in     (gpio_pad_in),
        .gpio_pad_out    (gpio_pad_out),
        .gpio_pad_oe     (gpio_pad_oe),
        .gpio_irq_out    (gpio_irq)
    );

    //==========================================================================
    // 7. APB Slave 1: Khối IP ngoại vi APB_SPI_top (0x4000_1000)
    //==========================================================================
    APB_SPI_top u_apb_spi (
        .PCLK     (clk_in),
        .PRESETn  (rst_n),
        .PSEL     (psel_spi_s),
        .PENABLE  (penable),
        .PWRITE   (pwrite),
        .PADDR    (paddr),
        .PWDATA   (pwdata),
        .PRDATA   (prdata_spi),
        .PREADY   (pready_spi),
        .PSLVERR  (pslverr_spi),
        .spi_irq  (spi_irq),
        .SCLK_out (spi_sclk_out),
        .CS_out   (spi_cs_out),
        .MOSI_out (spi_mosi_out),
        .MISO_in  (spi_miso_in),
        .SCLK_in  (spi_sclk_in),
        .CS_in    (spi_cs_in),
        .MOSI_in  (spi_mosi_in),
        .MISO_out (spi_miso_out)
    );

endmodule
