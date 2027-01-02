//==============================================================================
// File        : TX_fifo.v
// Location    : Back_End_Design/physical_design/rtl/apb/
// Project     : APB-SPI Hardware IP
// Description : Synchronous 16x32-bit transmit FIFO buffer with First-Word
//               Fall-Through (FWFT) output and overflow/underflow protection
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module TX_fifo (
    // Xung nhịp và Reset hệ thống (miền PCLK)
    input  wire                        PCLK,      // Xung nhịp hệ thống 50 MHz 
    input  wire                        rstn_sync, // Reset bất đồng bộ mức thấp

    // Giao diện ghi từ APB_decoder và APB Bus
    input  wire                        tx_push,   // Xung đẩy dữ liệu mới (1 chu kỳ ở pha ACCESS)
    input  wire [`FIFO_DATA_WIDTH-1:0] PWDATA,    // Bus dữ liệu ghi 32-bit từ MCU

    // Giao diện đọc và cờ trạng thái tới SPI_Core và register_bank
    input  wire                        tx_pop,    // Xung rút dữ liệu đỉnh FIFO từ SPI_Core
    output wire [`FIFO_DATA_WIDTH-1:0] tx_data,   // Dữ liệu tĩnh 32-bit (FWFT) cấp cho SPI_Core
    output wire                        tx_empty,  // Cờ báo FIFO rỗng (Auto-start & SPI_STATUS[0])
    output wire                        tx_full    // Cờ báo FIFO đầy (SPI_STATUS[1])
);

    //--------------------------------------------------------------------------
    // Hằng số nội bộ đồng bộ độ rộng cho con trỏ 5-bit (4-bit địa chỉ + 1-bit vòng)
    //--------------------------------------------------------------------------
    localparam [`FIFO_PTR_WIDTH-1:0] PTR_ZERO = {`FIFO_PTR_WIDTH{1'b0}};
    localparam [`FIFO_PTR_WIDTH-1:0] PTR_ONE  = {{(`FIFO_PTR_WIDTH-1){1'b0}}, 1'b1};

    //--------------------------------------------------------------------------
    // Mảng bộ nhớ lưu trữ (16x32-bit) và hai con trỏ mở rộng 5-bit
    //--------------------------------------------------------------------------
    reg [`FIFO_DATA_WIDTH-1:0] tx_fifo_mem [0:`FIFO_DEPTH-1];
    reg [`FIFO_PTR_WIDTH-1:0]  wr_ptr;            // Con trỏ ghi: [4] = wrap bit, [3:0] = địa chỉ ô nhớ
    reg [`FIFO_PTR_WIDTH-1:0]  rd_ptr;            // Con trỏ đọc: [4] = wrap bit, [3:0] = địa chỉ ô nhớ

    //--------------------------------------------------------------------------
    // Tín hiệu cho phép ghi/đọc hợp lệ 
    //--------------------------------------------------------------------------
    wire wr_en;
    wire rd_en;

    assign wr_en = tx_push && (!tx_full);         // Khóa ghi khi FIFO đã đầy 16 words
    assign rd_en = tx_pop  && (!tx_empty);        // Khóa rút khi FIFO đang trống

    //--------------------------------------------------------------------------
    // 1. Mảng bộ nhớ tx_fifo_mem
    //--------------------------------------------------------------------------
    always @(posedge PCLK) begin
        if (wr_en) begin
            tx_fifo_mem[wr_ptr[`FIFO_ADDR_WIDTH-1:0]] <= PWDATA;
        end
    end

    //--------------------------------------------------------------------------
    // 2. Cập nhật con trỏ ghi và con trỏ đọc
    //    Hỗ trợ Push và Pop đồng thời: khi tx_full = 1 thì wr_en = 0 (bỏ qua
    //    dữ liệu ghi mới), trong khi rd_en = 1 vẫn tăng rd_ptr (16 -> 15 phần tử)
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
    assign tx_empty = (wr_ptr == rd_ptr);

    // Đầy khi 4 bit địa chỉ trùng nhau nhưng bit wrap khác nhau
    assign tx_full  = (wr_ptr[`FIFO_PTR_WIDTH-1] != rd_ptr[`FIFO_PTR_WIDTH-1]) && (wr_ptr[`FIFO_ADDR_WIDTH-1:0]  == rd_ptr[`FIFO_ADDR_WIDTH-1:0]);

    //--------------------------------------------------------------------------
    // 4. Xuất dữ liệu đỉnh hàng đợi tổ hợp theo cơ chế First-Word Fall-Through
    //    Ép về 32'h0000_0000 khi FIFO trống để che dữ liệu chưa khởi tạo
    //--------------------------------------------------------------------------
    assign tx_data  = tx_empty ? {`FIFO_DATA_WIDTH{1'b0}} : tx_fifo_mem[rd_ptr[`FIFO_ADDR_WIDTH-1:0]];

endmodule