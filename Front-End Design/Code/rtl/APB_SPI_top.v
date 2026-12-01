//==============================================================================
// File        : APB_SPI_top.v
// Location    : Code/rtl/
// Project     : APB-SPI Hardware IP
// Description : Top-level APB-SPI Hardware IP integrating reset_sync,
//               clk_gating, APB_Interface, and SPI_Core
// Version     : 29/11/26
//==============================================================================

`include "apb_spi_defs.vh"

module APB_SPI_top (
    // Giao diện hệ thống (System Interface)
    input  wire        PCLK,        // Xung nhịp hệ thống 50 MHz từ bus APB
    input  wire        PRESETn,     // Reset bất đồng bộ tích cực mức thấp toàn hệ thống

    // Giao diện AMBA 3 APB Bus (kết nối MCU)
    input  wire        PSEL,        // Tín hiệu chọn ngoại vi (Slave Select)
    input  wire        PENABLE,     // Tín hiệu kích hoạt pha ACCESS
    input  wire        PWRITE,      // Hướng truy cập: 1 = Ghi, 0 = Đọc
    input  wire [31:0] PADDR,       // Bus địa chỉ 32-bit
    input  wire [31:0] PWDATA,      // Bus dữ liệu ghi 32-bit
    output wire [31:0] PRDATA,      // Bus dữ liệu đọc 32-bit
    output wire        PREADY,      // Cờ hoàn tất giao dịch (Zero Wait-State = 1)
    output wire        PSLVERR,     // Cờ báo lỗi giao dịch APB (hợp lệ ở pha ACCESS)
    output wire        spi_irq,     // Tín hiệu yêu cầu ngắt tổng hợp gửi về MCU

    // Giao diện vật lý SPI Master
    output wire        SCLK_out,    // Xung nhịp giao tiếp SPI cấp cho ngoại vi Slave
    output wire [3:0]  CS_out,      // Bus chọn chip tích cực mức thấp (tối đa 4 Slave)
    output wire        MOSI_out,    // Đường dữ liệu nối tiếp xuất (Master -> Slave)
    input  wire        MISO_in,     // Đường dữ liệu nối tiếp nhận (Slave -> Master)

    // Giao diện vật lý SPI Slave
    input  wire        SCLK_in,     // Xung nhịp giao tiếp SPI từ Master ngoài
    input  wire        CS_in,       // Tín hiệu chọn chip tích cực mức thấp từ Master ngoài
    input  wire        MOSI_in,     // Đường dữ liệu nối tiếp nhận (Master -> Slave)
    output wire        MISO_out     // Đường dữ liệu nối tiếp xuất (Slave -> Master)
);

    //--------------------------------------------------------------------------
    // Dây kết nối nội bộ giữa các khối hạ tầng, APB_Interface và SPI_Core
    //--------------------------------------------------------------------------
    wire                        w_rstn_sync;    // Tín hiệu reset đã đồng bộ hóa mức lên
    wire                        w_clk_gate_en;  // Tín hiệu điều khiển cắt xung nhịp SPI_Core
    wire                        w_gated_clk;    // Xung nhịp đã qua ICG cấp cho SPI_Core

    // Đường cấu hình tĩnh từ APB_Interface sang SPI_Core
    wire                        w_spi_en;
    wire                        w_cpol;
    wire                        w_cpha;
    wire [4:0]                  w_data_len;
    wire                        w_role;
    wire [`BAUD_DIV_WIDTH-1:0]  w_divisor;
    wire [1:0]                  w_cs_sel;

    // Đường trạng thái và bắt tay FIFO giữa APB_Interface và SPI_Core
    wire                        w_spi_busy;
    wire [`FIFO_DATA_WIDTH-1:0] w_tx_data;
    wire                        w_tx_empty;
    wire                        w_tx_pop;
    wire [`FIFO_DATA_WIDTH-1:0] w_rx_data;
    wire                        w_rx_push;

    //--------------------------------------------------------------------------
    // 1. Khối đồng bộ Reset (Async Assert, Sync De-assert 2 chu kỳ PCLK)
    //--------------------------------------------------------------------------
    reset_sync u_reset_sync (
        .PCLK      (PCLK),
        .PRESETn   (PRESETn),
        .rstn_sync (w_rstn_sync)
    );

    //--------------------------------------------------------------------------
    // 2. Khối cắt xung nhịp chống glitch (Integrated Clock Gating - ICG)
    //--------------------------------------------------------------------------
    clk_gating u_clk_gating (
        .PCLK        (PCLK),
        .CLK_GATE_EN (w_clk_gate_en),
        .gated_clk   (w_gated_clk)
    );

    //--------------------------------------------------------------------------
    // 3. Miền giao tiếp AMBA 3 APB (APB_decoder, register_bank, TX/RX FIFO)
    //--------------------------------------------------------------------------
    APB_Interface u_apb_interface (
        .PCLK        (PCLK),
        .rstn_sync   (w_rstn_sync),
        .PSEL        (PSEL),
        .PENABLE     (PENABLE),
        .PWRITE      (PWRITE),
        .PADDR       (PADDR),
        .PWDATA      (PWDATA),
        .PRDATA      (PRDATA),
        .PREADY      (PREADY),
        .PSLVERR     (PSLVERR),
        .spi_irq     (spi_irq),
        .CLK_GATE_EN (w_clk_gate_en),
        .SPI_EN      (w_spi_en),
        .CPOL        (w_cpol),
        .CPHA        (w_cpha),
        .DATA_LEN    (w_data_len),
        .ROLE        (w_role),
        .DIVISOR     (w_divisor),
        .CS_SEL      (w_cs_sel),
        .SPI_BUSY    (w_spi_busy),
        .tx_data     (w_tx_data),
        .tx_empty    (w_tx_empty),
        .tx_pop      (w_tx_pop),
        .rx_data     (w_rx_data),
        .rx_push     (w_rx_push)
    );

    //--------------------------------------------------------------------------
    // 4. Miền lõi xử lý giao thức SPI Master/Slave (chạy trên gated_clk)
    //--------------------------------------------------------------------------
    SPI_Core u_spi_core (
        .gated_clk (w_gated_clk),
        .rstn_sync (w_rstn_sync),
        .SPI_EN    (w_spi_en),
        .CPOL      (w_cpol),
        .CPHA      (w_cpha),
        .DATA_LEN  (w_data_len),
        .ROLE      (w_role),
        .DIVISOR   (w_divisor),
        .CS_SEL    (w_cs_sel),
        .SPI_BUSY  (w_spi_busy),
        .tx_data   (w_tx_data),
        .tx_empty  (w_tx_empty),
        .tx_pop    (w_tx_pop),
        .rx_data   (w_rx_data),
        .rx_push   (w_rx_push),
        .SCLK_out  (SCLK_out),
        .CS_out    (CS_out),
        .MOSI_out  (MOSI_out),
        .MISO_in   (MISO_in),
        .SCLK_in   (SCLK_in),
        .CS_in     (CS_in),
        .MOSI_in   (MOSI_in),
        .MISO_out  (MISO_out)
    );

endmodule