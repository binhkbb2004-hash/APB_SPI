//==============================================================================
// File        : apb_spi_sva.sv
// Location    : Code/tb/sva/
// Project     : APB-SPI Hardware IP
// Description : 18 continuous SystemVerilog Assertions (SVA Checkers) bound to
//               APB_SPI_top covering Reset, ICG/spi_en_d1, AMBA 3 APB protocol,
//               Register Bank, TX/RX FIFO, RX_OVERRUN, IRQ, and SPI Master/Slave
// Version     : 05/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module apb_spi_sva (
    // Xung nhịp và Reset hệ thống
    input logic        PCLK,
    input logic        PRESETn,
    input logic        rstn_sync,
    input logic        gated_clk,

    // Giao diện bus AMBA 3 APB
    input logic        PSEL,
    input logic        PENABLE,
    input logic        PWRITE,
    input logic [31:0] PADDR,
    input logic [31:0] PWDATA,
    input logic [31:0] PRDATA,
    input logic        PREADY,
    input logic        PSLVERR,

    // Tín hiệu nội bộ clk_gating & register_bank
    input logic        CLK_GATE_EN,
    input logic        en_latched,
    input logic        clk_gate_en_reg,
    input logic        spi_en_d1,
    input logic        SPI_EN,
    input logic        CPOL,
    input logic        CPHA,
    input logic        ROLE,
    input logic [15:0] DIVISOR,
    input logic        tx_int_en_reg,
    input logic        rx_int_en_reg,
    input logic        rx_overrun_reg,
    input logic        spi_irq,

    // Tín hiệu trạng thái & bắt tay TX_fifo / RX_fifo
    input logic        tx_full,
    input logic        tx_empty,
    input logic        tx_pop,
    input logic        rx_full,
    input logic        rx_empty,
    input logic        rx_push,

    // Tín hiệu nội bộ & cổng vật lý SPI_Core
    input logic        SPI_BUSY,
    input logic        baud_en,
    input logic [15:0] eff_divisor,
    input logic        SCLK_out,
    input logic [3:0]  CS_out,
    input logic        MOSI_out,
    input logic        MISO_out,
    input logic        sclk_in_rise,
    input logic        sclk_in_fall
);
    import tb_pkg::*;

    //==========================================================================
    // MẠCH PHỤ TRỢ NỘI BỘ CHO CÁC CHECKER THEO DÕI CHU KỲ (ICG & CS GAP)
    //==========================================================================

    // 1. Lưu mức en_latched tại sườn lên PCLK để kiểm chứng giữ mức suốt pha PCLK=1
    logic en_at_posedge;
    always @(posedge PCLK) begin
        en_at_posedge <= en_latched;
    end

    // 2. Tính trước PSLVERR kỳ vọng tại pha ACCESS theo đặc tả AMBA 3 APB
    logic [7:0] addr_off;
    logic       addr_is_valid;
    logic       exp_slverr;

    assign addr_off      = PADDR[7:0];
    assign addr_is_valid = (addr_off == `ADDR_SPI_CTRL)   ||
                           (addr_off == `ADDR_SPI_STATUS) ||
                           (addr_off == `ADDR_SPI_BAUD)   ||
                           (addr_off == `ADDR_SPI_TXDATA) ||
                           (addr_off == `ADDR_SPI_RXDATA);

    assign exp_slverr = (!addr_is_valid)                                      ||
                        ((addr_off == `ADDR_SPI_TXDATA) && (!PWRITE))         ||
                        ((addr_off == `ADDR_SPI_RXDATA) && ( PWRITE))         ||
                        ((addr_off == `ADDR_SPI_TXDATA) && PWRITE  && tx_full)||
                        ((addr_off == `ADDR_SPI_RXDATA) && !PWRITE && rx_empty);

    // 3. Bộ đếm số chu kỳ CS_out == 4'b1111 giữa 2 giao dịch Master liên tiếp
    //    (bão hòa ở 32'hFFFF_FFFF để tránh tràn khi test M_IDLE > 65.536 chu kỳ)
    wire         cs_is_active = (CS_out !== `CS_OUT_IDLE);
    logic        cs_was_active_once;
    logic        prev_cs_active;
    int unsigned cs_idle_cyc_cnt;

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            cs_was_active_once <= 1'b0;
            prev_cs_active     <= 1'b0;
            cs_idle_cyc_cnt    <= 32'd0;
        end else if (!SPI_EN || !ROLE) begin
            cs_was_active_once <= 1'b0;
            prev_cs_active     <= 1'b0;
            cs_idle_cyc_cnt    <= 32'd0;
        end else begin
            prev_cs_active <= cs_is_active;
            if (cs_is_active) begin
                cs_was_active_once <= 1'b1;
                cs_idle_cyc_cnt    <= 32'd0;
            end else if (cs_was_active_once && (cs_idle_cyc_cnt < 32'hFFFF_FFFF)) begin
                cs_idle_cyc_cnt <= cs_idle_cyc_cnt + 32'd1;
            end
        end
    end

    //==========================================================================
    // NHÓM 1: RESET & CLOCK GATING (BI01) — SVA 1..4
    //==========================================================================

    // SVA #1a: Trạng thái mặc định an toàn của ngõ ra khi !rstn_sync
    property p_rst_defaults_out;
        @(posedge PCLK)
        (!rstn_sync) |-> (CS_out   === `CS_OUT_IDLE) &&
                         (SCLK_out === 1'b0)         &&
                         (MOSI_out === 1'b0)         &&
                         (MISO_out === 1'b0)         &&
                         (spi_irq  === 1'b0)         &&
                         (SPI_BUSY === 1'b0);
    endproperty
    sva_rst_defaults: assert property (p_rst_defaults_out)
        else report_sva_error("sva_rst_defaults",
             $sformatf("Sai gia tri Reset: CS=%b SCLK=%b MOSI=%b MISO=%b IRQ=%b BUSY=%b",
                       CS_out, SCLK_out, MOSI_out, MISO_out, spi_irq, SPI_BUSY));

    // SVA #1b: Đồng bộ nhả PRESETn -> rstn_sync chỉ lên 1 sau đúng 2 chu kỳ PCLK
    //          (phủ cả nhả reset thông thường lẫn xung reset ngắn < 1 chu kỳ PCLK)
    property p_rst_defaults_sync;
        @(posedge PCLK) disable iff (!PRESETn)
        (($rose(PRESETn) && !rstn_sync) || ($fell(rstn_sync) && PRESETn))
            |-> (!rstn_sync) ##1 (!rstn_sync) ##1 (rstn_sync);
    endproperty
    sva_rst_defaults_sync: assert property (p_rst_defaults_sync)
        else report_sva_error("sva_rst_defaults",
             "rstn_sync khong nha dong bo sau dung 2 chu ky PCLK ke tu khi PRESETn=1");

    // SVA #2a: D-Latch ICG trong nửa chu kỳ PCLK = 0 (en_latched bám CLK_GATE_EN, gated_clk = 0)
    property p_icg_low_phase;
        @(posedge PCLK) disable iff (!rstn_sync)
        (gated_clk === 1'b0) && (en_latched === CLK_GATE_EN);
    endproperty
    sva_icg_low_phase: assert property (p_icg_low_phase)
        else report_sva_error("sva_icg",
             $sformatf("Pha PCLK=0 loi ICG: gated_clk=%b, en_latched=%b, CLK_GATE_EN=%b",
                       gated_clk, en_latched, CLK_GATE_EN));

    // SVA #2b: D-Latch ICG trong nửa chu kỳ PCLK = 1 (giữ en_latched, gated_clk == en_latched)
    property p_icg_high_phase;
        @(negedge PCLK) disable iff (!rstn_sync)
        (en_latched === en_at_posedge) && (gated_clk === en_latched);
    endproperty
    sva_icg: assert property (p_icg_high_phase)
        else report_sva_error("sva_icg",
             $sformatf("Pha PCLK=1 loi ICG: en_latched=%b (posedge=%b), gated_clk=%b",
                       en_latched, en_at_posedge, gated_clk));

    // SVA #3: Bảo vệ cứng — mọi chu kỳ SPI_EN == 1 thì CLK_GATE_EN cấp sang ICG phải bằng 1
    property p_icg_en_override;
        @(posedge PCLK) disable iff (!rstn_sync)
        SPI_EN |-> (CLK_GATE_EN === 1'b1);
    endproperty
    sva_icg_en_override: assert property (p_icg_en_override)
        else report_sva_error("sva_icg_en_override",
             "SPI_EN=1 nhung CLK_GATE_EN cap sang clk_gating khong bang 1");

    // SVA #4: Mạch tắt an toàn spi_en_d1 giữ CLK_GATE_EN = 1 thêm đúng 1 chu kỳ PCLK
    property p_icg_spi_en_d1;
        @(posedge PCLK) disable iff (!rstn_sync)
        ($past(rstn_sync) && $fell(SPI_EN) && !clk_gate_en_reg)
            |-> (spi_en_d1 === 1'b1 && CLK_GATE_EN === 1'b1) ##1 ((SPI_EN || clk_gate_en_reg) || (spi_en_d1 === 1'b0 && CLK_GATE_EN === 1'b0));
    endproperty
    sva_icg_spi_en_d1: assert property (p_icg_spi_en_d1)
        else report_sva_error("sva_icg_spi_en_d1",
             $sformatf("Loi giu 1 chu ky don dep spi_en_d1: spi_en_d1=%b, CLK_GATE_EN=%b",
                       spi_en_d1, CLK_GATE_EN));

    //==========================================================================
    // NHÓM 2: AMBA 3 APB & REGISTER BANK (BI02) — SVA 5..7
    //==========================================================================

    // SVA #5: PREADY luôn duy trì mức 1 (Zero Wait-State)
    property p_apb_pready_const;
        @(posedge PCLK) disable iff (!rstn_sync)
        (PREADY === 1'b1);
    endproperty
    sva_apb_pready_const: assert property (p_apb_pready_const)
        else report_sva_error("sva_apb_pready_const",
             $sformatf("PREADY != 1 (PREADY=%b)", PREADY));

    // SVA #6: PSLVERR = 0 ngoài pha ACCESS và khớp chính xác 5 điều kiện lỗi trong pha ACCESS
    property p_apb_slverr_phase;
        @(posedge PCLK) disable iff (!rstn_sync)
        (!(PSEL && PENABLE) -> (PSLVERR === 1'b0)) && ( (PSEL && PENABLE) -> (PSLVERR === exp_slverr));
    endproperty
    sva_apb_slverr_phase: assert property (p_apb_slverr_phase)
        else report_sva_error("sva_apb_slverr_phase",
             $sformatf("PSLVERR=%b (exp=%b) tai PSEL=%b PENABLE=%b PWRITE=%b ADDR=0x%02h tx_full=%b rx_empty=%b",
                       PSLVERR, exp_slverr, PSEL, PENABLE, PWRITE, addr_off, tx_full, rx_empty));

    // SVA #7: Các bit Reserved khi đọc SPI_CTRL, SPI_STATUS, SPI_BAUD luôn bằng 0
    property p_reg_reserved_zero;
        @(posedge PCLK) disable iff (!rstn_sync)
        (PSEL && PENABLE && !PWRITE) |->
            ((addr_off == `ADDR_SPI_CTRL)   -> (PRDATA[31:14] === 18'd0)) &&
            ((addr_off == `ADDR_SPI_STATUS) -> (PRDATA[31:6]  === 26'd0)) &&
            ((addr_off == `ADDR_SPI_BAUD)   -> (PRDATA[31:16] === 16'd0));
    endproperty
    sva_reg_reserved_zero: assert property (p_reg_reserved_zero)
        else report_sva_error("sva_reg_reserved_zero",
             $sformatf("Bit Reserved khac 0 khi doc ADDR=0x%02h: PRDATA=0x%08h",
                       addr_off, PRDATA));

    //==========================================================================
    // NHÓM 3: TX/RX FIFO, RX_OVERRUN & INTERRUPT (BI03) — SVA 8..11
    //==========================================================================

    // SVA #8: Cờ full và empty trên TX_fifo và RX_fifo không bao giờ cùng bằng 1
    property p_fifo_flag_excl;
        @(posedge PCLK) disable iff (!rstn_sync)
        !(tx_full && tx_empty) && !(rx_full && rx_empty);
    endproperty
    sva_fifo_flag_excl: assert property (p_fifo_flag_excl)
        else report_sva_error("sva_fifo_flag_excl",
             $sformatf("Co FIFO xung dot: tx_full=%b tx_empty=%b rx_full=%b rx_empty=%b",
                       tx_full, tx_empty, rx_full, rx_empty));

    // SVA #9: SPI_Core không bao giờ phát xung tx_pop == 1 khi TX_fifo rỗng
    property p_fifo_no_pop_empty;
        @(posedge PCLK) disable iff (!rstn_sync)
        tx_empty |-> !tx_pop;
    endproperty
    sva_fifo_no_pop_empty: assert property (p_fifo_no_pop_empty)
        else report_sva_error("sva_fifo_no_pop_empty",
             "Phat hien tx_pop=1 khi tx_empty=1");

    // SVA #10: Ưu tiên Hardware Set (rx_full && rx_push) thắng Software W1C cho RX_OVERRUN
    property p_rx_overrun_hw_prio;
        @(posedge PCLK) disable iff (!rstn_sync)
        (rx_full && rx_push) |=> (rx_overrun_reg === 1'b1);
    endproperty
    sva_rx_overrun_hw_prio: assert property (p_rx_overrun_hw_prio)
        else report_sva_error("sva_rx_overrun_hw_prio",
             "rx_overrun_reg khong giu muc 1 sau su kien rx_full && rx_push");

    // SVA #11: Ngắt spi_irq bị khóa về 0 khi SPI_EN=0 và khớp đúng 3 nguồn khi SPI_EN=1
    property p_irq_gate_spi_en;
        @(posedge PCLK) disable iff (!rstn_sync)
        spi_irq === (SPI_EN && ((tx_int_en_reg && tx_empty)  ||
                                (rx_int_en_reg && !rx_empty) ||
                                rx_overrun_reg));
    endproperty
    sva_irq_gate_spi_en: assert property (p_irq_gate_spi_en)
        else report_sva_error("sva_irq_gate_spi_en",
             $sformatf("spi_irq=%b khong khop: SPI_EN=%b tx_ie=%b tx_emp=%b rx_ie=%b rx_emp=%b ovr=%b",
                       spi_irq, SPI_EN, tx_int_en_reg, tx_empty, rx_int_en_reg, rx_empty, rx_overrun_reg));

    //==========================================================================
    // NHÓM 4: SPI MASTER & SLAVE CORE (BI04, BI05, BI06) — SVA 12..18
    //==========================================================================

    // SVA #12: Khi baud_gen nghỉ (!SPI_EN || !baud_en) và CPOL ổn định, SCLK_out giữ đúng CPOL
    property p_m_sclk_idle_cpol;
        @(posedge gated_clk) disable iff (!rstn_sync)
        (!(SPI_EN && baud_en)) ##1 (!(SPI_EN && baud_en) && $stable(CPOL))
            |-> (SCLK_out === CPOL);
    endproperty
    sva_m_sclk_idle_cpol: assert property (p_m_sclk_idle_cpol)
        else report_sva_error("sva_m_sclk_idle_cpol",
             $sformatf("SCLK_out=%b khong khop CPOL=%b khi ranh", SCLK_out, CPOL));

    // SVA #13: CS_out luôn hợp lệ chuẩn 1-cold (tối đa 1 bit mức thấp tại mọi thời điểm)
    property p_m_cs_onehot;
        @(posedge gated_clk) disable iff (!rstn_sync)
        (!$isunknown(CS_out)) && ($countones(~CS_out) <= 1);
    endproperty
    sva_m_cs_onehot: assert property (p_m_cs_onehot)
        else report_sva_error("sva_m_cs_onehot",
             $sformatf("CS_out=4'b%04b vi pham chuan 1-cold", CS_out));

    // SVA #14: Sau 1 chu kỳ kể từ khi SPI_EN == 0 hoặc ROLE == 0, CS_out phải về 4'b1111
    property p_cs_idle_when_dis;
        @(posedge gated_clk) disable iff (!rstn_sync)
        (!SPI_EN || !ROLE) |=> (CS_out === `CS_OUT_IDLE);
    endproperty
    sva_cs_idle_when_dis: assert property (p_cs_idle_when_dis)
        else report_sva_error("sva_cs_idle_when_dis",
             $sformatf("CS_out=4'b%04b khong tro ve 4'b1111 sau khi SPI_EN=0 hoac ROLE=0", CS_out));

    // SVA #15: Khoảng nghỉ CS_out = 4'b1111 giữa 2 giao dịch Master liên tiếp >= eff_divisor
    property p_m_cs_gap_min;
        @(posedge gated_clk) disable iff (!rstn_sync)
        (cs_was_active_once && !prev_cs_active && cs_is_active && SPI_EN && ROLE)
            |-> (cs_idle_cyc_cnt >= $past(eff_divisor));
    endproperty
    sva_m_cs_gap_min: assert property (p_m_cs_gap_min)
        else report_sva_error("sva_m_cs_gap_min",
             $sformatf("Khoang nghi CS_out=%0d chu ky < eff_divisor=%0d",
                       cs_idle_cyc_cnt, $past(eff_divisor)));

    // SVA #16: Hệ số chia hiệu dụng eff_divisor luôn >= 4 bất kể DIVISOR
    property p_baud_eff_min;
        @(posedge gated_clk) disable iff (!rstn_sync)
        (eff_divisor >= `BAUD_DIV_MIN);
    endproperty
    sva_baud_eff_min: assert property (p_baud_eff_min)
        else report_sva_error("sva_baud_eff_min",
             $sformatf("eff_divisor=%0d < 4 (DIVISOR=%0d)", eff_divisor, DIVISOR));

    // SVA #17: Khóa ngõ ra nối tiếp theo SPI_EN và ROLE (kiểm trên PCLK để phủ cả lúc tắt ICG)
    property p_serial_gate_en;
        @(posedge PCLK) disable iff (!rstn_sync)
        ((!SPI_EN || !ROLE) -> (MOSI_out === 1'b0)) &&
        ((!SPI_EN ||  ROLE) -> (MISO_out === 1'b0));
    endproperty
    sva_serial_gate_en: assert property (p_serial_gate_en)
        else report_sva_error("sva_serial_gate_en",
             $sformatf("Lo ngo ra noi tiep: SPI_EN=%b ROLE=%b MOSI_out=%b MISO_out=%b",
                       SPI_EN, ROLE, MOSI_out, MISO_out));

    // SVA #18: Hai xung sườn sclk_in_rise và sclk_in_fall của input_conditioner loại trừ nhau
    property p_sclk_edges_excl;
        @(posedge gated_clk) disable iff (!rstn_sync)
        !(sclk_in_rise && sclk_in_fall);
    endproperty
    sva_sclk_edges_excl: assert property (p_sclk_edges_excl)
        else report_sva_error("sva_sclk_edges_excl",
             "Phat hien sclk_in_rise va sclk_in_fall dong thoi bang 1");

endmodule : apb_spi_sva