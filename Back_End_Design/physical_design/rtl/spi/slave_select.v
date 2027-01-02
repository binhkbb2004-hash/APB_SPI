//==============================================================================
// File        : slave_select.v
// Location    : Back_End_Design/physical_design/rtl/spi/
// Project     : APB-SPI Hardware IP
// Description : Chip Select management for SPI Master/Slave modes:
//               - Master mode: 1-of-4 active-low decoder with glitch-free
//                 registered CS_out[3:0] (async preset to 4'b1111)
//               - Slave mode : Zero-latency combinational slave_active flag
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module slave_select (
    // Clock và Reset
    input  wire       gated_clk,    // Clock 50 MHz từ clk_gating
    input  wire       rstn_sync,    // Reset bất đồng bộ mức thấp

    // Tín hiệu cấu hình từ APB_Interface
    input  wire       SPI_EN,       // Kích hoạt/Vô hiệu hóa SPI (SPI_CTRL[0])
    input  wire       ROLE,         // Vai trò: 1 = Master, 0 = Slave (SPI_CTRL[3])
    input  wire [1:0] CS_SEL,       // Chọn ngoại vi Slave ở chế độ Master (SPI_CTRL[2:1])

    // Tín hiệu điều khiển với spi_fsm và input_conditioner
    input  wire       cs_active,    // Cờ yêu cầu kích hoạt CS_out từ master_fsm
    input  wire       cs_in_clean,  // CS_in tích cực mức thấp đã lọc từ input_conditioner
    output wire       slave_active, // Cờ báo Slave đang được chọn gửi sang slave_fsm

    // Bus chọn chip vật lý ra ngoại vi (chế độ Master)
    output wire [3:0] CS_out        
);

    reg [3:0] cs_out_next;          
    reg [3:0] cs_out_reg;           

    //--------------------------------------------------------------------------
    // 1. Nhánh Master: Giải mã tổ hợp 2-4 tích cực mức thấp
    //    Tự động đưa về 4'b1111 khi SPI_EN = 0, ROLE = 0 hoặc cs_active = 0
    //--------------------------------------------------------------------------
    always @(*) begin
        if (SPI_EN && ROLE && cs_active) begin
            case (CS_SEL)
                2'b00:   cs_out_next = `CS_OUT_SLAVE0;  // 4'b1110: Chọn Slave 0
                2'b01:   cs_out_next = `CS_OUT_SLAVE1;  // 4'b1101: Chọn Slave 1
                2'b10:   cs_out_next = `CS_OUT_SLAVE2;  // 4'b1011: Chọn Slave 2
                2'b11:   cs_out_next = `CS_OUT_SLAVE3;  // 4'b0111: Chọn Slave 3
                default: cs_out_next = `CS_OUT_IDLE;    // 4'b1111
            endcase
        end else begin
            cs_out_next = `CS_OUT_IDLE;
        end
    end

    //--------------------------------------------------------------------------
    // 2. Tầng 2 (Master): Chốt thanh ghi CS_out[3:0] chống glitch
    //    Preset bất đồng bộ lên 4'b1111 khi rstn_sync = 0
    //--------------------------------------------------------------------------
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            cs_out_reg <= `CS_OUT_IDLE;
        end else begin
            cs_out_reg <= cs_out_next;
        end
    end

    assign CS_out = cs_out_reg;

    //--------------------------------------------------------------------------
    // 3. Nhánh Slave: Giải mã tổ hợp không độ trễ cho cờ slave_active
    //    Chỉ tích cực khi IP bật, đang ở chế độ Slave và cs_in_clean ở mức thấp
    //--------------------------------------------------------------------------
    assign slave_active = SPI_EN && (!ROLE) && (!cs_in_clean);

endmodule