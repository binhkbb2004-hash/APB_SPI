//==============================================================================
// File        : spi_fsm.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : Central SPI FSM wrapper integrating master_fsm, slave_fsm,
//               and ROLE-controlled Output MUX on gated_clk domain
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module spi_fsm (
    // Clock và Reset
    input  wire                       gated_clk,      // Clock 50 MHz từ clk_gating
    input  wire                       rstn_sync,      // Reset bất đồng bộ mức thấp

    // Tín hiệu cấu hình và trạng thái từ APB_Interface
    input  wire                       SPI_EN,         // Bật/tắt core SPI (SPI_CTRL[0])
    input  wire                       ROLE,           // Vai trò: 1 = Master, 0 = Slave (SPI_CTRL[3])
    input  wire                       CPOL,           // Cực tính xung nhịp SCLK khi rảnh (SPI_CTRL[4])
    input  wire                       CPHA,           // Pha lấy mẫu và dịch dữ liệu (SPI_CTRL[5])
    input  wire [4:0]                 DATA_LEN,       // Độ dài khung N-1: 5'd0 (1-bit) -> 5'd31 (32-bit)
    input  wire                       tx_empty,       // Cờ báo TX_fifo rỗng từ APB_Interface

    // Tín hiệu định thời và đồng bộ hóa từ các khối phụ trợ SPI_Core
    input  wire                       sclk_out_lead,  // Xung báo sườn 1 của SCLK_out (baud_gen)
    input  wire                       sclk_out_trail, // Xung báo sườn 2 của SCLK_out (baud_gen)
    input  wire [`BAUD_DIV_WIDTH-1:0] eff_divisor,    // Hệ số chia hiệu dụng >= 4 (baud_gen)
    input  wire                       slave_active,   // Cờ báo Slave đang được chọn (slave_select)
    input  wire                       sclk_in_rise,   // Xung sườn lên SCLK_in (input_conditioner)
    input  wire                       sclk_in_fall,   // Xung sườn xuống SCLK_in (input_conditioner)

    // Tín hiệu điều khiển và trạng thái đầu ra
    output wire                       SPI_BUSY,       // Cờ báo bận gửi về APB_Interface (SPI_STATUS[4])
    output wire                       tx_pop,         // Xung rút dữ liệu truyền gửi về TX_fifo
    output wire                       rx_push,        // Xung đẩy dữ liệu nhận gửi về RX_fifo & register_bank
    output wire                       baud_en,        // Cho phép chia tần gửi sang baud_gen
    output wire                       cs_active,      // Yêu cầu kéo thấp CS_out gửi sang slave_select
    output wire                       load_en,        // Xung nạp shift_tx & xóa shift_rx gửi sang shift_reg
    output wire                       shift_en,       // Xung dịch trái shift_tx gửi sang shift_reg
    output wire                       sample_en       // Xung lấy mẫu bit nhận gửi sang shift_reg
);

    //--------------------------------------------------------------------------
    // Dây nối nội bộ
    //--------------------------------------------------------------------------
    wire w_m_busy;
    wire w_m_tx_pop;
    wire w_m_rx_push;
    wire w_m_load_en;
    wire w_m_shift_en;
    wire w_m_sample_en;

    wire w_s_busy;
    wire w_s_tx_pop;
    wire w_s_rx_push;
    wire w_s_load_en;
    wire w_s_shift_en;
    wire w_s_sample_en;

    //--------------------------------------------------------------------------
    // 1. Khối master_fsm
    //--------------------------------------------------------------------------
    master_fsm u_master_fsm (
        .gated_clk      (gated_clk),
        .rstn_sync      (rstn_sync),
        .SPI_EN         (SPI_EN),
        .ROLE           (ROLE),
        .CPHA           (CPHA),
        .DATA_LEN       (DATA_LEN),
        .tx_empty       (tx_empty),
        .sclk_out_lead  (sclk_out_lead),
        .sclk_out_trail (sclk_out_trail),
        .eff_divisor    (eff_divisor),
        .baud_en        (baud_en),
        .cs_active      (cs_active),
        .m_busy         (w_m_busy),
        .m_tx_pop       (w_m_tx_pop),
        .m_rx_push      (w_m_rx_push),
        .m_load_en      (w_m_load_en),
        .m_shift_en     (w_m_shift_en),
        .m_sample_en    (w_m_sample_en)
    );

    //--------------------------------------------------------------------------
    // 2. Khối slave_fsm
    //--------------------------------------------------------------------------
    slave_fsm u_slave_fsm (
        .gated_clk      (gated_clk),
        .rstn_sync      (rstn_sync),
        .SPI_EN         (SPI_EN),
        .ROLE           (ROLE),
        .CPHA           (CPHA),
        .CPOL           (CPOL),
        .DATA_LEN       (DATA_LEN),
        .tx_empty       (tx_empty),
        .slave_active   (slave_active),
        .sclk_in_rise   (sclk_in_rise),
        .sclk_in_fall   (sclk_in_fall),
        .s_busy         (w_s_busy),
        .s_tx_pop       (w_s_tx_pop),
        .s_rx_push      (w_s_rx_push),
        .s_load_en      (w_s_load_en),
        .s_shift_en     (w_s_shift_en),
        .s_sample_en    (w_s_sample_en)
    );

    //--------------------------------------------------------------------------
    // 3. Khối Output MUX 2-to-1 chọn kênh điều khiển theo ROLE (1 = Master, 0 = Slave)
    //--------------------------------------------------------------------------
    assign SPI_BUSY  = ROLE ? w_m_busy      : w_s_busy;
    assign tx_pop    = ROLE ? w_m_tx_pop    : w_s_tx_pop;
    assign rx_push   = ROLE ? w_m_rx_push   : w_s_rx_push;
    assign load_en   = ROLE ? w_m_load_en   : w_s_load_en;
    assign shift_en  = ROLE ? w_m_shift_en  : w_s_shift_en;
    assign sample_en = ROLE ? w_m_sample_en : w_s_sample_en;

endmodule