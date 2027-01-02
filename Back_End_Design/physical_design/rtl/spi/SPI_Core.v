//==============================================================================
// File        : SPI_Core.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : Top-level wrapper for SPI protocol domain integrating
//               input_conditioner, baud_gen, slave_select, shift_reg, and
//               spi_fsm on gated_clk domain
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module SPI_Core (
    // Clock và Reset (miền gated_clk)
    input  wire                        gated_clk,   // Clock đã qua cắt xung từ clk_gating
    input  wire                        rstn_sync,   // Reset bất đồng bộ mức thấp

    // Giao diện với APB_Interface
    input  wire                        SPI_EN,      // Kích hoạt/Vô hiệu hóa toàn bộ SPI_Core
    input  wire                        CPOL,        // Cực tính xung nhịp SCLK khi rảnh
    input  wire                        CPHA,        // Pha lấy mẫu và dịch dữ liệu
    input  wire [4:0]                  DATA_LEN,    // Độ dài khung truyền (mã hóa N-1: 1..32 bit)
    input  wire                        ROLE,        // Vai trò: 1 = Master, 0 = Slave
    input  wire [`BAUD_DIV_WIDTH-1:0]  DIVISOR,     // Hệ số chia tần số Baud (chế độ Master)
    input  wire [1:0]                  CS_SEL,      // Chọn ngoại vi Slave 0 -> 3 (chế độ Master)
    output wire                        SPI_BUSY,    // Cờ báo trạng thái bận trả về APB_Interface
    input  wire [`FIFO_DATA_WIDTH-1:0] tx_data,     // Dữ liệu truyền 32-bit (FWFT) từ TX_fifo
    input  wire                        tx_empty,    // Cờ báo TX_fifo rỗng (Auto-start/Burst)
    output wire                        tx_pop,      // Xung yêu cầu rút dữ liệu từ TX_fifo
    output wire [`FIFO_DATA_WIDTH-1:0] rx_data,     // Dữ liệu nhận 32-bit hoàn chỉnh trả về RX_fifo
    output wire                        rx_push,     // Xung yêu cầu lưu dữ liệu vào RX_fifo

    // Giao diện vật lý SPI Master
    output wire                        SCLK_out,    // Xung nhịp SPI xuất ra ngoại vi (chế độ Master)
    output wire [3:0]                  CS_out,      // Bus chọn chip tích cực mức thấp (4 ngoại vi)
    output wire                        MOSI_out,    // Đường dữ liệu nối tiếp xuất (chế độ Master)
    input  wire                        MISO_in,     // Đường dữ liệu nối tiếp nhận (chế độ Master)

    // Giao diện vật lý SPI Slave
    input  wire                        SCLK_in,     // Xung nhịp SPI nhận từ Master ngoài (chế độ Slave)
    input  wire                        CS_in,       // Chọn chip tích cực mức thấp từ Master ngoài
    input  wire                        MOSI_in,     // Đường dữ liệu nối tiếp nhận (chế độ Slave)
    output wire                        MISO_out     // Đường dữ liệu nối tiếp xuất (chế độ Slave)
);

    //--------------------------------------------------------------------------
    // Dây kết nối nội bộ giữa 5 module con trong SPI_Core
    //--------------------------------------------------------------------------
    // Tín hiệu từ input_conditioner
    wire                       w_cs_in_clean;
    wire                       w_mosi_clean;
    wire                       w_miso_clean;
    wire                       w_sclk_in_rise;
    wire                       w_sclk_in_fall;

    // Tín hiệu giữa baud_gen và spi_fsm
    wire                       w_baud_en;
    wire                       w_sclk_out_lead;
    wire                       w_sclk_out_trail;
    wire [`BAUD_DIV_WIDTH-1:0] w_eff_divisor;

    // Tín hiệu giữa slave_select và spi_fsm
    wire                       w_cs_active;
    wire                       w_slave_active;

    // Tín hiệu điều khiển từ spi_fsm sang shift_reg
    wire                       w_load_en;
    wire                       w_shift_en;
    wire                       w_sample_en;

    //--------------------------------------------------------------------------
    // 1. input_conditioner
    //--------------------------------------------------------------------------
    input_conditioner u_input_conditioner (
        .gated_clk    (gated_clk),
        .rstn_sync    (rstn_sync),
        .CS_in        (CS_in),
        .SCLK_in      (SCLK_in),
        .MOSI_in      (MOSI_in),
        .MISO_in      (MISO_in),
        .cs_in_clean  (w_cs_in_clean),
        .mosi_clean   (w_mosi_clean),
        .miso_clean   (w_miso_clean),
        .sclk_in_rise (w_sclk_in_rise),
        .sclk_in_fall (w_sclk_in_fall)
    );

    //--------------------------------------------------------------------------
    // 2. baud_gen
    //--------------------------------------------------------------------------
    baud_gen u_baud_gen (
        .gated_clk      (gated_clk),
        .rstn_sync      (rstn_sync),
        .SPI_EN         (SPI_EN),
        .DIVISOR        (DIVISOR),
        .CPOL           (CPOL),
        .baud_en        (w_baud_en),
        .SCLK_out       (SCLK_out),
        .sclk_out_lead  (w_sclk_out_lead),
        .sclk_out_trail (w_sclk_out_trail),
        .eff_divisor    (w_eff_divisor)
    );

    //--------------------------------------------------------------------------
    // 3. slave_select
    //--------------------------------------------------------------------------
    slave_select u_slave_select (
        .gated_clk    (gated_clk),
        .rstn_sync    (rstn_sync),
        .SPI_EN       (SPI_EN),
        .ROLE         (ROLE),
        .CS_SEL       (CS_SEL),
        .cs_active    (w_cs_active),
        .cs_in_clean  (w_cs_in_clean),
        .slave_active (w_slave_active),
        .CS_out       (CS_out)
    );

    //--------------------------------------------------------------------------
    // 4. shift_reg
    //--------------------------------------------------------------------------
    shift_reg u_shift_reg (
        .gated_clk  (gated_clk),
        .rstn_sync  (rstn_sync),
        .load_en    (w_load_en),
        .shift_en   (w_shift_en),
        .sample_en  (w_sample_en),
        .SPI_EN     (SPI_EN),
        .ROLE       (ROLE),
        .DATA_LEN   (DATA_LEN),
        .tx_data    (tx_data),
        .rx_data    (rx_data),
        .miso_clean (w_miso_clean),
        .mosi_clean (w_mosi_clean),
        .MOSI_out   (MOSI_out),
        .MISO_out   (MISO_out)
    );

    //--------------------------------------------------------------------------
    // 5. spi_fsm
    //--------------------------------------------------------------------------
    spi_fsm u_spi_fsm (
        .gated_clk      (gated_clk),
        .rstn_sync      (rstn_sync),
        .SPI_EN         (SPI_EN),
        .ROLE           (ROLE),
        .CPOL           (CPOL),
        .CPHA           (CPHA),
        .DATA_LEN       (DATA_LEN),
        .tx_empty       (tx_empty),
        .sclk_out_lead  (w_sclk_out_lead),
        .sclk_out_trail (w_sclk_out_trail),
        .eff_divisor    (w_eff_divisor),
        .slave_active   (w_slave_active),
        .sclk_in_rise   (w_sclk_in_rise),
        .sclk_in_fall   (w_sclk_in_fall),
        .SPI_BUSY       (SPI_BUSY),
        .tx_pop         (tx_pop),
        .rx_push        (rx_push),
        .baud_en        (w_baud_en),
        .cs_active      (w_cs_active),
        .load_en        (w_load_en),
        .shift_en       (w_shift_en),
        .sample_en      (w_sample_en)
    );

endmodule