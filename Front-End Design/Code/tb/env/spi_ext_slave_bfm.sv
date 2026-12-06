//==============================================================================
// File        : spi_ext_slave_bfm.sv
// Location    : Code/tb/env/
// Project     : APB-SPI Hardware IP
// Description : External SPI Slave Bus Functional Model (SystemVerilog interface)
//               supporting all 4 SPI modes (CPOL/CPHA), 1-32 bit frames,
//               4-channel CS_out decoding, Burst peek-and-commit TX queue,
//               partial-frame abort detection, and cycle-accurate timing monitors
// Version     : 04/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

interface spi_ext_slave_bfm (
    input logic PCLK,
    input logic PRESETn
);
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Tín hiệu SPI Slave kết nối với các I/O Master của DUT APB_SPI_top
    //--------------------------------------------------------------------------
    logic       SCLK_out;       // DUT Master -> Slave BFM
    logic [3:0] CS_out;         // DUT Master -> Slave BFM
    logic       MOSI_out;       // DUT Master -> Slave BFM
    logic       MISO_in;        // Slave BFM  -> DUT Master

    //--------------------------------------------------------------------------
    // 2. Tham số cấu hình của Slave BFM
    //--------------------------------------------------------------------------
    bit          cfg_enable;        // 1 = BFM hoạt động; 0 = tắt (giữ MISO_in = 0)
    logic        cfg_cpol;          // Cực tính SCLK (0 hoặc 1)
    logic        cfg_cpha;          // Pha lấy mẫu (0 hoặc 1)
    logic [4:0]  cfg_data_len;      // Độ dài khung N-1 (0 -> 31 tương ứng 1 -> 32 bit)
    bit          cfg_any_cs;        // 1 = nhận mọi kênh CS_out[3:0]; 0 = chỉ kênh cfg_cs_channel
    logic [1:0]  cfg_cs_channel;    // Kênh chọn chip riêng (0 -> 3) khi cfg_any_cs = 0
    logic [31:0] cfg_default_tx;    // Dữ liệu mặc định gửi ra khi hàng đợi tx_q rỗng

    // Hàng đợi dữ liệu truyền (Slave -> Master) và nhận (Master -> Slave)
    logic [31:0] tx_q[$];
    logic [31:0] rx_q[$];

    //--------------------------------------------------------------------------
    // 3. Trạng thái dịch bit nội bộ của Slave BFM
    //--------------------------------------------------------------------------
    bit          in_frame;
    bit          tx_from_q;
    bit          tx_committed;
    logic [4:0]  bit_idx;
    int          bits_rx_cnt;
    logic [31:0] cur_tx_word;
    logic [31:0] rx_shift;

    logic        prev_cs_evt;
    logic        prev_sclk_evt;

    // Tín hiệu chọn chip hiệu
    wire cs_any_low = (CS_out[0] === 1'b0) || (CS_out[1] === 1'b0) || (CS_out[2] === 1'b0) || (CS_out[3] === 1'b0);

    wire cs_active  = cfg_enable && (cfg_any_cs ? cs_any_low : (CS_out[cfg_cs_channel] === 1'b0));

    //--------------------------------------------------------------------------
    // 4. Bộ đo thống kê & đo thời gian chuẩn chu kỳ PCLK
    //--------------------------------------------------------------------------
    int          rx_word_cnt;           // Tổng số khung hoàn chỉnh Slave BFM đã nhận
    int          cs_assert_cnt;         // Số lần CS_out kéo thấp (Burst 1 gói -> phải = 1)
    int          sclk_edge_cnt;         // Tổng số sườn SCLK_out trong lúc chọn chip
    int          abort_cnt;             // Số lần CS_out nhả giữa khung (dữ liệu đang truyền dở)
    logic [3:0]  last_active_cs;        // Mẫu CS_out gần nhất khi đang tích cực

    int          last_setup_cycles;     // Số chu kỳ PCLK từ lúc CS_out hạ đến sườn SCLK đầu
    int          last_sclk_high_cycles; // Độ rộng mức 1 gần nhất của SCLK_out (chu kỳ PCLK)
    int          last_sclk_low_cycles;  // Độ rộng mức 0 gần nhất của SCLK_out (chu kỳ PCLK)
    int          min_sclk_half_cycles;  // Nửa chu kỳ SCLK_out nhỏ nhất đo được
    int          max_sclk_half_cycles;  // Nửa chu kỳ SCLK_out lớn nhất đo được
    int          last_cs_gap_cycles;    // Khoảng nghỉ CS_out = 4'b1111 gần nhất giữa 2 phiên
    int          min_cs_gap_cycles;     // Khoảng nghỉ CS_out nhỏ nhất giữa 2 phiên

    // Biến nội bộ cho bộ đo thời gian đồng bộ theo PCLK
    logic        mon_prev_cs;
    logic        mon_prev_sclk;
    bit          mon_seen_first_edge;
    bit          mon_seen_cs_deassert;
    int          mon_setup_cnt;
    int          mon_sclk_lvl_cnt;
    int          mon_cs_gap_cnt;

    //--------------------------------------------------------------------------
    // 5. Khởi tạo giá trị ban đầu
    //--------------------------------------------------------------------------
    initial begin
        MISO_in               = 1'b0;
        cfg_enable            = 1'b1;
        cfg_cpol              = 1'b0;
        cfg_cpha              = 1'b0;
        cfg_data_len          = `RST_DATA_LEN;
        cfg_any_cs            = 1'b1;
        cfg_cs_channel        = 2'b00;
        cfg_default_tx        = 32'h0000_0000;

        in_frame              = 1'b0;
        tx_from_q             = 1'b0;
        tx_committed          = 1'b0;
        bit_idx               = 5'd0;
        bits_rx_cnt           = 0;
        cur_tx_word           = 32'h0000_0000;
        rx_shift              = 32'h0000_0000;
        prev_cs_evt           = 1'b0;
        prev_sclk_evt         = 1'b0;

        rx_word_cnt           = 0;
        cs_assert_cnt         = 0;
        sclk_edge_cnt         = 0;
        abort_cnt             = 0;
        last_active_cs        = `CS_OUT_IDLE;
        last_setup_cycles     = 0;
        last_sclk_high_cycles = 0;
        last_sclk_low_cycles  = 0;
        min_sclk_half_cycles  = 999999;
        max_sclk_half_cycles  = 0;
        last_cs_gap_cycles    = 0;
        min_cs_gap_cycles     = 999999;

        mon_prev_cs           = 1'b0;
        mon_prev_sclk         = 1'b0;
        mon_seen_first_edge   = 1'b0;
        mon_seen_cs_deassert  = 1'b0;
        mon_setup_cnt         = 0;
        mon_sclk_lvl_cnt      = 0;
        mon_cs_gap_cnt        = 0;
    end

    //--------------------------------------------------------------------------
    // 6. BFM SPI Slave (4 SPI Modes, 1-32 bit, Burst Peek-and-Commit)
    //--------------------------------------------------------------------------
    always @(posedge cs_active or negedge cs_active or posedge SCLK_out  or negedge SCLK_out  or negedge PRESETn) begin
        if (!PRESETn) begin
            in_frame      = 1'b0;
            tx_from_q     = 1'b0;
            tx_committed  = 1'b0;
            bit_idx       = 5'd0;
            bits_rx_cnt   = 0;
            cur_tx_word   = 32'h0000_0000;
            rx_shift      = 32'h0000_0000;
            MISO_in      <= 1'b0;
            prev_cs_evt   = 1'b0;
            prev_sclk_evt = (SCLK_out === 1'b1) ? 1'b1 : 1'b0;
        end else begin
            bit cs_rise;
            bit cs_fall;
            bit sclk_rise;
            bit sclk_fall;
            bit is_lead;
            bit is_trail;

            cs_rise   = (cs_active === 1'b1) && (prev_cs_evt !== 1'b1);
            cs_fall   = (cs_active === 1'b0) && (prev_cs_evt === 1'b1);
            sclk_rise = (SCLK_out  === 1'b1) && (prev_sclk_evt === 1'b0);
            sclk_fall = (SCLK_out  === 1'b0) && (prev_sclk_evt === 1'b1);
            is_lead   = (cfg_cpol  ==  1'b0) ? sclk_rise : sclk_fall;
            is_trail  = (cfg_cpol  ==  1'b0) ? sclk_fall : sclk_rise;

            // (a) Bắt đầu chọn chip: khởi tạo khung và đẩy sẵn MSB nếu CPHA = 0
            if (cs_rise) begin
                in_frame     = 1'b1;
                bit_idx      = cfg_data_len;
                bits_rx_cnt  = 0;
                rx_shift     = 32'h0000_0000;
                tx_committed = 1'b0;

                if (cfg_cpha == 1'b0) begin
                    if (tx_q.size() > 0) begin
                        cur_tx_word = tx_q[0];
                        tx_from_q   = 1'b1;
                    end else begin
                        cur_tx_word = cfg_default_tx;
                        tx_from_q   = 1'b0;
                    end
                    MISO_in <= cur_tx_word[cfg_data_len];
                end else begin
                    tx_from_q = 1'b0;
                    MISO_in  <= 1'b0;
                end
            end

            // (b) Xử lý sườn SCLK_out trong lúc đang được chọn chip
            if (in_frame && cs_active && (is_lead || is_trail)) begin
                sclk_edge_cnt++;

                if (cfg_cpha == 1'b0) begin
                    // CPHA = 0: Lấy mẫu tại Leading Edge, Dịch/Chuẩn bị bit tại Trailing Edge
                    if (is_lead) begin
                        if (!tx_committed) begin
                            if (tx_from_q && (tx_q.size() > 0))
                                void'(tx_q.pop_front());
                            tx_committed = 1'b1;
                        end
                        rx_shift[bit_idx] = MOSI_out;
                        bits_rx_cnt++;
                    end else if (is_trail && (bits_rx_cnt > 0)) begin
                        if (bit_idx > 5'd0) begin
                            bit_idx  = bit_idx - 5'd1;
                            MISO_in <= cur_tx_word[bit_idx];
                        end else begin
                            // Hoàn tất 1 khung: lưu vào rx_q và peek dự phòng từ kế tiếp cho Burst
                            rx_q.push_back(mask_by_len(rx_shift, cfg_data_len));
                            rx_word_cnt++;
                            rx_shift     = 32'h0000_0000;
                            bits_rx_cnt  = 0;
                            bit_idx      = cfg_data_len;
                            tx_committed = 1'b0;

                            if (tx_q.size() > 0) begin
                                cur_tx_word = tx_q[0];
                                tx_from_q   = 1'b1;
                            end else begin
                                cur_tx_word = cfg_default_tx;
                                tx_from_q   = 1'b0;
                            end
                            MISO_in <= cur_tx_word[cfg_data_len];
                        end
                    end
                end else begin
                    // CPHA = 1: Dịch/Đẩy bit tại Leading Edge, Lấy mẫu tại Trailing Edge
                    if (is_lead) begin
                        if (!tx_committed) begin
                            if (tx_q.size() > 0)
                                cur_tx_word = tx_q.pop_front();
                            else
                                cur_tx_word = cfg_default_tx;
                            tx_committed = 1'b1;
                        end
                        MISO_in <= cur_tx_word[bit_idx];
                    end else if (is_trail && tx_committed) begin
                        rx_shift[bit_idx] = MOSI_out;
                        bits_rx_cnt++;

                        if (bit_idx > 5'd0) begin
                            bit_idx = bit_idx - 5'd1;
                        end else begin
                            // Hoàn tất 1 khung: lưu vào rx_q, không pop trước cho Burst
                            rx_q.push_back(mask_by_len(rx_shift, cfg_data_len));
                            rx_word_cnt++;
                            rx_shift     = 32'h0000_0000;
                            bits_rx_cnt  = 0;
                            bit_idx      = cfg_data_len;
                            tx_committed = 1'b0;
                        end
                    end
                end
            end

            // (c) Nhả chọn chip: ghi nhận abort nếu đang truyền dở khung, giữ nguyên từ chưa commit
            if (cs_fall) begin
                if (bits_rx_cnt > 0) begin
                    abort_cnt++;
                end
                in_frame     = 1'b0;
                tx_from_q    = 1'b0;
                tx_committed = 1'b0;
                bits_rx_cnt  = 0;
                rx_shift     = 32'h0000_0000;
                MISO_in     <= 1'b0;
            end

            prev_cs_evt   = cs_active;
            prev_sclk_evt = SCLK_out;
        end
    end

    //--------------------------------------------------------------------------
    // 7. Mạch đo thời gian đồng bộ theo PCLK (M_SETUP, T_half SCLK, CS Gap)
    //--------------------------------------------------------------------------
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            mon_prev_cs          <= 1'b0;
            mon_prev_sclk        <= 1'b0;
            mon_seen_first_edge  <= 1'b0;
            mon_seen_cs_deassert <= 1'b0;
            mon_setup_cnt        <= 0;
            mon_sclk_lvl_cnt     <= 0;
            mon_cs_gap_cnt       <= 0;
        end else begin
            if (cs_active) begin
                last_active_cs <= CS_out;

                if (!mon_prev_cs) begin
                    // Sườn bắt đầu chọn chip mới
                    cs_assert_cnt       <= cs_assert_cnt + 1;
                    mon_seen_first_edge <= 1'b0;
                    mon_setup_cnt       <= 1;
                    mon_sclk_lvl_cnt    <= 0;

                    if (mon_seen_cs_deassert) begin
                        last_cs_gap_cycles <= mon_cs_gap_cnt;
                        if (mon_cs_gap_cnt < min_cs_gap_cycles)
                            min_cs_gap_cycles <= mon_cs_gap_cnt;
                    end
                    mon_cs_gap_cnt <= 0;
                end else begin
                    // Đang trong phiên chọn chip
                    if (SCLK_out !== mon_prev_sclk) begin
                        if (!mon_seen_first_edge) begin
                            // Sườn SCLK đầu tiên -> chốt độ rộng pha M_SETUP
                            last_setup_cycles   <= mon_setup_cnt;
                            mon_seen_first_edge <= 1'b1;
                            mon_sclk_lvl_cnt    <= 1;
                        end else begin
                            // Các sườn SCLK tiếp theo -> chốt độ rộng nửa chu kỳ trước đó
                            if (mon_prev_sclk === 1'b1)
                                last_sclk_high_cycles <= mon_sclk_lvl_cnt;
                            else
                                last_sclk_low_cycles  <= mon_sclk_lvl_cnt;

                            if (mon_sclk_lvl_cnt < min_sclk_half_cycles)
                                min_sclk_half_cycles <= mon_sclk_lvl_cnt;
                            if (mon_sclk_lvl_cnt > max_sclk_half_cycles)
                                max_sclk_half_cycles <= mon_sclk_lvl_cnt;

                            mon_sclk_lvl_cnt <= 1;
                        end
                    end else begin
                        if (!mon_seen_first_edge)
                            mon_setup_cnt    <= mon_setup_cnt + 1;
                        else
                            mon_sclk_lvl_cnt <= mon_sclk_lvl_cnt + 1;
                    end
                end
            end else begin
                // Đang nhả chọn chip -> đếm khoảng nghỉ CS_out giữa 2 phiên
                mon_seen_first_edge <= 1'b0;
                mon_setup_cnt       <= 0;
                mon_sclk_lvl_cnt    <= 0;

                if (mon_prev_cs) begin
                    mon_seen_cs_deassert <= 1'b1;
                    mon_cs_gap_cnt       <= 1;
                end else if (mon_seen_cs_deassert) begin
                    mon_cs_gap_cnt <= mon_cs_gap_cnt + 1;
                end
            end

            mon_prev_cs   <= cs_active;
            mon_prev_sclk <= SCLK_out;
        end
    end

    //--------------------------------------------------------------------------
    // 8. Các hàm & tác vụ điều khiển BFM dùng trong các file Big Item
    //--------------------------------------------------------------------------
    task automatic configure (
        input logic        cpol,
        input logic        cpha,
        input logic [4:0]  data_len,
        input bit          any_cs     = 1'b1,
        input logic [1:0]  cs_ch      = 2'b00,
        input logic [31:0] default_tx = 32'h0000_0000
    );
        cfg_cpol       = cpol;
        cfg_cpha       = cpha;
        cfg_data_len   = data_len;
        cfg_any_cs     = any_cs;
        cfg_cs_channel = cs_ch;
        cfg_default_tx = default_tx;
    endtask

    task automatic set_enable(input bit en);
        cfg_enable = en;
        if (!en) begin
            MISO_in = 1'b0;
        end
    endtask

    task automatic clear_queues();
        tx_q.delete();
        rx_q.delete();
    endtask

    task automatic clear_stats();
        rx_word_cnt           = 0;
        cs_assert_cnt         = 0;
        sclk_edge_cnt         = 0;
        abort_cnt             = 0;
        last_active_cs        = `CS_OUT_IDLE;
        last_setup_cycles     = 0;
        last_sclk_high_cycles = 0;
        last_sclk_low_cycles  = 0;
        min_sclk_half_cycles  = 999999;
        max_sclk_half_cycles  = 0;
        last_cs_gap_cycles    = 0;
        min_cs_gap_cycles     = 999999;
        mon_seen_first_edge   = 1'b0;
        mon_seen_cs_deassert  = 1'b0;
        mon_setup_cnt         = 0;
        mon_sclk_lvl_cnt      = 0;
        mon_cs_gap_cnt        = 0;
        mon_prev_cs           = cs_active;
        mon_prev_sclk         = SCLK_out;
    endtask

    task automatic reset_bfm(input bit keep_en = 1'b1);
        clear_queues();
        clear_stats();
        in_frame      = 1'b0;
        tx_from_q     = 1'b0;
        tx_committed  = 1'b0;
        bits_rx_cnt   = 0;
        rx_shift      = 32'h0000_0000;
        MISO_in       = 1'b0;
        cfg_enable    = keep_en;
        prev_cs_evt   = cs_active;
        prev_sclk_evt = (SCLK_out === 1'b1) ? 1'b1 : 1'b0;
    endtask

    task automatic push_tx(input logic [31:0] word);
        tx_q.push_back(word);
    endtask

    function automatic int tx_size();
        return tx_q.size();
    endfunction

    function automatic int rx_size();
        return rx_q.size();
    endfunction

    task automatic pop_rx(output logic [31:0] word);
        if (rx_q.size() == 0) begin
            word = 32'hDEAD_BEEF;
            log_fail("spi_ext_slave_bfm: pop_rx() goi khi rx_q dang rong");
        end else begin
            word = rx_q.pop_front();
        end
    endtask

    task automatic check_rx (
        input string       name,
        input logic [31:0] expected
    );
        logic [31:0] act;
        pop_rx(act);
        check_eq32(name, act, expected);
    endtask

    task automatic wait_rx_words (
        input  int target_cnt,
        input  int timeout_cycles,
        output bit timed_out
    );
        int cyc;
        timed_out = 1'b0;
        cyc       = 0;
        while ((rx_q.size() < target_cnt) && (cyc < timeout_cycles)) begin
            @(posedge PCLK);
            cyc++;
        end
        if (rx_q.size() < target_cnt) begin
            timed_out = 1'b1;
            log_fail($sformatf("spi_ext_slave_bfm TIMEOUT: rx_q.size=%0d < target=%0d sau %0d cyc",
                               rx_q.size(), target_cnt, timeout_cycles));
        end
    endtask

endinterface : spi_ext_slave_bfm