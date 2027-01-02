//==============================================================================
// File        : master_fsm.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : SPI Master Finite State Machine (4 states: M_IDLE, M_SETUP,
//               M_TRANSFER, M_DONE) with continuous Burst support and
//               inter-transaction CS_out deselect gap counter (m_gap_cnt)
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module master_fsm (
    // Clock và Reset
    input  wire                       gated_clk,      // Clock 50 MHz từ clk_gating
    input  wire                       rstn_sync,      // Reset bất đồng bộ mức thấp

    // Tín hiệu cấu hình và trạng thái từ APB_Interface
    input  wire                       SPI_EN,         // Bật/tắt core SPI (SPI_CTRL[0])
    input  wire                       ROLE,           // Vai trò: 1 = Master, 0 = Slave (SPI_CTRL[3])
    input  wire                       CPHA,           // Pha lấy mẫu và dịch dữ liệu (SPI_CTRL[5])
    input  wire [4:0]                 DATA_LEN,       // Độ dài khung N-1: 5'd0 (1-bit) -> 5'd31 (32-bit)
    input  wire                       tx_empty,       // Cờ báo TX_fifo rỗng (Auto-start & Burst)

    // Tín hiệu định thời từ baud_gen
    input  wire                       sclk_out_lead,  // Xung báo sườn thứ nhất của SCLK_out
    input  wire                       sclk_out_trail, // Xung báo sườn thứ hai của SCLK_out
    input  wire [`BAUD_DIV_WIDTH-1:0] eff_divisor,    // Hệ số chia hiệu dụng (>= 4) để định thời khoảng nghỉ CS

    // Tín hiệu điều khiển tới baud_gen và slave_select
    output wire                       baud_en,        // Cho phép baud_gen phát xung nhịp SCLK_out
    output wire                       cs_active,      // Yêu cầu slave_select kéo thấp chân CS_out[CS_SEL]

    // Tín hiệu nội bộ gửi sang bộ MUX của spi_fsm
    output wire                       m_busy,         // Cờ báo bận của miền Master
    output wire                       m_tx_pop,       // Xung rút dữ liệu truyền từ TX_fifo
    output wire                       m_rx_push,      // Xung đẩy dữ liệu nhận hoàn chỉnh vào RX_fifo
    output wire                       m_load_en,      // Xung nạp shift_tx và xóa shift_rx đầu khung
    output wire                       m_shift_en,     // Xung dịch trái shift_tx 1 bit
    output wire                       m_sample_en     // Xung lấy mẫu bit nhận vào shift_rx
);

    //--------------------------------------------------------------------------
    //  localparam đồng bộ độ rộng cho các bộ đếm
    //--------------------------------------------------------------------------
    localparam [`BAUD_DIV_WIDTH-1:0] GAP_ZERO = {`BAUD_DIV_WIDTH{1'b0}};
    localparam [`BAUD_DIV_WIDTH-1:0] GAP_ONE  = {{(`BAUD_DIV_WIDTH-1){1'b0}}, 1'b1};
    localparam [`BAUD_DIV_WIDTH-1:0] GAP_TWO  = {{(`BAUD_DIV_WIDTH-2){1'b0}}, 2'd2};
    localparam [`BAUD_DIV_WIDTH-1:0] GAP_MAX  = {`BAUD_DIV_WIDTH{1'b1}};

    //--------------------------------------------------------------------------
    // Thanh ghi trạng thái, bộ đếm bit và bộ đếm khoảng nghỉ chọn chip
    //--------------------------------------------------------------------------
    reg  [1:0]                 m_state;         // Trạng thái hiện tại của master_fsm
    reg  [1:0]                 m_next_state;    // Trạng thái kế tiếp (mạch tổ hợp)
    reg  [4:0]                 m_bit_cnt;       // Bộ đếm số bit đã truyền trong khung (0 -> DATA_LEN)
    reg  [`BAUD_DIV_WIDTH-1:0] m_gap_cnt;       // Bộ đếm số chu kỳ CS_out duy trì mức cao (nghỉ) tại M_IDLE

    //--------------------------------------------------------------------------
    // Tín hiệu điều kiện nội bộ
    //--------------------------------------------------------------------------
    wire                       m_en;            // Cho phép miền Master hoạt động (SPI_EN & ROLE)
    wire                       m_frame_end;     // Đánh dấu sườn trail của bit cuối trong khung
    wire [`BAUD_DIV_WIDTH-1:0] gap_threshold;   // Ngưỡng eff_divisor - 2 (luôn >= 2 vì eff_divisor >= 4)
    wire                       m_gap_done;      // Báo hiệu đã đủ thời gian nghỉ tối thiểu T_half cho CS_out

    assign m_en          = SPI_EN && ROLE;
    assign m_frame_end   = sclk_out_trail && (m_bit_cnt == DATA_LEN);
    assign gap_threshold = eff_divisor - GAP_TWO;
    assign m_gap_done    = (m_gap_cnt >= gap_threshold);

    //--------------------------------------------------------------------------
    // 1. Thanh ghi chuyển trạng thái (đồng bộ sườn lên gated_clk, reset bất đồng bộ)
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            m_state <= `M_IDLE;
        end else begin
            m_state <= m_next_state;
        end
    end

    //--------------------------------------------------------------------------
    // 2. Logic chuyển trạng thái tiếp 
    //--------------------------------------------------------------------------
    always @(*) begin
        m_next_state = `M_IDLE;

        case (m_state)
            `M_IDLE: begin
                // Chỉ khởi phát giao dịch khi Master bật, TX_fifo có dữ liệu và đủ khoảng nghỉ CS
                if (m_en && (!tx_empty) && m_gap_done) begin
                    m_next_state = `M_SETUP;
                end else begin
                    m_next_state = `M_IDLE;
                end
            end

            `M_SETUP: begin
                // Dừng đúng 1 chu kỳ để CS_out chốt xuống 0 và shift_tx nạp MSB trước khi bật SCLK_out
                if (!m_en) begin
                    m_next_state = `M_IDLE;
                end else begin
                    m_next_state = `M_TRANSFER;
                end
            end

            `M_TRANSFER: begin
                if (!m_en) begin
                    m_next_state = `M_IDLE;
                end else if (m_frame_end) begin
                    // CPHA = 0 còn data -> nạp Burst ngay không qua M_DONE; ngược lại sang M_DONE
                    if ((!CPHA) && (!tx_empty)) begin
                        m_next_state = `M_TRANSFER;
                    end else begin
                        m_next_state = `M_DONE;
                    end
                end else begin
                    m_next_state = `M_TRANSFER;
                end
            end

            `M_DONE: begin
                // CPHA = 1 còn data -> giữ CS_out thấp và nhảy thẳng M_TRANSFER (bỏ qua M_SETUP)
                if (m_en && CPHA && (!tx_empty)) begin
                    m_next_state = `M_TRANSFER;
                end else begin
                    m_next_state = `M_IDLE;
                end
            end

            default: begin
                m_next_state = `M_IDLE;
            end
        endcase
    end

    //--------------------------------------------------------------------------
    // 3. Bộ đếm số bit trong khung (m_bit_cnt[4:0]: đếm từ 0 đến DATA_LEN)
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            m_bit_cnt <= 5'd0;
        end else if ((!m_en) || (m_state != `M_TRANSFER)) begin
            m_bit_cnt <= 5'd0;
        end else if (sclk_out_trail) begin
            if (m_bit_cnt == DATA_LEN) begin
                m_bit_cnt <= 5'd0;
            end else begin
                m_bit_cnt <= m_bit_cnt + 5'd1;
            end
        end
    end

    //--------------------------------------------------------------------------
    // 4. Bộ đếm khoảng nghỉ chọn chip (m_gap_cnt[15:0], bão hòa ở 16'hFFFF)
    //    Đảm bảo CS_out duy trì mức cao tối thiểu eff_divisor chu kỳ (T_half):
    //    (eff_divisor - 1) chu kỳ ở M_IDLE + 1 chu kỳ ở M_SETUP trước khi chốt 0
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            m_gap_cnt <= GAP_ZERO;
        end else if (m_state != `M_IDLE) begin
            m_gap_cnt <= GAP_ZERO;
        end else if (m_gap_cnt < GAP_MAX) begin
            m_gap_cnt <= m_gap_cnt + GAP_ONE;
        end
    end

    //--------------------------------------------------------------------------
    // 5. Giải mã tổ hợp các tín hiệu điều khiển đầu ra (khóa về 0 khi m_en = 0)
    //--------------------------------------------------------------------------
    // Kích hoạt baud_gen chỉ khi đang ở trạng thái truyền M_TRANSFER
    assign baud_en     = m_en && (m_state == `M_TRANSFER);

    // Kéo cs_active sớm 1 nhịp ở M_SETUP, giữ suốt M_TRANSFER và giữ tiếp khi Burst CPHA = 1
    assign cs_active   = m_en && (
                             (m_state == `M_SETUP)    ||
                             (m_state == `M_TRANSFER) ||
                             ((m_state == `M_DONE) && CPHA && (!tx_empty))
                         );

    // Cờ báo bận bao phủ cả lúc chờ m_gap_cnt tại M_IDLE khi TX_fifo đã có dữ liệu
    assign m_busy      = m_en && ((m_state != `M_IDLE) || (!tx_empty));

    // Nạp shift_tx & xóa shift_rx ở M_SETUP, cuối Burst CPHA=0 và ở M_DONE khi Burst CPHA=1
    assign m_load_en   = m_en && (
                             (m_state == `M_SETUP) ||
                             ((m_state == `M_TRANSFER) && (!CPHA) && m_frame_end && (!tx_empty)) ||
                             ((m_state == `M_DONE)     && CPHA    && (!tx_empty))
                         );

    // Rút trực tiếp TX_fifo đồng thời với mỗi xung nạp hợp lệ
    assign m_tx_pop    = m_load_en && (!tx_empty);

    // Đẩy rx_data vào RX_fifo tại M_DONE hoặc ngay sườn cuối của khung Burst CPHA = 0
    assign m_rx_push   = m_en && (
                             (m_state == `M_DONE) ||
                             ((m_state == `M_TRANSFER) && (!CPHA) && m_frame_end && (!tx_empty))
                         );

    // Dịch bit truyền đúng DATA_LEN lần mỗi khung:
    // - CPHA = 0: dịch tại sườn trail trừ bit cuối khung (tránh đụng load_en khi Burst)
    // - CPHA = 1: dịch tại sườn lead từ bit #2 trở đi (giữ MSB tại sườn lead #1)
    assign m_shift_en  = m_en && (m_state == `M_TRANSFER) && (
                             CPHA ? (sclk_out_lead  && (m_bit_cnt != 5'd0)) :
                                    (sclk_out_trail && (m_bit_cnt != DATA_LEN))
                         );

    // Lấy mẫu bit nhận đủ DATA_LEN + 1 lần mỗi khung (sườn lead với CPHA=0, trail với CPHA=1)
    assign m_sample_en = m_en && (m_state == `M_TRANSFER) && (
                             CPHA ? sclk_out_trail : sclk_out_lead
                         );

endmodule