//==============================================================================
// File        : baud_gen.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : SPI Master baud rate generator with minimum divisor clamping
//               (eff_divisor >= 4), glitch-free registered SCLK_out, and
//               look-ahead leading/trailing edge pulses for spi_fsm
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module baud_gen (
    // Clock và Reset
    input  wire                       gated_clk,      // Clock 50 MHz từ clk_gating
    input  wire                       rstn_sync,      // Reset bất đồng bộ mức thấp

    // Tín hiệu cấu hình và điều khiển từ APB_Interface và spi_fsm
    input  wire                       SPI_EN,         // Kích hoạt/Vô hiệu hóa SPI (SPI_CTRL[0])
    input  wire [`BAUD_DIV_WIDTH-1:0] DIVISOR,        // Hệ số chia tần số 16-bit (SPI_BAUD[15:0])
    input  wire                       CPOL,           // Cực tính SCLK_out khi rảnh (SPI_CTRL[4])
    input  wire                       baud_en,        // Kích hoạt chia tần từ master_fsm

    // Output SCLK out và tín hiệu gửi sang spi_fsm
    output wire                       SCLK_out,       // Xung nhịp SPI Master
    output wire                       sclk_out_lead,  // Xung báo sườn thứ nhất (CPOL -> ~CPOL)
    output wire                       sclk_out_trail, // Xung báo sườn thứ hai (~CPOL -> CPOL)
    output wire [`BAUD_DIV_WIDTH-1:0] eff_divisor     // Hệ số chia hiệu dụng (>= 4) cấp cho master_fsm
);

    //--------------------------------------------------------------------------
    // Hằng số nội bộ đồng bộ độ rộng 16-bit cho bộ đếm chia tần
    //--------------------------------------------------------------------------
    localparam [`BAUD_DIV_WIDTH-1:0] CNT_ZERO = {`BAUD_DIV_WIDTH{1'b0}};
    localparam [`BAUD_DIV_WIDTH-1:0] CNT_ONE  = {{(`BAUD_DIV_WIDTH-1){1'b0}}, 1'b1};

    //--------------------------------------------------------------------------
    // Thanh ghi nội bộ và tín hiệu tổ hợp
    //--------------------------------------------------------------------------
    reg  [`BAUD_DIV_WIDTH-1:0] baud_cnt;        // Bộ đếm nửa chu kỳ SCLK_out
    reg                        sclk_out_reg;    

    wire [`BAUD_DIV_WIDTH-1:0] half_period_max; // Ngưỡng so sánh eff_divisor - 1
    wire                       half_period_hit; // Cờ báo bộ đếm chạm cuối nửa chu kỳ
    wire                       baud_active;     // Điều kiện cho phép chia tần hợp lệ

    //--------------------------------------------------------------------------
    // 1. Mạch giới hạn DIVISOR >= 4 
    //--------------------------------------------------------------------------
    assign eff_divisor     = (DIVISOR < `BAUD_DIV_MIN) ? `BAUD_DIV_MIN : DIVISOR;

    //--------------------------------------------------------------------------
    // 2. Bộ đếm nửa chu kỳ baud_cnt[15:0] tạo xung nhịp SCLK_out
    //    - Khi nghỉ (!SPI_EN hoặc !baud_en): giữ baud_cnt = 0 và đồng bộ SCLK_out <= CPOL
    //    - Khi hoạt động: đếm 0 -> (eff_divisor-1) rồi đảo SCLK_out (Duty cycle 50%)
    //--------------------------------------------------------------------------
    assign baud_active     = SPI_EN && baud_en;
    
    assign half_period_max = eff_divisor - CNT_ONE;
    assign half_period_hit = (baud_cnt >= half_period_max);

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            baud_cnt     <= CNT_ZERO;
            sclk_out_reg <= 1'b0;
        end else if (!baud_active) begin
            baud_cnt     <= CNT_ZERO;
            sclk_out_reg <= CPOL;
        end else if (half_period_hit) begin
            baud_cnt     <= CNT_ZERO;
            sclk_out_reg <= ~sclk_out_reg;
        end else begin
            baud_cnt     <= baud_cnt + CNT_ONE;
        end
    end

    assign SCLK_out = sclk_out_reg;

    //--------------------------------------------------------------------------
    // 3. Giải mã tổ hợp cho xung báo sườn 1 và sườn 2 tới spi_fsm
    //    - sclk_out_lead  = 1 tại chu kỳ cuối khi SCLK_out chuẩn bị lật CPOL -> ~CPOL
    //    - sclk_out_trail = 1 tại chu kỳ cuối khi SCLK_out chuẩn bị lật ~CPOL -> CPOL
    //--------------------------------------------------------------------------
    assign sclk_out_lead  = baud_active && half_period_hit && (sclk_out_reg == CPOL);
    assign sclk_out_trail = baud_active && half_period_hit && (sclk_out_reg != CPOL);

endmodule