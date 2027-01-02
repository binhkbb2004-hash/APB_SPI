//==============================================================================
// File        : spi_ext_master_bfm.sv
// Location    : Code/tb/env/
// Project     : APB-SPI Hardware IP
// Description : External SPI Master Bus Functional Model (SystemVerilog interface)
//               supporting all 4 SPI modes (CPOL/CPHA), 1-32 bit frames,
//               continuous Burst transfers, zero hold time (t_CSH = 0) with
//               MOSI_in hold-time compliance, 1/2-cycle glitch injection
//               (CS_in, SCLK_in, MOSI_in), empty CS pulse, and early CS abort
// Version     : 06/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

interface spi_ext_master_bfm (
    input logic PCLK,
    input logic PRESETn
);
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Tín hiệu SPI Master kết nối với các I/O Slave của DUT APB_SPI_top
    //--------------------------------------------------------------------------
    logic SCLK_in;          // Master BFM -> DUT Slave
    logic CS_in;            // Master BFM -> DUT Slave (active-low)
    logic MOSI_in;          // Master BFM -> DUT Slave
    logic MISO_out;         // DUT Slave  -> Master BFM

    //--------------------------------------------------------------------------
    // 2. Tham số cấu hình của SPI Master BFM
    //--------------------------------------------------------------------------
    logic       cfg_cpol;           // Cực tính SCLK_in khi rảnh (0 hoặc 1)
    logic       cfg_cpha;           // Pha lấy mẫu / dịch dữ liệu (0 hoặc 1)
    logic [4:0] cfg_data_len;       // Độ dài khung N-1 (0 -> 31 tương ứng 1 -> 32 bit)
    int         cfg_half_period;    // Nửa chu kỳ SCLK_in tính theo PCLK (>= 10, mặc định 12)
    int         cfg_setup_cycles;   // Thời gian chờ từ lúc kéo thấp CS_in đến khung đầu
    int         cfg_hold_cycles;    // Thời gian giữ CS_in thấp sau sườn s_trail cuối
    int         cfg_flush_cycles;   // Thời gian chờ pipeline input_conditioner (~6 cyc) đẩy xong RX

    //--------------------------------------------------------------------------
    // 3. Bộ đếm thống kê giao dịch & sự kiện lỗi chủ động
    //--------------------------------------------------------------------------
    int         xfer_word_cnt;
    int         glitch_inject_cnt;
    int         abort_inject_cnt;

    // Khởi tạo trạng thái ban đầu
    initial begin
        SCLK_in           = 1'b0;
        CS_in             = 1'b1;
        MOSI_in           = 1'b0;

        cfg_cpol          = 1'b0;
        cfg_cpha          = 1'b0;
        cfg_data_len      = `RST_DATA_LEN;
        cfg_half_period   = SLAVE_SCLK_HALF_DEF; // 12 chu kỳ PCLK (~2.08 MHz)
        cfg_setup_cycles  = SLAVE_SCLK_HALF_DEF;
        cfg_hold_cycles   = SLAVE_SCLK_HALF_DEF;
        cfg_flush_cycles  = 12;

        xfer_word_cnt     = 0;
        glitch_inject_cnt = 0;
        abort_inject_cnt  = 0;
    end

    //--------------------------------------------------------------------------
    // 4. Task cấu hình, chờ chu kỳ và điều khiển đường dây
    //--------------------------------------------------------------------------
    task automatic wait_pclk(input int num_cycles);
        if (num_cycles > 0) begin
            repeat (num_cycles) @(posedge PCLK);
            #1;
        end
    endtask

    task automatic configure (
        input logic       cpol,
        input logic       cpha,
        input logic [4:0] data_len,
        input int         half_period  = SLAVE_SCLK_HALF_DEF,
        input int         setup_cycles = SLAVE_SCLK_HALF_DEF,
        input int         hold_cycles  = SLAVE_SCLK_HALF_DEF,
        input int         flush_cycles = 12
    );
        cfg_cpol         = cpol;
        cfg_cpha         = cpha;
        cfg_data_len     = data_len;
        cfg_half_period  = (half_period  < 8) ? 8  : half_period;
        cfg_setup_cycles = (setup_cycles < 8) ? 8  : setup_cycles;
        cfg_hold_cycles  = (hold_cycles  < 1) ? 1  : hold_cycles;
        cfg_flush_cycles = (flush_cycles < 8) ? 8  : flush_cycles;
    endtask

    // Đưa bus Slave về trạng thái nghỉ đúng cực tính CPOL và chờ bộ lọc 3/4 ổn định
    task automatic set_idle (
        input logic cpol,
        input int   settle_cycles = 12
    );
        @(posedge PCLK); #1;
        cfg_cpol = cpol;
        CS_in    = 1'b1;
        SCLK_in  = cpol;
        MOSI_in  = 1'b0;
        wait_pclk(settle_cycles);
    endtask

    task automatic reset_bus(input logic cpol = 1'b0);
        cfg_cpol = cpol;
        CS_in    = 1'b1;
        SCLK_in  = cpol;
        MOSI_in  = 1'b0;
    endtask

    task automatic clear_stats();
        xfer_word_cnt     = 0;
        glitch_inject_cnt = 0;
        abort_inject_cnt  = 0;
    endtask

    // Điều khiển chân CS_in (dùng khi test cần bơm nhiễu giữa các pha)
    task automatic assert_cs(input int wait_cycles = -1);
        int w;
        w = (wait_cycles < 0) ? cfg_setup_cycles : wait_cycles;
        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        wait_pclk(w);
    endtask

    task automatic deassert_cs(input int wait_cycles = -1);
        int w;
        w = (wait_cycles < 0) ? cfg_flush_cycles : wait_cycles;
        @(posedge PCLK); #1;
        CS_in   = 1'b1;
        SCLK_in = cfg_cpol;
        MOSI_in = 1'b0;
        wait_pclk(w);
    endtask

    //--------------------------------------------------------------------------
    // 5. Task truyền 1 khung 1 -> 32 bit (dùng chung cho Single, Burst & t_CSH = 0)
    //    - release_cs_on_trail = 1: chỉ nhả CS_in = 1 ngay tại sườn s_trail cuối
    //      cùng của khung (t_CSH = 0); giữ nguyên MOSI_in để đảm bảo hold-time
    //      tối thiểu 20 ns quanh sườn lấy mẫu CPHA = 1
    //--------------------------------------------------------------------------
    task automatic xfer_word_raw (
        input  logic [31:0] tx_word,
        output logic [31:0] rx_word,
        input  bit          release_cs_on_trail = 1'b0
    );
        int          b;
        logic [31:0] rx_acc;
        bit          is_last_bit;

        rx_acc = 32'h0000_0000;

        if (cfg_cpha == 1'b0) begin
            // CPHA = 0: Đặt MOSI trước Leading Edge -> Lấy mẫu MISO -> Leading -> Trailing
            for (b = cfg_data_len; b >= 0; b--) begin
                is_last_bit = (b == 0);
                MOSI_in     = tx_word[b];

                wait_pclk(cfg_half_period);
                rx_acc[b] = MISO_out;
                SCLK_in   = ~cfg_cpol;          // Leading Edge (Slave lấy mẫu MOSI_in)

                wait_pclk(cfg_half_period);
                SCLK_in   = cfg_cpol;           // Trailing Edge (Slave dịch bit kế / kết thúc khung)
                if (release_cs_on_trail && is_last_bit) begin
                    CS_in = 1'b1;               // Nhả CS_in tại s_trail cuối (t_CSH = 0)
                end
            end
        end else begin
            // CPHA = 1: Leading Edge + đặt MOSI -> Lấy mẫu MISO -> Trailing Edge
            for (b = cfg_data_len; b >= 0; b--) begin
                is_last_bit = (b == 0);
                SCLK_in     = ~cfg_cpol;        // Leading Edge (Slave xuất MISO_out)
                MOSI_in     = tx_word[b];

                wait_pclk(cfg_half_period);
                rx_acc[b] = MISO_out;
                SCLK_in   = cfg_cpol;           // Trailing Edge (Slave lấy mẫu MOSI_in)
                if (release_cs_on_trail && is_last_bit) begin
                    CS_in = 1'b1;               // Nhả CS_in tại s_trail cuối (t_CSH = 0), giữ MOSI_in
                end else begin
                    wait_pclk(cfg_half_period);
                end
            end
        end

        rx_word = mask_by_len(rx_acc, cfg_data_len);
        xfer_word_cnt++;
    endtask

    //--------------------------------------------------------------------------
    // 6. Task giao dịch Single Word và giao dịch liên tục (Burst)
    //--------------------------------------------------------------------------
    task automatic xfer_single (
        input  logic [31:0] tx_word,
        output logic [31:0] rx_word,
        input  bit          t_csh_zero = 1'b0
    );
        // Kéo thấp CS_in và chờ setup (với CPHA=0, bit đầu đã chờ thêm 1 nửa chu kỳ)
        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        if (cfg_cpha == 1'b0) begin
            MOSI_in = tx_word[cfg_data_len];
            if (cfg_setup_cycles > cfg_half_period)
                wait_pclk(cfg_setup_cycles - cfg_half_period);
        end else begin
            wait_pclk(cfg_setup_cycles);
        end

        xfer_word_raw(tx_word, rx_word, t_csh_zero);

        if (t_csh_zero) begin
            // Giữ MOSI_in ổn định 2 chu kỳ PCLK (40 ns >= 20 ns spec) sau sườn s_trail cuối
            wait_pclk(2);
            MOSI_in = 1'b0;
            wait_pclk((cfg_flush_cycles > 2) ? (cfg_flush_cycles - 2) : 6);
        end else begin
            wait_pclk(cfg_hold_cycles);
            CS_in   = 1'b1;
            MOSI_in = 1'b0;
            wait_pclk(cfg_flush_cycles);
        end
    endtask

    task automatic xfer_burst (
        input  logic [31:0] tx_words[],
        output logic [31:0] rx_words[],
        input  bit          t_csh_zero = 1'b0
    );
        int          idx;
        int          n_words;
        logic [31:0] rx_tmp;
        bit          do_tcsh0;

        n_words  = tx_words.size();
        rx_words = new[n_words];
        if (n_words == 0) return;

        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        if (cfg_cpha == 1'b0) begin
            MOSI_in = tx_words[0][cfg_data_len];
            if (cfg_setup_cycles > cfg_half_period)
                wait_pclk(cfg_setup_cycles - cfg_half_period);
        end else begin
            wait_pclk(cfg_setup_cycles);
        end

        for (idx = 0; idx < n_words; idx++) begin
            do_tcsh0 = t_csh_zero && (idx == (n_words - 1));
            xfer_word_raw(tx_words[idx], rx_tmp, do_tcsh0);
            rx_words[idx] = rx_tmp;
        end

        if (t_csh_zero) begin
            // Giữ MOSI_in ổn định 2 chu kỳ PCLK (40 ns >= 20 ns spec) sau sườn s_trail cuối
            wait_pclk(2);
            MOSI_in = 1'b0;
            wait_pclk((cfg_flush_cycles > 2) ? (cfg_flush_cycles - 2) : 6);
        end else begin
            wait_pclk(cfg_hold_cycles);
            CS_in   = 1'b1;
            MOSI_in = 1'b0;
            wait_pclk(cfg_flush_cycles);
        end
    endtask

    //--------------------------------------------------------------------------
    // 7. Các Task kiểm thử Corner Cases
    //--------------------------------------------------------------------------

    // (a) Bơm xung glitch độ rộng 1 hoặc 2 chu kỳ PCLK trên CS_in (cả 1->0->1 và 0->1->0)
    task automatic inject_cs_glitch (
        input int width_cycles,
        input int settle_cycles = 10
    );
        logic orig;
        @(posedge PCLK); #1;
        orig  = CS_in;
        CS_in = ~orig;
        wait_pclk(width_cycles);
        CS_in = orig;
        glitch_inject_cnt++;
        wait_pclk(settle_cycles);
    endtask

    // (b) Bơm xung glitch độ rộng 1 hoặc 2 chu kỳ PCLK trên SCLK_in
    task automatic inject_sclk_glitch (
        input int width_cycles,
        input int settle_cycles = 10
    );
        logic orig;
        @(posedge PCLK); #1;
        orig    = SCLK_in;
        SCLK_in = ~orig;
        wait_pclk(width_cycles);
        SCLK_in = orig;
        glitch_inject_cnt++;
        wait_pclk(settle_cycles);
    endtask

    // (c) Bơm xung glitch độ rộng 1 hoặc 2 chu kỳ PCLK trên MOSI_in
    task automatic inject_mosi_glitch (
        input int width_cycles,
        input int settle_cycles = 10
    );
        logic orig;
        @(posedge PCLK); #1;
        orig    = MOSI_in;
        MOSI_in = ~orig;
        wait_pclk(width_cycles);
        MOSI_in = orig;
        glitch_inject_cnt++;
        wait_pclk(settle_cycles);
    endtask

    // (d) Truyền 1 khung có chủ động bơm nhiễu 1-2 chu kỳ trên MOSI_in ngay giữa bit
    //     (pre_w = 5 đảm bảo bộ lọc 3/4 chốt ổn định bit mới trước khi gặp xung glitch)
    task automatic xfer_single_with_mosi_glitch (
        input  logic [31:0] tx_word,
        output logic [31:0] rx_word,
        input  int          glitch_bit_idx,
        input  int          glitch_width
    );
        int          b;
        int          half_use;
        int          pre_w;
        int          post_w;
        logic [31:0] rx_acc;

        // Đảm bảo đủ 5 chu kỳ chốt trước glitch và >= 7 chu kỳ hồi phục sau glitch
        half_use = (cfg_half_period < (glitch_width + 12)) ? (glitch_width + 12) : cfg_half_period;
        pre_w    = 5;
        post_w   = half_use - pre_w - glitch_width;
        rx_acc   = 32'h0000_0000;

        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        if (cfg_cpha == 1'b0) begin
            MOSI_in = tx_word[cfg_data_len];
            if (cfg_setup_cycles > half_use)
                wait_pclk(cfg_setup_cycles - half_use);
        end else begin
            wait_pclk(cfg_setup_cycles);
        end

        if (cfg_cpha == 1'b0) begin
            for (b = cfg_data_len; b >= 0; b--) begin
                MOSI_in = tx_word[b];
                if (b == glitch_bit_idx) begin
                    wait_pclk(pre_w);
                    MOSI_in = ~tx_word[b];
                    wait_pclk(glitch_width);
                    MOSI_in = tx_word[b];
                    glitch_inject_cnt++;
                    wait_pclk(post_w);
                end else begin
                    wait_pclk(half_use);
                end
                rx_acc[b] = MISO_out;
                SCLK_in   = ~cfg_cpol;
                wait_pclk(half_use);
                SCLK_in   = cfg_cpol;
            end
        end else begin
            for (b = cfg_data_len; b >= 0; b--) begin
                SCLK_in = ~cfg_cpol;
                MOSI_in = tx_word[b];
                if (b == glitch_bit_idx) begin
                    wait_pclk(pre_w);
                    MOSI_in = ~tx_word[b];
                    wait_pclk(glitch_width);
                    MOSI_in = tx_word[b];
                    glitch_inject_cnt++;
                    wait_pclk(post_w);
                end else begin
                    wait_pclk(half_use);
                end
                rx_acc[b] = MISO_out;
                SCLK_in   = cfg_cpol;
                wait_pclk(half_use);
            end
        end

        wait_pclk(cfg_hold_cycles);
        CS_in   = 1'b1;
        MOSI_in = 1'b0;
        wait_pclk(cfg_flush_cycles);

        rx_word = mask_by_len(rx_acc, cfg_data_len);
        xfer_word_cnt++;
    endtask

    // (e) Kéo CS_in = 0 rồi nhả lên 1 mà không phát xung SCLK_in nào
    task automatic pulse_cs_no_sclk(input int active_cycles = 16);
        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        wait_pclk(active_cycles);
        CS_in   = 1'b1;
        wait_pclk(cfg_flush_cycles);
    endtask

    // (f) Hủy khung sớm: chỉ phát num_bits_to_send bit rồi nhả CS_in = 1 giữa khung
    task automatic xfer_partial_abort (
        input logic [31:0] tx_word,
        input int          num_bits_to_send
    );
        int k;
        int b;

        @(posedge PCLK); #1;
        SCLK_in = cfg_cpol;
        CS_in   = 1'b0;
        wait_pclk(cfg_setup_cycles);

        for (k = 0; k < num_bits_to_send; k++) begin
            b = cfg_data_len - k;
            if (b < 0) b = 0;

            if (cfg_cpha == 1'b0) begin
                MOSI_in = tx_word[b];
                wait_pclk(cfg_half_period);
                SCLK_in = ~cfg_cpol;
                wait_pclk(cfg_half_period);
                SCLK_in = cfg_cpol;
            end else begin
                SCLK_in = ~cfg_cpol;
                MOSI_in = tx_word[b];
                wait_pclk(cfg_half_period);
                SCLK_in = cfg_cpol;
                wait_pclk(cfg_half_period);
            end
        end

        // Nhả CS_in sớm khi chưa đủ DATA_LEN + 1 bit
        wait_pclk(cfg_hold_cycles);
        CS_in   = 1'b1;
        SCLK_in = cfg_cpol;
        MOSI_in = 1'b0;
        abort_inject_cnt++;
        wait_pclk(cfg_flush_cycles);
    endtask

endinterface : spi_ext_master_bfm