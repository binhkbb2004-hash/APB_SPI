//==============================================================================
// File        : input_conditioner.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : Input signal conditioning for SPI physical pins:
//               - 2-FF synchronizer (all 4 channels: CS_in, SCLK_in, MOSI_in, MISO_in)
//               - 3-out-of-4 majority glitch filter (Slave channels: CS_in, SCLK_in, MOSI_in)
//               - Rising/falling edge detector (SCLK_in)
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

module input_conditioner (
    // Clock và Reset
    input  wire gated_clk,      // 50 MHz từ clk_gating
    input  wire rstn_sync,      // Reset bất đồng bộ mức thấp 

    // SPI physical pins
    input  wire CS_in,          // Chọn chip tích cực mức thấp (chế độ Slave)
    input  wire SCLK_in,        // Xung nhịp SPI từ Master ngoài (chế độ Slave)
    input  wire MOSI_in,        // Dữ liệu nhận từ Master ngoài (chế độ Slave)
    input  wire MISO_in,        // Dữ liệu nhận từ Slave ngoài (chế độ Master)

    // Các output đã qua xử lý
    output wire cs_in_clean,    // CS_in gửi sang slave_select (trễ 6 chu kỳ)
    output wire mosi_clean,     // MOSI_in gửi sang shift_reg (trễ 6 chu kỳ)
    output wire miso_clean,     // MISO_in gửi sang shift_reg (trễ 2 chu kỳ)
    output wire sclk_in_rise,   // Xung báo sườn lên SCLK_in gửi sang spi_fsm
    output wire sclk_in_fall    // Xung báo sườn xuống SCLK_in gửi sang spi_fsm
);

    //--------------------------------------------------------------------------
    // Tầng 1: 2 Flip-Flop chống Metastability
    //--------------------------------------------------------------------------
    reg meta_cs,   sync_cs;
    reg meta_sclk, sync_sclk;
    reg meta_mosi, sync_mosi;
    reg meta_miso, sync_miso;

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            meta_cs   <= 1'b1;
            sync_cs   <= 1'b1;
            meta_sclk <= 1'b0;
            sync_sclk <= 1'b0;
            meta_mosi <= 1'b0;
            sync_mosi <= 1'b0;
            meta_miso <= 1'b0;
            sync_miso <= 1'b0;
        end else begin
            meta_cs   <= CS_in;
            sync_cs   <= meta_cs;

            meta_sclk <= SCLK_in;
            sync_sclk <= meta_sclk;

            meta_mosi <= MOSI_in;
            sync_mosi <= meta_mosi;

            meta_miso <= MISO_in;
            sync_miso <= meta_miso;
        end
    end

    assign miso_clean = sync_miso;

    //--------------------------------------------------------------------------
    // Tầng 2: Bộ lọc nhiễu số đa số 3-out-of-4 (N = 3) cho 3 kênh Slave
    //--------------------------------------------------------------------------
    reg [3:0] filter_sr_cs;
    reg [3:0] filter_sr_sclk;
    reg [3:0] filter_sr_mosi;

    wire [2:0] cs_ones_cnt;
    wire [2:0] sclk_ones_cnt;
    wire [2:0] mosi_ones_cnt;

    reg cs_in_clean_reg;
    reg sclk_clean_reg;
    reg mosi_clean_reg;

    // Thanh ghi dịch 4-bit lưu 4 mẫu đồng bộ gần nhất
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            filter_sr_cs   <= 4'b1111;
            filter_sr_sclk <= 4'b0000;
            filter_sr_mosi <= 4'b0000;
        end else begin
            filter_sr_cs   <= {filter_sr_cs[2:0],   sync_cs};
            filter_sr_sclk <= {filter_sr_sclk[2:0], sync_sclk};
            filter_sr_mosi <= {filter_sr_mosi[2:0], sync_mosi};
        end
    end

    // đếm số bit 1 trong 4 mẫu 
    assign cs_ones_cnt   = {2'b00, filter_sr_cs[3]}   + {2'b00, filter_sr_cs[2]}   +
                           {2'b00, filter_sr_cs[1]}   + {2'b00, filter_sr_cs[0]};

    assign sclk_ones_cnt = {2'b00, filter_sr_sclk[3]} + {2'b00, filter_sr_sclk[2]} +
                           {2'b00, filter_sr_sclk[1]} + {2'b00, filter_sr_sclk[0]};

    assign mosi_ones_cnt = {2'b00, filter_sr_mosi[3]} + {2'b00, filter_sr_mosi[2]} +
                           {2'b00, filter_sr_mosi[1]} + {2'b00, filter_sr_mosi[0]};

    // Chốt ngõ ra theo ngưỡng đa số: >= 3 lên 1, <= 1 về 0, == 2 giữ nguyên
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            cs_in_clean_reg <= 1'b1;
            sclk_clean_reg  <= 1'b0;
            mosi_clean_reg  <= 1'b0;
        end else begin
            // Kênh CS_in
            if (cs_ones_cnt >= 3'd3) begin
                cs_in_clean_reg <= 1'b1;
            end else if (cs_ones_cnt <= 3'd1) begin
                cs_in_clean_reg <= 1'b0;
            end

            // Kênh SCLK_in
            if (sclk_ones_cnt >= 3'd3) begin
                sclk_clean_reg <= 1'b1;
            end else if (sclk_ones_cnt <= 3'd1) begin
                sclk_clean_reg <= 1'b0;
            end

            // Kênh MOSI_in
            if (mosi_ones_cnt >= 3'd3) begin
                mosi_clean_reg <= 1'b1;
            end else if (mosi_ones_cnt <= 3'd1) begin
                mosi_clean_reg <= 1'b0;
            end
        end
    end

    assign cs_in_clean = cs_in_clean_reg;
    assign mosi_clean  = mosi_clean_reg;

    //--------------------------------------------------------------------------
    // Tầng 3: Edge Detector sườn lên / xuống cho SCLK_in
    //--------------------------------------------------------------------------
    reg delayed_sclk;

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            delayed_sclk <= 1'b0;
        end else begin
            delayed_sclk <= sclk_clean_reg;
        end
    end

    // Xung đơn chu kỳ đồng pha với sườn chuyển trạng thái của sclk_clean_reg
    assign sclk_in_rise = sclk_clean_reg    && (!delayed_sclk);
    assign sclk_in_fall = (!sclk_clean_reg) && delayed_sclk;

endmodule