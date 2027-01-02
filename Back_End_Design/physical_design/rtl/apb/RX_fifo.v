//==============================================================================
// File        : RX_fifo.v
// Location    : Back_End_Design/physical_design/rtl/apb/
// Project     : APB-SPI Hardware IP
// Description : Synchronous 16x32-bit receive FIFO buffer with First-Word
//               Fall-Through (FWFT) output and overflow/underflow protection
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module RX_fifo (
    // Xung nhịp và Reset hệ thống (miền PCLK)
    input  wire                        PCLK,           // Xung nhịp hệ thống 50 MHz 
    input  wire                        rstn_sync,      // Reset bất đồng bộ mức thấp

    // Giao diện đọc trả về APB_decoder
    input  wire                        rx_pop,         // Xung rút dữ liệu đỉnh hàng đợi (pha ACCESS đọc 0x10)
    output wire [`FIFO_DATA_WIDTH-1:0] rx_fifo_rdata,  // Dữ liệu tĩnh 32-bit (FWFT) cấp cho APB_decoder

    // Giao diện ghi từ SPI_Core và cờ trạng thái tới register_bank
    input  wire                        rx_push,        // Xung đẩy từ dữ liệu nhận hoàn chỉnh từ SPI_Core
    input  wire [`FIFO_DATA_WIDTH-1:0] rx_data,        // Bus dữ liệu nhận 32-bit từ SPI_Core
    output wire                        rx_empty,       // Cờ báo hàng đợi rỗng (SPI_STATUS[2] & ngắt RX)
    output wire                        rx_full         // Cờ báo hàng đợi đầy 16 words (SPI_STATUS[3] & RX_OVERRUN)
);

    //--------------------------------------------------------------------------
    // Hằng số nội bộ đồng bộ độ rộng cho con trỏ 5-bit (4-bit địa chỉ + 1-bit wrap)
    //--------------------------------------------------------------------------
    localparam [`FIFO_PTR_WIDTH-1:0] PTR_ZERO = {`FIFO_PTR_WIDTH{1'b0}};
    localparam [`FIFO_PTR_WIDTH-1:0] PTR_ONE  = {{(`FIFO_PTR_WIDTH-1){1'b0}}, 1'b1};

    //--------------------------------------------------------------------------
    // Mảng bộ nhớ lưu trữ (16x32-bit) và hai con trỏ mở rộng 5-bit
    //--------------------------------------------------------------------------
    reg [`FIFO_DATA_WIDTH-1:0] rx_fifo_mem [0:`FIFO_DEPTH-1];
    reg [`FIFO_PTR_WIDTH-1:0]  wr_ptr;                 // Con trỏ ghi: [4] = wrap bit, [3:0] = địa chỉ ô nhớ
    reg [`FIFO_PTR_WIDTH-1:0]  rd_ptr;                 // Con trỏ đọc: [4] = wrap bit, [3:0] = địa chỉ ô nhớ

    //--------------------------------------------------------------------------
    // Tín hiệu cho phép ghi/đọc hợp lệ 
    //--------------------------------------------------------------------------
    wire wr_en;
    wire rd_en;

    assign wr_en = rx_push && (!rx_full);              // Khóa ghi khi đầy để bảo toàn 16 words cũ
    assign rd_en = rx_pop  && (!rx_empty);             // Khóa rút khi trống để tránh underflow

    //--------------------------------------------------------------------------
    // 1. Mảng bộ nhớ rx_fifo_mem 
    //--------------------------------------------------------------------------
    always @(posedge PCLK) begin
        if (wr_en) begin
            rx_fifo_mem[wr_ptr[`FIFO_ADDR_WIDTH-1:0]] <= rx_data;
        end
    end

    //--------------------------------------------------------------------------
    // 2. Cập nhật con trỏ ghi và con trỏ đọc
    //    Khi đầy (rx_full = 1) mà rx_push và rx_pop cùng bằng 1: wr_en = 0
    //    (bỏ qua rx_data mới, register_bank bật RX_OVERRUN = 1), trong khi
    //    rd_en = 1 vẫn tăng rd_ptr cho phép MCU đọc 1 word (16 -> 15 phần tử)
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            wr_ptr <= PTR_ZERO;
            rd_ptr <= PTR_ZERO;
        end else begin
            if (wr_en) begin
                wr_ptr <= wr_ptr + PTR_ONE;
            end
            if (rd_en) begin
                rd_ptr <= rd_ptr + PTR_ONE;
            end
        end
    end

    //--------------------------------------------------------------------------
    // 3. Tạo cờ trạng thái tổ hợp (so sánh cả 5 bit con trỏ)
    //--------------------------------------------------------------------------
    // Rỗng khi 5 bit của hai con trỏ hoàn toàn bằng nhau
    assign rx_empty = (wr_ptr == rd_ptr);

    // Đầy khi 4 bit địa chỉ trùng nhau nhưng bit wrap khác nhau
    assign rx_full  = (wr_ptr[`FIFO_PTR_WIDTH-1] != rd_ptr[`FIFO_PTR_WIDTH-1]) && (wr_ptr[`FIFO_ADDR_WIDTH-1:0] == rd_ptr[`FIFO_ADDR_WIDTH-1:0]);

    //--------------------------------------------------------------------------
    // 4. Xuất dữ liệu đỉnh hàng đợi tổ hợp theo cơ chế First-Word Fall-Through
    //    Ổn định trên PRDATA ngay từ pha SETUP; ép về 32'h0000_0000 khi rỗng
    //--------------------------------------------------------------------------
    assign rx_fifo_rdata = rx_empty ? {`FIFO_DATA_WIDTH{1'b0}} : rx_fifo_mem[rd_ptr[`FIFO_ADDR_WIDTH-1:0]];

endmodule