//==============================================================================
// File        : register_bank.v
// Location    : Back_End_Design/physical_design/rtl/apb/
// Project     : APB-SPI Hardware IP
// Description : Configuration registers (SPI_CTRL, SPI_BAUD), status register
//               (SPI_STATUS with RX_OVERRUN W1C error flag), and interrupt logic
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module register_bank (
    // Xung nhịp và Reset hệ thống (miền PCLK)
    input  wire        PCLK,           // Xung nhịp hệ thống 50 MHz 
    input  wire        rstn_sync,      // Reset bất đồng bộ mức thấp

    // Giao diện đọc/ghi thanh ghi với APB_decoder và APB Bus
    input  wire        reg_wr_en,      // Xung cho phép ghi thanh ghi ở pha ACCESS
    input  wire [31:0] PADDR,          // Bus địa chỉ 32-bit (dùng PADDR[7:0])
    input  wire [31:0] PWDATA,         // Bus dữ liệu ghi 32-bit từ MCU
    output reg  [31:0] reg_rdata,      // Bus dữ liệu đọc tổ hợp trả về APB_decoder

    // Ngõ vào trạng thái từ SPI_Core và hai bộ đệm FIFO
    input  wire        SPI_BUSY,       // Cờ báo bận từ SPI_Core (SPI_STATUS[4])
    input  wire        rx_full,        // Cờ đầy từ RX_fifo      (SPI_STATUS[3])
    input  wire        rx_empty,       // Cờ rỗng từ RX_fifo     (SPI_STATUS[2])
    input  wire        tx_full,        // Cờ đầy từ TX_fifo      (SPI_STATUS[1])
    input  wire        tx_empty,       // Cờ rỗng từ TX_fifo     (SPI_STATUS[0])
    input  wire        rx_push,        // Xung đẩy nhận từ SPI_Core (phát hiện tràn)

    // Tín hiệu ngắt tổng hợp gửi về MCU
    output wire        spi_irq,        // Ngắt mức cao (level-sensitive)

    // Các tín hiệu cấu hình tĩnh cấp sang clk_gating và SPI_Core
    output wire [4:0]  DATA_LEN,       // Độ dài khung N-1: 1..32 bit         (SPI_CTRL[13:9])
    output wire        CLK_GATE_EN,    // Cho phép cấp xung nhịp vào SPI_Core (SPI_CTRL[6])
    output wire        CPHA,           // Pha lấy mẫu và dịch dữ liệu         (SPI_CTRL[5])
    output wire        CPOL,           // Cực tính xung nhịp SCLK khi rảnh    (SPI_CTRL[4])
    output wire        ROLE,           // Vai trò: 1 = Master, 0 = Slave      (SPI_CTRL[3])
    output wire [1:0]  CS_SEL,         // Chọn Slave 0..3 ở chế độ Master     (SPI_CTRL[2:1])
    output wire        SPI_EN,         // Kích hoạt/Vô hiệu hóa lõi SPI       (SPI_CTRL[0])

    output wire [15:0] DIVISOR         // Hệ số chia tần số Baud              (SPI_BAUD[15:0])
);

    //--------------------------------------------------------------------------
    // Các thanh ghi nội bộ
    //--------------------------------------------------------------------------
    // Các trường R/W của thanh ghi SPI_CTRL (Offset: 0x00)
    reg [4:0]  data_len_reg;
    reg        tx_int_en_reg;
    reg        rx_int_en_reg;
    reg        clk_gate_en_reg;
    reg        cpha_reg;
    reg        cpol_reg;
    reg        role_reg;
    reg [1:0]  cs_sel_reg;
    reg        spi_en_reg;

    reg        spi_en_d1;

    // Cờ lỗi tràn bộ đệm nhận R/W1C của thanh ghi SPI_STATUS (Offset: 0x04)
    reg        rx_overrun_reg;

    // Trường hệ số chia R/W của thanh ghi SPI_BAUD (Offset: 0x08)
    reg [15:0] divisor_reg;

    //--------------------------------------------------------------------------
    // Tín hiệu giải mã địa chỉ ghi và các nguồn ngắt nội bộ
    //--------------------------------------------------------------------------
    wire [7:0] addr_offset;
    wire       wr_ctrl;
    wire       wr_status;
    wire       wr_baud;

    wire       irq_tx_empty;
    wire       irq_rx_ready;
    wire       irq_rx_ovr;

    // Chỉ sử dụng 8 bit thấp PADDR[7:0] làm địa chỉ bù cục bộ
    assign addr_offset = PADDR[7:0];
    assign wr_ctrl     = reg_wr_en && (addr_offset == `ADDR_SPI_CTRL);
    assign wr_status   = reg_wr_en && (addr_offset == `ADDR_SPI_STATUS);
    assign wr_baud     = reg_wr_en && (addr_offset == `ADDR_SPI_BAUD);

    //--------------------------------------------------------------------------
    // 1. Thanh ghi SPI_CTRL (0x00) - Giá trị Reset tổng hợp = 32'h0000_1E48
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            data_len_reg    <= `RST_DATA_LEN;       // 5'h0F (khung 16-bit)
            tx_int_en_reg   <= `RST_TX_INT_EN;      // 1'b0
            rx_int_en_reg   <= `RST_RX_INT_EN;      // 1'b0
            clk_gate_en_reg <= `RST_CLK_GATE_EN;    // 1'b1 (cấp sẵn clock)
            cpha_reg        <= `RST_CPHA;           // 1'b0
            cpol_reg        <= `RST_CPOL;           // 1'b0
            role_reg        <= `RST_ROLE;           // 1'b1 (Master)
            cs_sel_reg      <= `RST_CS_SEL;         // 2'b00 (Slave 0)
            spi_en_reg      <= `RST_SPI_EN;         // 1'b0 (Tắt IP)
        end else if (wr_ctrl) begin
            data_len_reg    <= PWDATA[`CTRL_DATA_LEN_MSB:`CTRL_DATA_LEN_LSB];
            tx_int_en_reg   <= PWDATA[`CTRL_TX_INT_BIT];
            rx_int_en_reg   <= PWDATA[`CTRL_RX_INT_BIT];
            clk_gate_en_reg <= PWDATA[`CTRL_CLK_GATE_BIT];
            cpha_reg        <= PWDATA[`CTRL_CPHA_BIT];
            cpol_reg        <= PWDATA[`CTRL_CPOL_BIT];
            role_reg        <= PWDATA[`CTRL_ROLE_BIT];
            cs_sel_reg      <= PWDATA[`CTRL_CS_SEL_MSB:`CTRL_CS_SEL_LSB];
            spi_en_reg      <= PWDATA[`CTRL_SPI_EN_BIT];
        end
    end

    //--------------------------------------------------------------------------
    // 2. Cờ lỗi tràn RX_OVERRUN (SPI_STATUS[5] - 0x04) - Cơ chế R/W1C
    //    Ưu tiên 1: Hardware Set (rx_full & rx_push) -> luôn giữ 1 nếu trùng W1C
    //    Ưu tiên 2: Software W1C (ghi 1 vào bit 5 tại 0x04) -> xóa về 0
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            rx_overrun_reg <= 1'b0;
        end else if (rx_full && rx_push) begin
            rx_overrun_reg <= 1'b1;
        end else if (wr_status && PWDATA[`STAT_RX_OVR_BIT]) begin
            rx_overrun_reg <= 1'b0;
        end
    end

    //--------------------------------------------------------------------------
    // 3. Thanh ghi SPI_BAUD (0x08) - Giá trị Reset = 32'h0000_0004
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            divisor_reg <= `RST_DIVISOR;   // 16'h0004 (6.25 MHz)
        end else if (wr_baud) begin
            divisor_reg <= PWDATA[15:0];
        end
    end

    //--------------------------------------------------------------------------
    // 4. Đọc thanh ghi tổ hợp không trễ (reg_rdata ổn định ngay từ pha SETUP)
    //--------------------------------------------------------------------------
    always @(*) begin
        case (addr_offset)
            `ADDR_SPI_CTRL: begin
                reg_rdata = {18'd0,
                             data_len_reg,
                             tx_int_en_reg,
                             rx_int_en_reg,
                             clk_gate_en_reg,
                             cpha_reg,
                             cpol_reg,
                             role_reg,
                             cs_sel_reg,
                             spi_en_reg};
            end
            `ADDR_SPI_STATUS: begin
                reg_rdata = {26'd0,
                             rx_overrun_reg,
                             SPI_BUSY,
                             rx_full,
                             rx_empty,
                             tx_full,
                             tx_empty};
            end
            `ADDR_SPI_BAUD: begin
                reg_rdata = {16'd0, divisor_reg};
            end
            default: begin
                reg_rdata = 32'h0000_0000;
            end
        endcase
    end

    //--------------------------------------------------------------------------
    // 5. Tổng hợp yêu cầu ngắt 2 tầng (Level-sensitive, gate bởi SPI_EN)
    //--------------------------------------------------------------------------
    assign irq_tx_empty = tx_int_en_reg && tx_empty;      // Ngắt TX_fifo trống
    assign irq_rx_ready = rx_int_en_reg && (!rx_empty);   // Ngắt RX_fifo có dữ liệu
    assign irq_rx_ovr   = rx_overrun_reg;                 // Ngắt lỗi tràn RX_fifo

    assign spi_irq      = spi_en_reg && (irq_tx_empty || irq_rx_ready || irq_rx_ovr);

    //--------------------------------------------------------------------------
    // 6. Xử lý CLK_GATE_EN an toàn khi tắt
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            spi_en_d1 <= 1'b0;
        end else begin
            spi_en_d1 <= spi_en_reg;
        end
    end

    assign CLK_GATE_EN = clk_gate_en_reg || spi_en_reg || spi_en_d1;

    //--------------------------------------------------------------------------
    // 7. Xuất các tín hiệu cấu hình sang clk_gating và SPI_Core
    //--------------------------------------------------------------------------
    assign DATA_LEN     = data_len_reg;
    assign DIVISOR      = divisor_reg;
    assign SPI_EN       = spi_en_reg;
    assign CPOL         = cpol_reg;
    assign CPHA         = cpha_reg;
    assign CS_SEL       = cs_sel_reg;
    assign ROLE         = role_reg;

endmodule