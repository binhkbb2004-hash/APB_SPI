//==============================================================================
// File        : shift_reg.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : 32-bit MSB-first SPI transmit/receive shift register with
//               DATA_LEN barrel shifter alignment, synchronous RX clear on
//               frame load, and SPI_EN/ROLE gated serial outputs
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

module shift_reg (
    // Clock và Reset 
    input  wire        gated_clk,   // Clock 50 MHz từ clk_gating
    input  wire        rstn_sync,   // Reset bất đồng bộ mức thấp

    // Các xung điều khiển từ spi_fsm
    input  wire        load_en,     // Xung nạp tx_data đã căn chỉnh và xóa shift_rx
    input  wire        shift_en,    // Xung dịch trái shift_tx 1 bit
    input  wire        sample_en,   // Xung lấy mẫu serial_in vào LSB của shift_rx

    // Tín hiệu cấu hình từ APB_Interface
    input  wire        SPI_EN,      // Kích hoạt lõi SPI (khóa MOSI_out/MISO_out khi = 0)
    input  wire        ROLE,        // Vai trò: 1 = Master, 0 = Slave (SPI_CTRL[3])
    input  wire [4:0]  DATA_LEN,    // Độ dài khung N-1: 5'd0 (1-bit) -> 5'd31 (32-bit)

    // Dữ liệu truyền/nhận với TX_fifo và RX_fifo
    input  wire [31:0] tx_data,     // Dữ liệu truyền 32-bit từ TX_fifo
    output wire [31:0] rx_data,     // Dữ liệu nhận 32-bit gửi về RX_fifo

    // Các tín hiệu dữ liệu truyền/nhận của SPI Master/Slave 
    input  wire        miso_clean,  // MISO (chế độ Master) từ input_conditioner
    input  wire        mosi_clean,  // MOSI đã lọc nhiễu (chế độ Slave) từ input_conditioner
    output wire        MOSI_out,    // Đường xuất nối tiếp Master (ghim 0 khi Slave/tắt IP)
    output wire        MISO_out     // Đường xuất nối tiếp Slave (ghim 0 khi Master/tắt IP)
);

    //--------------------------------------------------------------------------
    // Thanh ghi dịch truyền/nhận 32-bit và tín hiệu tổ hợp nội bộ
    //--------------------------------------------------------------------------
    reg  [31:0] shift_tx;           // Thanh ghi dịch truyền (MSB nằm tại bit [31])
    reg  [31:0] shift_rx;           // Thanh ghi dịch nhận

    wire [4:0]  shift_amt;          // Độ dịch trái căn chỉnh MSB = 31 - DATA_LEN
    wire [31:0] tx_aligned;         // output barrel shifter cấp vào shift_tx khi load
    wire        serial_in;          // Bit dữ liệu nhận vào shift_rx

    //--------------------------------------------------------------------------
    // 1. Nhánh TX: Barrel shifter căn chỉnh MSB về bit [31] & Thanh ghi shift_tx
    //    - Dịch trái 1 bit mỗi xung shift_en, chèn 0 vào LSB
    //--------------------------------------------------------------------------
    assign shift_amt  = 5'd31 - DATA_LEN;
    assign tx_aligned = tx_data << shift_amt;

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            shift_tx <= 32'h0000_0000;
        end else if (load_en) begin
            shift_tx <= tx_aligned;
        end else if (shift_en) begin
            shift_tx <= {shift_tx[30:0], 1'b0};
        end
    end

    //--------------------------------------------------------------------------
    // 2. Nhánh RX: Chọn nguồn serial_in theo ROLE & Thanh ghi shift_rx
    //    - Xóa đồng bộ shift_rx đầu mỗi khung khi load_en = 1 để các bit cao
    //      [31:DATA_LEN+1] luôn bằng 0 ở mọi khung truyền liên tiếp
    //--------------------------------------------------------------------------
    assign serial_in = ROLE ? miso_clean : mosi_clean;

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            shift_rx <= 32'h0000_0000;
        end else if (load_en && sample_en) begin
            shift_rx <= {31'd0, serial_in};
        end else if (load_en) begin
            shift_rx <= 32'h0000_0000;
        end else if (sample_en) begin
            shift_rx <= {shift_rx[30:0], serial_in};
        end
    end

    //--------------------------------------------------------------------------
    // 3. MOSI và MOSI được DeMUX khóa bởi SPI_EN và bus nhận rx_data
    //--------------------------------------------------------------------------
    assign MOSI_out = (SPI_EN && ROLE)    ? shift_tx[31] : 1'b0;
    assign MISO_out = (SPI_EN && (!ROLE)) ? shift_tx[31] : 1'b0;
    assign rx_data  = shift_rx;

endmodule