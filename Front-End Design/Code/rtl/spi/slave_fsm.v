//==============================================================================
// File        : slave_fsm.v
// Location    : Code/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : SPI Slave Finite State Machine (3 states: S_IDLE, S_TRANSFER,
//               S_DONE) with CPOL edge normalization, speculative TX load /
//               commit-on-first-edge (tx_loaded), zero-overhead Burst, and
//               t_CSH = 0 last-frame protection
// Version     : 29/11/26
//==============================================================================

`include "apb_spi_defs.vh"

module slave_fsm (
    // Clock và Reset (miền gated_clk)
    input  wire       gated_clk,      // Clock 50 MHz từ clk_gating
    input  wire       rstn_sync,      // Reset bất đồng bộ mức thấp

    // Tín hiệu cấu hình và trạng thái từ APB_Interface
    input  wire       SPI_EN,         // Kích hoạt/Vô hiệu hóa lõi SPI (SPI_CTRL[0])
    input  wire       ROLE,           // Vai trò: 1 = Master, 0 = Slave (SPI_CTRL[3])
    input  wire       CPHA,           // Pha lấy mẫu và dịch dữ liệu (SPI_CTRL[5])
    input  wire       CPOL,           // Cực tính xung nhịp SCLK khi rảnh (SPI_CTRL[4])
    input  wire [4:0] DATA_LEN,       // Độ dài khung N-1: 5'd0 (1-bit) .. 5'd31 (32-bit)
    input  wire       tx_empty,       // Cờ báo TX_fifo rỗng (điều khiển nạp dự phòng tx_loaded)

    // Tín hiệu từ slave_select và input_conditioner
    input  wire       slave_active,   // Cờ báo Slave đang được Master ngoài chọn (CS_in = 0)
    input  wire       sclk_in_rise,   // Xung đơn chu kỳ sườn lên SCLK_in từ input_conditioner
    input  wire       sclk_in_fall,   // Xung đơn chu kỳ sườn xuống SCLK_in từ input_conditioner

    // Tín hiệu nội bộ gửi sang bộ MUX của spi_fsm
    output wire       s_busy,         // Cờ báo bận của miền Slave
    output wire       s_tx_pop,       // Xung xác nhận rút TX_fifo tại sườn s_lead đầu tiên
    output wire       s_rx_push,      // Xung đẩy dữ liệu nhận hoàn chỉnh vào RX_fifo
    output wire       s_load_en,      // Xung nạp dự phòng shift_tx và xóa shift_rx đầu khung
    output wire       s_shift_en,     // Xung dịch trái shift_tx 1 bit
    output wire       s_sample_en     // Xung lấy mẫu bit nhận vào shift_rx
);

    //--------------------------------------------------------------------------
    // Thanh ghi trạng thái, bộ đếm bit và cờ nạp dự phòng TX
    //--------------------------------------------------------------------------
    reg  [1:0] s_state;         // Trạng thái hiện tại của slave_fsm
    reg  [1:0] s_next_state;    // Trạng thái kế tiếp (mạch tổ hợp)
    reg  [4:0] s_bit_cnt;       // Bộ đếm số bit đã hoàn thành trong khung (0..DATA_LEN)
    reg        tx_loaded;       // Cờ đánh dấu shift_tx đang giữ từ hợp lệ chưa pop khỏi TX_fifo

    //--------------------------------------------------------------------------
    // Tín hiệu kích hoạt miền và chuẩn hóa sườn xung nhịp theo CPOL
    //--------------------------------------------------------------------------
    wire s_en;                  // Cho phép miền Slave hoạt động (SPI_EN & ~ROLE)
    wire s_lead;                // Sườn thứ nhất của SCLK_in (CPOL -> ~CPOL)
    wire s_trail;               // Sườn thứ hai của SCLK_in  (~CPOL -> CPOL)
    wire s_frame_end;           // Đánh dấu sườn trail của bit cuối trong khung

    assign s_en        = SPI_EN && (!ROLE);
    assign s_lead      = CPOL ? sclk_in_fall : sclk_in_rise;
    assign s_trail     = CPOL ? sclk_in_rise : sclk_in_fall;
    assign s_frame_end = s_trail && (s_bit_cnt == DATA_LEN);

    //--------------------------------------------------------------------------
    // 1. Thanh ghi chuyển trạng thái (đồng bộ sườn lên gated_clk, reset bất đồng bộ)
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            s_state <= `S_IDLE;
        end else begin
            s_state <= s_next_state;
        end
    end

    //--------------------------------------------------------------------------
    // 2. Logic chuyển trạng thái kế tiếp 
    //--------------------------------------------------------------------------
    always @(*) begin
        s_next_state = `S_IDLE;

        case (s_state)
            `S_IDLE: begin
                // Nhảy thẳng S_TRANSFER ngay khi được Master ngoài chọn (nạp MSB tức thì)
                if (s_en && slave_active) begin
                    s_next_state = `S_TRANSFER;
                end else begin
                    s_next_state = `S_IDLE;
                end
            end

            `S_TRANSFER: begin
                if (!s_en) begin
                    s_next_state = `S_IDLE;
                end else if (s_frame_end) begin
                    // Ưu tiên hoàn tất khung cuối ngay cả khi slave_active vừa về 0 (t_CSH = 0)
                    if (CPHA) begin
                        s_next_state = `S_DONE;
                    end else if (slave_active) begin
                        s_next_state = `S_TRANSFER;
                    end else begin
                        s_next_state = `S_IDLE;
                    end
                end else if (!slave_active) begin
                    // Hủy khung đột ngột khi Master nhả CS_in giữa chừng
                    s_next_state = `S_IDLE;
                end else begin
                    s_next_state = `S_TRANSFER;
                end
            end

            `S_DONE: begin
                // Chỉ đi qua S_DONE khi CPHA = 1: đẩy RX, nếu CS_in còn thấp thì nạp Burst kế tiếp
                if (s_en && slave_active) begin
                    s_next_state = `S_TRANSFER;
                end else begin
                    s_next_state = `S_IDLE;
                end
            end

            default: begin
                s_next_state = `S_IDLE;
            end
        endcase
    end

    //--------------------------------------------------------------------------
    // 3. Bộ đếm số bit trong khung (s_bit_cnt[4:0]: đếm từ 0 đến DATA_LEN)
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            s_bit_cnt <= 5'd0;
        end else if ((!s_en) || (s_state != `S_TRANSFER) || (!slave_active) || s_frame_end) begin
            s_bit_cnt <= 5'd0;
        end else if (s_trail) begin
            s_bit_cnt <= s_bit_cnt + 5'd1;
        end
    end

    //--------------------------------------------------------------------------
    // 4. Cờ nạp dự phòng tx_loaded (chống rút mất dữ liệu TX_fifo ở cuối Burst)
    //    - Khi s_load_en = 1: chốt ~tx_empty (không rút TX_fifo ngay lúc nạp)
    //    - Khi s_tx_pop = 1 (sườn s_lead #1) hoặc quay về S_IDLE: xóa về 0
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            tx_loaded <= 1'b0;
        end else if (!s_en) begin
            tx_loaded <= 1'b0;
        end else if (s_load_en) begin
            tx_loaded <= ~tx_empty;
        end else if (s_tx_pop || (s_next_state == `S_IDLE)) begin
            tx_loaded <= 1'b0;
        end
    end

    //--------------------------------------------------------------------------
    // 5. Giải mã tổ hợp các tín hiệu điều khiển đầu ra (khóa về 0 khi s_en = 0)
    //--------------------------------------------------------------------------
    // Cờ báo bận của miền Slave (khóa về 0 ngay lập tức khi s_en = 0)
    assign s_busy      = s_en && (s_state != `S_IDLE);

    // Nạp dự phòng shift_tx & xóa shift_rx ở S_IDLE, cuối Burst CPHA=0 và tại S_DONE
    assign s_load_en   = s_en && slave_active && (
                             (s_state == `S_IDLE) ||
                             ((s_state == `S_TRANSFER) && (!CPHA) && s_frame_end) ||
                             (s_state == `S_DONE)
                         );

    // Xác nhận rút TX_fifo duy nhất tại sườn s_lead đầu tiên của khung khi đã nạp hợp lệ
    assign s_tx_pop    = s_en && (s_state == `S_TRANSFER) && slave_active &&
                         (s_bit_cnt == 5'd0) && s_lead && tx_loaded;

    // Đẩy rx_data vào RX_fifo tại S_DONE (CPHA=1) hoặc sườn cuối khung ở S_TRANSFER (CPHA=0)
    assign s_rx_push   = s_en && (
                             (s_state == `S_DONE) ||
                             ((s_state == `S_TRANSFER) && (!CPHA) && s_frame_end)
                         );

    // Dịch bit truyền đúng DATA_LEN lần mỗi khung (khóa khi slave_active = 0)
    assign s_shift_en  = s_en && (s_state == `S_TRANSFER) && slave_active && (
                             CPHA ? (s_lead  && (s_bit_cnt != 5'd0)) :
                                    (s_trail && (s_bit_cnt != DATA_LEN))
                         );

    // Lấy mẫu bit nhận đủ DATA_LEN + 1 lần mỗi khung:
    // Riêng CPHA = 1 vẫn cho phép lấy mẫu bit cuối tại s_frame_end kể cả khi slave_active = 0
    assign s_sample_en = s_en && (s_state == `S_TRANSFER) && (
                             CPHA ? (s_trail && (slave_active || s_frame_end)) :
                                    (s_lead  && slave_active)
                         );

endmodule