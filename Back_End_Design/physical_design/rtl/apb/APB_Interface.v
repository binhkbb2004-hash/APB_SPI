//==============================================================================
// File        : APB_Interface.v
// Location    : Back_End_Design/physical_design/rtl/apb/
// Project     : APB-SPI Hardware IP
// Description : Top-level wrapper for APB domain integrating APB_decoder,
//               register_bank, TX_fifo, and RX_fifo on PCLK domain
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module APB_Interface (
    // Xung nhịp và Reset hệ thống (miền PCLK)
    input  wire                        PCLK,        // Xung nhịp hệ thống 50 MHz 
    input  wire                        rstn_sync,   // Reset bất đồng bộ mức thấp 
    // Giao diện AMBA 3 APB Bus (kết nối MCU)
    input  wire                        PSEL,        // Tín hiệu chọn ngoại vi (Slave Select)
    input  wire                        PENABLE,     // Tín hiệu kích hoạt pha ACCESS
    input  wire                        PWRITE,      // Hướng truy cập: 1 = Ghi, 0 = Đọc
    input  wire [31:0]                 PADDR,       // Bus địa chỉ 32-bit từ APB Master
    input  wire [31:0]                 PWDATA,      // Bus dữ liệu ghi 32-bit từ APB Master
    output wire [31:0]                 PRDATA,      // Bus dữ liệu đọc 32-bit trả về APB Master
    output wire                        PREADY,      // Cờ hoàn tất giao dịch
    output wire                        PSLVERR,     // Cờ báo lỗi giao dịch APB (hợp lệ ở pha ACCESS)
    output wire                        spi_irq,     // Tín hiệu ngắt tổng hợp (level-sensitive)

    // Tín hiệu điều khiển Clock Gating
    output wire                        CLK_GATE_EN, // Cho phép cấp xung nhịp gửi sang module clk_gating

    // Giao diện cấu hình và bắt tay dữ liệu với SPI_Core
    output wire                        SPI_EN,      // Kích hoạt/Vô hiệu hóa SPI_Core
    output wire                        CPOL,        // Cực tính xung nhịp SCLK khi rảnh
    output wire                        CPHA,        // Pha lấy mẫu và dịch dữ liệu
    output wire [4:0]                  DATA_LEN,    // Độ dài 1 word khung truyền 
    output wire                        ROLE,        // Vai trò hoạt động: 1 = Master, 0 = Slave
    output wire [15:0]                 DIVISOR,     // Hệ số chia tần số Baud (chế độ Master)
    output wire [1:0]                  CS_SEL,      // Chọn ngoại vi Slave (chế độ Master)
    input  wire                        SPI_BUSY,    // Cờ báo trạng thái bận từ SPI_Core
    output wire [`FIFO_DATA_WIDTH-1:0] tx_data,     // Dữ liệu truyền 32-bit từ TX_fifo cấp cho SPI_Core
    output wire                        tx_empty,    // Cờ báo TX_fifo rỗng (Auto-start cho SPI_Core)
    input  wire                        tx_pop,      // Xung rút dữ liệu truyền từ SPI_Core
    input  wire [`FIFO_DATA_WIDTH-1:0] rx_data,     // Dữ liệu nhận 32-bit hoàn chỉnh từ SPI_Core
    input  wire                        rx_push      // Xung yêu cầu lưu dữ liệu nhận từ SPI_Core
);

    //--------------------------------------------------------------------------
    // Dây kết nối nội bộ giữa 4 module con trong miền APB
    //--------------------------------------------------------------------------
    wire                        w_reg_wr_en;      // Xung cho phép ghi từ APB_decoder -> register_bank
    wire [31:0]                 w_reg_rdata;      // Dữ liệu đọc từ register_bank -> APB_decoder
    wire                        w_tx_push;        // Xung đẩy TX từ APB_decoder -> TX_fifo
    wire                        w_rx_pop;         // Xung rút RX từ APB_decoder -> RX_fifo
    wire [`FIFO_DATA_WIDTH-1:0] w_rx_fifo_rdata;  // Dữ liệu đọc từ RX_fifo -> APB_decoder

    wire                        w_tx_full;        // Cờ đầy từ TX_fifo -> register_bank
    wire                        w_tx_empty;   // Cờ rỗng từ TX_fifo -> register_bank & ngõ ra tx_empty
    wire                        w_rx_full;        // Cờ đầy từ RX_fifo -> register_bank
    wire                        w_rx_empty;       // Cờ rỗng từ RX_fifo -> register_bank

    // Xuất cờ tx_empty ra giao diện ngoài để kết nối sang SPI_Core
    assign tx_empty = w_tx_empty;

    //--------------------------------------------------------------------------
    // 1. Khối giải mã địa chỉ và điều khiển giao thức APB (thuần tổ hợp)
    //--------------------------------------------------------------------------
    APB_decoder u_apb_decoder (
        .PSEL          (PSEL),
        .PENABLE       (PENABLE),
        .PWRITE        (PWRITE),
        .PADDR         (PADDR),
        .PREADY        (PREADY),
        .PSLVERR       (PSLVERR),
        .PRDATA        (PRDATA),
        .reg_wr_en     (w_reg_wr_en),
        .reg_rdata     (w_reg_rdata),
        .tx_push       (w_tx_push),
        .rx_pop        (w_rx_pop),
        .rx_fifo_rdata (w_rx_fifo_rdata)
    );

    //--------------------------------------------------------------------------
    // 2. Khối tập thanh ghi cấu hình, trạng thái và tổng hợp ngắt
    //--------------------------------------------------------------------------
    register_bank u_register_bank (
        .PCLK          (PCLK),
        .rstn_sync     (rstn_sync),
        .reg_wr_en     (w_reg_wr_en),
        .PADDR         (PADDR),
        .PWDATA        (PWDATA),
        .reg_rdata     (w_reg_rdata),
        .SPI_BUSY      (SPI_BUSY),
        .tx_full       (w_tx_full),
        .tx_empty      (w_tx_empty),
        .rx_push       (rx_push),
        .rx_full       (w_rx_full),
        .rx_empty      (w_rx_empty),
        .spi_irq       (spi_irq),
        .CLK_GATE_EN   (CLK_GATE_EN),
        .DATA_LEN      (DATA_LEN),
        .DIVISOR       (DIVISOR),
        .SPI_EN        (SPI_EN),
        .CPOL          (CPOL),
        .CPHA          (CPHA),
        .CS_SEL        (CS_SEL),
        .ROLE          (ROLE)
    );

    //--------------------------------------------------------------------------
    // 3. Khối FIFO đệm dữ liệu truyền đồng bộ 16x32-bit (TX Path)
    //--------------------------------------------------------------------------
    TX_fifo u_tx_fifo (
        .PCLK          (PCLK),
        .rstn_sync     (rstn_sync),
        .tx_push       (w_tx_push),
        .PWDATA        (PWDATA),
        .tx_pop        (tx_pop),
        .tx_data       (tx_data),
        .tx_empty      (w_tx_empty),
        .tx_full       (w_tx_full)
    );

    //--------------------------------------------------------------------------
    // 4. Khối FIFO đệm dữ liệu nhận đồng bộ 16x32-bit (RX Path)
    //--------------------------------------------------------------------------
    RX_fifo u_rx_fifo (
        .PCLK          (PCLK),
        .rstn_sync     (rstn_sync),
        .rx_pop        (w_rx_pop),
        .rx_fifo_rdata (w_rx_fifo_rdata),
        .rx_push       (rx_push),
        .rx_data       (rx_data),
        .rx_empty      (w_rx_empty),
        .rx_full       (w_rx_full)
    );

endmodule