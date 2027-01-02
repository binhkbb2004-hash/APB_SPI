//==============================================================================
// File        : APB_decoder.v
// Location    : Back_End_Design/physical_design/rtl/apb/
// Project     : APB-SPI Hardware IP
// Description : AMBA 3 APB Address Decoder and Control Logic
//               (Combinational logic, Zero Wait-State architecture;
//                Back-End synthesis & layout RTL for Sky130 9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module APB_decoder (
    // Giao diện AMBA 3 APB Bus
    input  wire        PSEL,           // Tín hiệu chọn ngoại vi (Slave Select)
    input  wire        PENABLE,        // Tín hiệu kích hoạt pha ACCESS
    input  wire        PWRITE,         // Hướng truy cập: 1 = Ghi, 0 = Đọc
    input  wire [31:0] PADDR,          // Bus địa chỉ 32-bit (dùng PADDR[7:0])
    output wire        PREADY,         // Cờ hoàn tất giao dịch (luôn = 1)
    output wire        PSLVERR,        // Cờ báo lỗi truy cập (hợp lệ ở pha ACCESS)
    output wire [31:0] PRDATA,         // Bus dữ liệu đọc 32-bit trả về MCU

    // Giao diện điều khiển nội bộ tới register_bank và các FIFO
    output wire        reg_wr_en,      // Xung cho phép ghi thanh ghi (0x00, 0x04, 0x08)
    input  wire [31:0] reg_rdata,      // Dữ liệu đọc từ register_bank
    output wire        tx_push,        // Xung đẩy dữ liệu vào TX_fifo (ghi 0x0C)
    output wire        rx_pop,         // Xung rút dữ liệu từ RX_fifo (đọc 0x10)
    input  wire [31:0] rx_fifo_rdata   // Dữ liệu tĩnh ở đỉnh RX_fifo
);

    //--------------------------------------------------------------------------
    // Tín hiệu giải mã nội bộ
    //--------------------------------------------------------------------------
    wire [7:0] addr_offset;     // 8 bit địa chỉ bù dùng để giải mã thanh ghi
    wire       access_phase;    // Đánh dấu pha ACCESS (PSEL = 1 và PENABLE = 1)

    wire       sel_ctrl;        // Chọn thanh ghi SPI_CTRL   (0x00)
    wire       sel_status;      // Chọn thanh ghi SPI_STATUS (0x04)
    wire       sel_baud;        // Chọn thanh ghi SPI_BAUD   (0x08)
    wire       sel_txdata;      // Chọn thanh ghi SPI_TXDATA (0x0C)
    wire       sel_rxdata;      // Chọn thanh ghi SPI_RXDATA (0x10)

    wire       sel_reg_bank;    // Nhóm thanh ghi thuộc register_bank (0x00, 0x04, 0x08)
    wire       addr_valid;      // Địa chỉ nằm trong bản đồ thanh ghi hợp lệ
    wire       wr_illegal;      // Lỗi ghi vào thanh ghi chỉ đọc (RO - SPI_RXDATA)
    wire       rd_illegal;      // Lỗi đọc từ thanh ghi chỉ ghi (WO - SPI_TXDATA)

    // Trích xuất 8 bit thấp địa chỉ bù (PADDR[31:8] do bộ giải mã bus hệ thống xử lý)
    assign addr_offset  = PADDR[7:0];
    assign access_phase = PSEL && PENABLE;

    // Giải mã từng địa chỉ trong Register Map
    assign sel_ctrl     = (addr_offset == `ADDR_SPI_CTRL);
    assign sel_status   = (addr_offset == `ADDR_SPI_STATUS);
    assign sel_baud     = (addr_offset == `ADDR_SPI_BAUD);
    assign sel_txdata   = (addr_offset == `ADDR_SPI_TXDATA);
    assign sel_rxdata   = (addr_offset == `ADDR_SPI_RXDATA);

    assign sel_reg_bank = sel_ctrl || sel_status || sel_baud;
    assign addr_valid   = sel_reg_bank || sel_txdata || sel_rxdata;

    //--------------------------------------------------------------------------
    // Phát hiện vi phạm quyền truy cập và báo lỗi giao dịch (PSLVERR)
    //--------------------------------------------------------------------------
    assign wr_illegal = PWRITE && sel_rxdata;     // Cấm ghi vào SPI_RXDATA (RO)
    assign rd_illegal = (!PWRITE) && sel_txdata;  // Cấm đọc từ SPI_TXDATA (WO)

    // Kiến trúc Zero Wait-State: luôn sẵn sàng hoàn tất ngay chu kỳ ACCESS đầu tiên
    assign PREADY  = 1'b1;

    // PSLVERR chỉ tích cực trong pha ACCESS khi sai địa chỉ hoặc vi phạm quyền truy cập
    assign PSLVERR = access_phase && ((!addr_valid) || wr_illegal || rd_illegal);

    //--------------------------------------------------------------------------
    // Sinh xung điều khiển ghi/rút (chỉ tích cực 1 chu kỳ ở pha ACCESS)
    // Khi phát sinh lỗi truy cập, toàn bộ các xung này tự động giữ ở mức 0
    //--------------------------------------------------------------------------
    assign reg_wr_en = access_phase && PWRITE && sel_reg_bank;
    assign tx_push   = access_phase && PWRITE && sel_txdata;
    assign rx_pop    = access_phase && (!PWRITE) && sel_rxdata;

    //--------------------------------------------------------------------------
    // Mạch MUX 2:1 định tuyến dữ liệu đọc PRDATA (ổn định ngay từ pha SETUP)
    // Tự động ép về 0 khi ở pha IDLE, khi ghi hoặc khi xảy ra lỗi đọc
    //--------------------------------------------------------------------------
    assign PRDATA = (PSEL && (!PWRITE) && addr_valid && (!rd_illegal)) ?
                    (sel_rxdata ? rx_fifo_rdata : reg_rdata) :
                    32'h0000_0000;

endmodule