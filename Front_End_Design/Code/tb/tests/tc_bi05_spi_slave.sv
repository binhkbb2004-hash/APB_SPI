//==============================================================================
// File        : tc_bi05_spi_slave.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI05 - SPI Slave & Input Conditioning Directed Testcases
//                 - 1.1: task_bi05_slave_4modes       (4 Modes x 9 DATA_LEN = 36,
//                                                      1-bit pulses, TX empty)
//                 - 2.1: task_bi05_glitch_filter      (1-cyc & 2-cyc glitches on
//                                                      CS_in, SCLK_in, MOSI_in)
//                 - 3.1: task_bi05_slave_burst_txload (Burst K words + K+1 keep,
//                                                      CS pulse with no SCLK)
//                 - 3.2: task_bi05_slave_tcsh_zero    (t_CSH=0 on single, 1-bit
//                                                      & 3-word Burst CPHA=0/1)
//                 - 4.1: task_bi05_slave_abort        (Early CS_in 1/5/15-bit,
//                                                      SPI_EN=0 & ROLE=1 in
//                                                      S_TRANSFER & S_DONE)
// Version     : 12/12/26
//==============================================================================

//==============================================================================
// BI05 - 1.1: All 4 SPI Modes Full-Duplex & Frame Lengths (36 Combinations)
//==============================================================================
task automatic task_bi05_slave_4modes();
    int          mode_i;
    int          len_i;
    int          cpha_i;
    logic        cpol_v;
    logic        cpha_v;
    logic [4:0]  dlen_v;
    logic [31:0] mst_tx_raw;
    logic [31:0] slv_tx_raw;
    logic [31:0] exp_mst_rx;
    logic [31:0] exp_slv_rx;
    logic [31:0] m_rx;
    int          shift_cnt;
    int          sample_cnt;
    int          tx_pop_cnt;
    bit          saved_verbose;

    log_section("BI05-1.1: All 4 SPI Modes Full-Duplex & Frame Lengths (1..32-bit)");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case: Quét đủ 4 Modes x 9 DATA_LEN_SWEEP (1,5,8,13,16,19,24,31,32-bit)
    //     = 36 tổ hợp nhánh Slave trong cg_spi_cfg.cx_role_mode_len
    // -------------------------------------------------------------------------
    saved_verbose = g_verbose;
    g_verbose     = 1'b0;

    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v = mode_i[1];
        cpha_v = mode_i[0];

        // Tắt SPI_EN và ổn định cực tính SCLK_in qua bộ lọc 3/4 trước khi bật Slave
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.set_idle(cpol_v, 12);

        for (len_i = 0; len_i < NUM_DATA_LEN_BINS; len_i++) begin
            dlen_v = DATA_LEN_SWEEP[len_i];

            mst_tx_raw = (32'h96A5_3CF1 ^ ({mode_i[1:0], 29'd0}) ^ (32'(len_i) * 32'h0101_0101)) |
                         (32'h1 << dlen_v);
            slv_tx_raw = (32'h695A_C30E ^ ({mode_i[1:0], 27'd0}) ^ (32'(len_i) * 32'h0202_0202)) |
                         32'h0000_0001;

            exp_slv_rx = mask_by_len(mst_tx_raw, dlen_v);
            exp_mst_rx = mask_by_len(slv_tx_raw, dlen_v);

            cfg_dut_ctrl(dlen_v, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b1);
            apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx_raw);

            spi_m_bfm.configure(cpol_v, cpha_v, dlen_v);
            spi_m_bfm.xfer_single(mst_tx_raw, m_rx, 1'b0);

            check_eq32($sformatf("SLV_M%0d_L%02d_MISO", mode_i, dlen_v + 1), m_rx, exp_mst_rx);
            apb_if.read_check ($sformatf("SLV_M%0d_L%02d_MOSI", mode_i, dlen_v + 1),
                               ADDR32_SPI_RXDATA, exp_slv_rx, 1'b0);
        end
    end

    g_verbose = saved_verbose;
    log_info("Hoan tat quet 36 to hop Slave (4 Modes x 9 DATA_LEN: 1,5,8,13,16,19,24,31,32-bit)");

    // -------------------------------------------------------------------------
    // (b) Corner Case A: Kiểm chứng khung 1-bit (0 xung shift_en, 1 xung sample_en)
    //     ở cả 4 Mode & khung 8-bit ngay sau khung 32-bit 0xFFFF_FFFF (xóa shift_rx)
    // -------------------------------------------------------------------------
    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v     = mode_i[1];
        cpha_v     = mode_i[0];
        shift_cnt  = 0;
        sample_cnt = 0;

        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.set_idle(cpol_v, 12);
        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b1);

        slv_tx_raw = mode_i[0] ? 32'hFFFF_FFFE : 32'hFFFF_FFFF;
        exp_mst_rx = mask_by_len(slv_tx_raw, 5'd0);
        apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx_raw);
        spi_m_bfm.configure(cpol_v, cpha_v, 5'd0);

        begin : blk_slv_1bit_cnt
            fork
                begin
                    forever begin
                        @(posedge u_dut.w_gated_clk);
                        if (u_dut.u_spi_core.w_shift_en  === 1'b1) shift_cnt++;
                        if (u_dut.u_spi_core.w_sample_en === 1'b1) sample_cnt++;
                    end
                end
                begin
                    spi_m_bfm.xfer_single(32'hFFFF_FFFF, m_rx, 1'b0);
                end
            join_any
            disable fork;
        end

        check_int ($sformatf("SLV_1B_M%0d [shift_en=0]",  mode_i), shift_cnt,  0);
        check_int ($sformatf("SLV_1B_M%0d [sample_en=1]", mode_i), sample_cnt, 1);
        check_eq32($sformatf("SLV_1B_M%0d_MISO", mode_i), m_rx, exp_mst_rx);
        apb_if.read_check($sformatf("SLV_1B_M%0d_MOSI", mode_i),
                          ADDR32_SPI_RXDATA, 32'h0000_0001, 1'b0);
    end

    // Khung 32-bit 0xFFFF_FFFF nối ngay khung 8-bit không qua Reset
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.set_idle(1'b0, 12);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FFFF);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd31);
    spi_m_bfm.xfer_single(32'hFFFF_FFFF, m_rx, 1'b0);
    apb_if.read_check("SLV_32B_ALL1_MOSI", ADDR32_SPI_RXDATA, 32'hFFFF_FFFF, 1'b0);

    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FF5A);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd7);
    spi_m_bfm.xfer_single(32'h0000_00A5, m_rx, 1'b0);
    check_eq32("SLV_8B_AFTER_32B_MISO", m_rx, 32'h0000_005A);
    apb_if.read_check("SLV_8B_AFTER_32B_MOSI [RX[31:8]=0]",
                      ADDR32_SPI_RXDATA, 32'h0000_00A5, 1'b0);

    // -------------------------------------------------------------------------
    // (c) Corner Case B: TX_fifo rỗng khi Master ngoài truyền tới (CPHA = 0 & 1)
    //     Kỳ vọng: MISO_out xuất 0x0000_0000, tx_pop = 0, MOSI_in nhận đủ vào RX_fifo
    // -------------------------------------------------------------------------
    for (cpha_i = 0; cpha_i < 2; cpha_i++) begin
        apply_system_reset();
        spi_m_bfm.set_idle(1'b0, 12);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b0, 2'b00, 1'b1);
        check_bit($sformatf("SLV_TXEMP_C%0d_PRE [tx_empty=1]", cpha_i), u_dut.w_tx_empty, 1'b1);

        spi_m_bfm.configure(1'b0, cpha_i[0], 5'd15);
        tx_pop_cnt = 0;

        begin : blk_slv_tx_empty
            fork
                begin
                    forever begin
                        @(posedge PCLK);
                        if (u_dut.w_tx_pop === 1'b1) tx_pop_cnt++;
                    end
                end
                begin
                    spi_m_bfm.xfer_single(32'h0000_A5C3, m_rx, 1'b0);
                end
            join_any
            disable fork;
        end

        check_int ($sformatf("SLV_TXEMP_C%0d [tx_pop=0]", cpha_i), tx_pop_cnt, 0);
        check_eq32($sformatf("SLV_TXEMP_C%0d [MISO=0]",   cpha_i), m_rx, 32'h0000_0000);
        apb_if.read_check($sformatf("SLV_TXEMP_C%0d [MOSI->RX]", cpha_i),
                          ADDR32_SPI_RXDATA, 32'h0000_A5C3, 1'b0);
        check_bit ($sformatf("SLV_TXEMP_C%0d [tx_empty=1]", cpha_i), u_dut.w_tx_empty, 1'b1);
        u_cov.sample_slave_evt(COV_SLV_TX_EMPTY_XFER);
    end
endtask

//==============================================================================
// BI05 - 2.1: Glitch Rejection on CS_in, SCLK_in & MOSI_in (1-cyc & 2-cyc)
//==============================================================================
task automatic task_bi05_glitch_filter();
    int          w;
    int          cpol_i;
    logic [31:0] m_rx;
    bit          saw_busy_err;
    bit          saw_idle_err;
    bit          saw_sclk_edge;
    bit          saw_ones_cnt2;

    log_section("BI05-2.1: Glitch Rejection on CS_in, SCLK_in & MOSI_in (1 & 2 cyc)");

    // -------------------------------------------------------------------------
    // (a) Kênh CS_in: Bơm glitch 1 & 2 chu kỳ ở cả 2 chiều
    //     - 1->0->1 khi rảnh (không kích giả SPI_BUSY / slave_active)
    //     - 0->1->0 khi đang chọn chip (không hủy giả về S_IDLE)
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_m_bfm.set_idle(1'b0, 12);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);

    for (w = 1; w <= 2; w++) begin
        // Chiều 1 -> 0 -> 1 khi CS_in đang nghỉ
        saw_busy_err  = 1'b0;
        saw_ones_cnt2 = 1'b0;
        begin : blk_gl_cs_hi
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if ((u_dut.w_spi_busy === 1'b1) ||
                            (u_dut.u_spi_core.w_cs_in_clean === 1'b0))
                            saw_busy_err = 1'b1;
                        if (u_dut.u_spi_core.u_input_conditioner.cs_ones_cnt === 3'd2)
                            saw_ones_cnt2 = 1'b1;
                    end
                end
                begin
                    spi_m_bfm.inject_cs_glitch(w, 10);
                end
            join_any
            disable fork;
        end
        check_bit($sformatf("GLITCH_CS_%0dC_101 [khong kich gia BUSY]", w), saw_busy_err, 1'b0);
        if (w == 2) check_bit("GLITCH_CS_2C_101 [hit ones_cnt==2]", saw_ones_cnt2, 1'b1);

        // Chiều 0 -> 1 -> 0 khi CS_in đang được chọn (S_TRANSFER)
        spi_m_bfm.assert_cs(12);
        check_bit($sformatf("GLITCH_CS_%0dC_010_PRE [SPI_BUSY=1]", w), u_dut.w_spi_busy, 1'b1);
        saw_idle_err  = 1'b0;
        saw_ones_cnt2 = 1'b0;
        begin : blk_gl_cs_lo
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if ((u_dut.w_spi_busy === 1'b0) ||
                            (u_dut.u_spi_core.w_cs_in_clean === 1'b1))
                            saw_idle_err = 1'b1;
                        if (u_dut.u_spi_core.u_input_conditioner.cs_ones_cnt === 3'd2)
                            saw_ones_cnt2 = 1'b1;
                    end
                end
                begin
                    spi_m_bfm.inject_cs_glitch(w, 10);
                end
            join_any
            disable fork;
        end
        check_bit($sformatf("GLITCH_CS_%0dC_010 [khong huy gia ve IDLE]", w), saw_idle_err, 1'b0);
        if (w == 2) check_bit("GLITCH_CS_2C_010 [hit ones_cnt==2]", saw_ones_cnt2, 1'b1);
        spi_m_bfm.deassert_cs(12);

        if (w == 1) u_cov.sample_slave_evt(COV_SLV_GLITCH_CS_1C);
        else        u_cov.sample_slave_evt(COV_SLV_GLITCH_CS_2C);
    end

    // -------------------------------------------------------------------------
    // (b) Kênh SCLK_in: Bơm glitch 1 & 2 chu kỳ khi đang chọn chip
    //     - CPOL = 0: chiều 0 -> 1 -> 0
    //     - CPOL = 1: chiều 1 -> 0 -> 1
    //     Xác minh không sinh sclk_in_rise / sclk_in_fall giả và s_bit_cnt == 0
    // -------------------------------------------------------------------------
    for (cpol_i = 0; cpol_i < 2; cpol_i++) begin
        apply_system_reset();
        cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, cpol_i[0], 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(cpol_i[0], 1'b0, 5'd7);
        spi_m_bfm.set_idle(cpol_i[0], 12);
        cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, cpol_i[0], 1'b0, 2'b00, 1'b1);

        spi_m_bfm.assert_cs(12);
        for (w = 1; w <= 2; w++) begin
            saw_sclk_edge = 1'b0;
            saw_ones_cnt2 = 1'b0;
            begin : blk_gl_sclk
                fork
                    begin
                        forever begin
                            @(negedge PCLK);
                            if ((u_dut.u_spi_core.w_sclk_in_rise === 1'b1) ||
                                (u_dut.u_spi_core.w_sclk_in_fall === 1'b1))
                                saw_sclk_edge = 1'b1;
                            if (u_dut.u_spi_core.u_input_conditioner.sclk_ones_cnt === 3'd2)
                                saw_ones_cnt2 = 1'b1;
                        end
                    end
                    begin
                        spi_m_bfm.inject_sclk_glitch(w, 10);
                    end
                join_any
                disable fork;
            end
            check_bit($sformatf("GLITCH_SCLK_CPOL%0d_%0dC [khong sinh edge gia]", cpol_i, w),
                      saw_sclk_edge, 1'b0);
            check_int($sformatf("GLITCH_SCLK_CPOL%0d_%0dC [s_bit_cnt=0]", cpol_i, w),
                      int'(u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt), 0);
            if (w == 2)
                check_bit($sformatf("GLITCH_SCLK_CPOL%0d_2C [hit ones_cnt==2]", cpol_i),
                          saw_ones_cnt2, 1'b1);

            if (w == 1) u_cov.sample_slave_evt(COV_SLV_GLITCH_SCLK_1C);
            else        u_cov.sample_slave_evt(COV_SLV_GLITCH_SCLK_2C);
        end
        spi_m_bfm.deassert_cs(12);
    end

    // -------------------------------------------------------------------------
    // (c) Kênh MOSI_in: Bơm glitch 1 & 2 chu kỳ ngay giữa khung 8-bit (0xA5 = 1010_0101)
    //     - Trên bit 1 (bit 7, bit 5): chiều 1 -> 0 -> 1
    //     - Trên bit 0 (bit 6, bit 4): chiều 0 -> 1 -> 0
    //     Xác minh không sai bất kỳ bit nào trên RX_fifo
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_m_bfm.configure(1'b0, 1'b0, 5'd7, 16, 16, 12, 12);
    spi_m_bfm.set_idle(1'b0, 12);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);

    for (w = 1; w <= 2; w++) begin
        // Glitch chiều 1 -> 0 -> 1 trên bit = 1 (bit 7 với w=1, bit 5 với w=2)
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_005A);
        saw_ones_cnt2 = 1'b0;
        begin : blk_gl_mosi_101
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if (u_dut.u_spi_core.u_input_conditioner.mosi_ones_cnt === 3'd2)
                            saw_ones_cnt2 = 1'b1;
                    end
                end
                begin
                    spi_m_bfm.xfer_single_with_mosi_glitch(32'h0000_00A5, m_rx,
                                                            (w == 1) ? 7 : 5, w);
                end
            join_any
            disable fork;
        end
        check_eq32($sformatf("GLITCH_MOSI_%0dC_101_MISO", w), m_rx, 32'h0000_005A);
        apb_if.read_check($sformatf("GLITCH_MOSI_%0dC_101_RX", w),
                          ADDR32_SPI_RXDATA, 32'h0000_00A5, 1'b0);
        if (w == 2) check_bit("GLITCH_MOSI_2C_101 [hit ones_cnt==2]", saw_ones_cnt2, 1'b1);

        // Glitch chiều 0 -> 1 -> 0 trên bit = 0 (bit 6 với w=1, bit 4 với w=2)
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_003C);
        saw_ones_cnt2 = 1'b0;
        begin : blk_gl_mosi_010
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if (u_dut.u_spi_core.u_input_conditioner.mosi_ones_cnt === 3'd2)
                            saw_ones_cnt2 = 1'b1;
                    end
                end
                begin
                    spi_m_bfm.xfer_single_with_mosi_glitch(32'h0000_00A5, m_rx,
                                                            (w == 1) ? 6 : 4, w);
                end
            join_any
            disable fork;
        end
        check_eq32($sformatf("GLITCH_MOSI_%0dC_010_MISO", w), m_rx, 32'h0000_003C);
        apb_if.read_check($sformatf("GLITCH_MOSI_%0dC_010_RX", w),
                          ADDR32_SPI_RXDATA, 32'h0000_00A5, 1'b0);
        if (w == 2) check_bit("GLITCH_MOSI_2C_010 [hit ones_cnt==2]", saw_ones_cnt2, 1'b1);

        if (w == 1) u_cov.sample_slave_evt(COV_SLV_GLITCH_MOSI_1C);
        else        u_cov.sample_slave_evt(COV_SLV_GLITCH_MOSI_2C);
    end
endtask

//==============================================================================
// BI05 - 3.1: Continuous Slave Burst & tx_loaded Preservation
//==============================================================================
task automatic task_bi05_slave_burst_txload();
    int          mode_i;
    int          i;
    logic        cpol_v;
    logic        cpha_v;
    logic [31:0] m_tx_arr[];
    logic [31:0] m_rx_arr[];
    logic [31:0] m_rx_next;
    logic [31:0] slv_tx[0:4]; // K + 1 = 5 words (K = 4 Burst + 1 word dự phòng)

    log_section("BI05-3.1: Continuous Slave Burst & tx_loaded Preservation (K+1 & Empty CS)");

    slv_tx[0] = 32'h0000_1111;
    slv_tx[1] = 32'h0000_2222;
    slv_tx[2] = 32'h0000_3333;
    slv_tx[3] = 32'h0000_4444;
    slv_tx[4] = 32'h0000_9999; // Word thứ K + 1 (phải còn nguyên trong TX_fifo)

    m_tx_arr    = new[4];
    m_tx_arr[0] = 32'h0000_AAAA;
    m_tx_arr[1] = 32'h0000_BBBB;
    m_tx_arr[2] = 32'h0000_CCCC;
    m_tx_arr[3] = 32'h0000_DDDD;

    // -------------------------------------------------------------------------
    // (a) Normal Case + Corner Case A: Burst K = 4 words ở cả 4 Mode (CPHA=0 & 1)
    //     Xác minh word K+1 còn nguyên trong TX_fifo và được phát đầu tiên ở phiên sau
    // -------------------------------------------------------------------------
    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v = mode_i[1];
        cpha_v = mode_i[0];

        apply_system_reset();
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(cpol_v, cpha_v, 5'd15);
        spi_m_bfm.set_idle(cpol_v, 12);

        // Nạp sẵn K + 1 = 5 words vào TX_fifo
        for (i = 0; i < 5; i++) begin
            apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx[i]);
        end
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b1);

        // External Master BFM truyền Burst đúng K = 4 words liên tục (giữ CS_in = 0)
        spi_m_bfm.xfer_burst(m_tx_arr, m_rx_arr, 1'b0);

        for (i = 0; i < 4; i++) begin
            check_eq32($sformatf("SBURST_M%0d_W%0d_MISO", mode_i, i), m_rx_arr[i], slv_tx[i]);
            apb_if.read_check($sformatf("SBURST_M%0d_W%0d_MOSI", mode_i, i),
                              ADDR32_SPI_RXDATA, m_tx_arr[i], 1'b0);
        end

        // Kiểm tra sau khi nhả CS_in=1: word thứ 5 (0x9999) vẫn bảo toàn trong TX_fifo
        check_bit ($sformatf("SBURST_M%0d_KEEP [tx_empty=0]",    mode_i), u_dut.w_tx_empty, 1'b0);
        check_eq32($sformatf("SBURST_M%0d_KEEP [FWFT=W5 0x9999]",mode_i), u_dut.w_tx_data,  slv_tx[4]);
        check_bit ($sformatf("SBURST_M%0d_KEEP [tx_loaded=0]",   mode_i),
                   u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.tx_loaded, 1'b0);
        check_cond($sformatf("SBURST_M%0d_KEEP [s_state=S_IDLE]",mode_i),
                   u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);

        // Corner Case A: Phiên kế tiếp phải nhận ngay word thứ K + 1 (0x9999) đầu tiên
        spi_m_bfm.xfer_single(32'h0000_EEEE, m_rx_next, 1'b0);
        check_eq32($sformatf("SBURST_M%0d_NEXT_W5_MISO", mode_i), m_rx_next, slv_tx[4]);
        apb_if.read_check($sformatf("SBURST_M%0d_NEXT_W5_MOSI", mode_i),
                          ADDR32_SPI_RXDATA, 32'h0000_EEEE, 1'b0);
        check_bit ($sformatf("SBURST_M%0d_NEXT_DONE [tx_empty=1]", mode_i), u_dut.w_tx_empty, 1'b1);

        if (cpha_v == 1'b0) u_cov.sample_slave_evt(COV_SLV_BURST_TXLOAD_C0);
        else                u_cov.sample_slave_evt(COV_SLV_BURST_TXLOAD_C1);
    end

    // -------------------------------------------------------------------------
    // (b) Corner Case B: Master kéo CS_in = 0 rồi nhả lên 1 không phát xung SCLK_in nào
    //     Xác minh word đầu tiên trong TX_fifo không bị rút mất (Commit-on-First-Edge)
    // -------------------------------------------------------------------------
    for (mode_i = 0; mode_i < 2; mode_i++) begin
        apply_system_reset();
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, mode_i[0], 1'b0, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(1'b0, mode_i[0], 5'd15);
        spi_m_bfm.set_idle(1'b0, 12);

        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_BEEF);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, mode_i[0], 1'b0, 1'b0, 2'b00, 1'b1);

        // Kéo CS_in = 0 trong 20 chu kỳ PCLK rồi nhả lên 1 (không có xung SCLK_in)
        spi_m_bfm.pulse_cs_no_sclk(20);

        check_bit ($sformatf("EMPTY_CS_C%0d [tx_empty=0]",  mode_i), u_dut.w_tx_empty, 1'b0);
        check_eq32($sformatf("EMPTY_CS_C%0d [FWFT=0xBEEF]", mode_i), u_dut.w_tx_data,  32'h0000_BEEF);
        check_bit ($sformatf("EMPTY_CS_C%0d [rx_empty=1]",  mode_i), u_dut.u_apb_interface.w_rx_empty, 1'b1);
        check_bit ($sformatf("EMPTY_CS_C%0d [tx_loaded=0]", mode_i),
                   u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.tx_loaded, 1'b0);

        // Phiên truyền thật ngay sau đó vẫn nhận đầy đủ 0xBEEF
        spi_m_bfm.xfer_single(32'h0000_CAFE, m_rx_next, 1'b0);
        check_eq32($sformatf("EMPTY_CS_C%0d_RECOV_MISO", mode_i), m_rx_next, 32'h0000_BEEF);
        apb_if.read_check($sformatf("EMPTY_CS_C%0d_RECOV_MOSI", mode_i),
                          ADDR32_SPI_RXDATA, 32'h0000_CAFE, 1'b0);
    end
endtask

//==============================================================================
// BI05 - 3.2: Zero Hold Time (t_CSH = 0) Last-Frame Protection
//==============================================================================
task automatic task_bi05_slave_tcsh_zero();
    int          mode_i;
    int          i;
    logic        cpol_v;
    logic        cpha_v;
    logic [31:0] m_rx;
    logic [31:0] m_tx_arr[];
    logic [31:0] m_rx_arr[];
    logic [31:0] slv_tx[0:3];
    bit          hit_prio;

    log_section("BI05-3.2: Zero Hold Time (t_CSH = 0) Single, 3-Word Burst & 1-Bit");

    slv_tx[0] = 32'h0000_1357;
    slv_tx[1] = 32'h0000_2468;
    slv_tx[2] = 32'h0000_9BDF;
    slv_tx[3] = 32'h0000_8ACE; // Word dự phòng thứ 4

    m_tx_arr    = new[3];
    m_tx_arr[0] = 32'h0000_A5A5;
    m_tx_arr[1] = 32'h0000_5A5A;
    m_tx_arr[2] = 32'h0000_C397; // Bit LSB = 1 kiểm chứng chốt chuẩn bit cuối khi t_CSH=0

    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v = mode_i[1];
        cpha_v = mode_i[0];

        // ---------------------------------------------------------------------
        // (a) Normal Case: Khung đơn 16-bit với t_CSH = 0 (CS_in lên 1 ngay tại s_trail cuối)
        // ---------------------------------------------------------------------
        apply_system_reset();
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(cpol_v, cpha_v, 5'd15);
        spi_m_bfm.set_idle(cpol_v, 12);

        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_A55A);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b1);

        hit_prio = 1'b0;
        begin : blk_tcsh0_single
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state     === `S_TRANSFER) &&
                            (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_frame_end === 1'b1)        &&
                            (u_dut.u_spi_core.w_slave_active                    === 1'b0)) begin
                            hit_prio = 1'b1;
                        end
                    end
                end
                begin
                    spi_m_bfm.xfer_single(32'h0000_C397, m_rx, 1'b1); // t_csh_zero = 1
                end
            join_any
            disable fork;
        end

        check_bit ($sformatf("TCSH0_S16_M%0d [hit s_frame_end & !slave_active]", mode_i), hit_prio, 1'b1);
        check_eq32($sformatf("TCSH0_S16_M%0d_MISO", mode_i), m_rx, 32'h0000_A55A);
        apb_if.read_check($sformatf("TCSH0_S16_M%0d_MOSI", mode_i),
                          ADDR32_SPI_RXDATA, 32'h0000_C397, 1'b0);
        check_cond($sformatf("TCSH0_S16_M%0d [s_state=S_IDLE]", mode_i),
                   u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);

        // ---------------------------------------------------------------------
        // (b) Corner Case 1: Áp dụng t_CSH = 0 trên khung cuối của gói Burst 3 words
        //     (kèm kiểm chứng word dự phòng thứ 4 bảo toàn trong TX_fifo)
        // ---------------------------------------------------------------------
        for (i = 0; i < 4; i++) begin
            apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx[i]);
        end

        hit_prio = 1'b0;
        begin : blk_tcsh0_burst
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state     === `S_TRANSFER) &&
                            (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_frame_end === 1'b1)        &&
                            (u_dut.u_spi_core.w_slave_active                    === 1'b0)) begin
                            hit_prio = 1'b1;
                        end
                    end
                end
                begin
                    spi_m_bfm.xfer_burst(m_tx_arr, m_rx_arr, 1'b1); // t_csh_zero = 1 ở khung thứ 3
                end
            join_any
            disable fork;
        end

        check_bit($sformatf("TCSH0_B3_M%0d [hit s_frame_end & !slave_active]", mode_i), hit_prio, 1'b1);
        for (i = 0; i < 3; i++) begin
            check_eq32($sformatf("TCSH0_B3_M%0d_W%0d_MISO", mode_i, i), m_rx_arr[i], slv_tx[i]);
            apb_if.read_check($sformatf("TCSH0_B3_M%0d_W%0d_MOSI", mode_i, i),
                              ADDR32_SPI_RXDATA, m_tx_arr[i], 1'b0);
        end
        check_eq32($sformatf("TCSH0_B3_M%0d [bao toan W4]", mode_i), u_dut.w_tx_data, slv_tx[3]);

        // ---------------------------------------------------------------------
        // (c) Corner Case 2: Áp dụng t_CSH = 0 trên khung cực tiểu 1-bit (DATA_LEN = 0)
        // ---------------------------------------------------------------------
        apply_system_reset();
        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(cpol_v, cpha_v, 5'd0);
        spi_m_bfm.set_idle(cpol_v, 12);

        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0001);
        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b0, 2'b00, 1'b1);

        hit_prio = 1'b0;
        begin : blk_tcsh0_1b
            fork
                begin
                    forever begin
                        @(negedge PCLK);
                        if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state     === `S_TRANSFER) &&
                            (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_frame_end === 1'b1)        &&
                            (u_dut.u_spi_core.w_slave_active                    === 1'b0)) begin
                            hit_prio = 1'b1;
                        end
                    end
                end
                begin
                    spi_m_bfm.xfer_single(32'h0000_0001, m_rx, 1'b1);
                end
            join_any
            disable fork;
        end

        check_bit ($sformatf("TCSH0_1B_M%0d [hit s_frame_end & !slave_active]", mode_i), hit_prio, 1'b1);
        check_eq32($sformatf("TCSH0_1B_M%0d_MISO", mode_i), m_rx, 32'h0000_0001);
        apb_if.read_check($sformatf("TCSH0_1B_M%0d_MOSI", mode_i),
                          ADDR32_SPI_RXDATA, 32'h0000_0001, 1'b0);

        if (cpha_v == 1'b0) u_cov.sample_slave_evt(COV_SLV_TCSH0_CPHA0);
        else                u_cov.sample_slave_evt(COV_SLV_TCSH0_CPHA1);
    end
endtask

//==============================================================================
// BI05 - 4.1: Premature CS_in De-assertion & SPI_EN = 0 / ROLE = 1 Mid-Frame
//==============================================================================
bit hit_mid_trail_abort;

task automatic task_bi05_slave_abort();
    int          cpha_i;
    int          k;
    int          abort_bits[0:2];
    logic [31:0] m_rx;
    logic [31:0] m_rx_dummy;
    logic        err;
    bit          hit_sdone_en0;
    bit          hit_sdone_role1;
    int          cyc;

    log_section("BI05-4.1: Premature CS_in De-assertion & SPI_EN=0 / ROLE=1 Mid-Frame");

    // -------------------------------------------------------------------------
    // (a) Normal Case: Master ngoài nhả CS_in = 1 giữa khung 16-bit sau 1, 5 và 15 bit
    //     (Kiểm tra trên cả CPHA = 0 và CPHA = 1, xác minh không đẩy RX & đồng bộ lại MSB)
    // -------------------------------------------------------------------------
    abort_bits[0] = 1;
    abort_bits[1] = 5;
    abort_bits[2] = 15;

    for (cpha_i = 0; cpha_i < 2; cpha_i++) begin
        apply_system_reset();
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b0, 2'b00, 1'b0);
        spi_m_bfm.configure(1'b0, cpha_i[0], 5'd15);
        spi_m_bfm.set_idle(1'b0, 12);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b0, 2'b00, 1'b1);

        for (k = 0; k < 3; k++) begin
            // Nạp từ 1 (sẽ bị hủy giữa chừng sau s_lead #1) & từ 2 (dùng kiểm tra hồi phục)
            apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_DEAD);
            apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_5A50 | k);

            spi_m_bfm.xfer_partial_abort(32'h0000_BEEF, abort_bits[k]);

            check_cond($sformatf("EARLY_CS_C%0d_%02dB [s_state=S_IDLE]",   cpha_i, abort_bits[k]),
                       u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
            check_int ($sformatf("EARLY_CS_C%0d_%02dB [s_bit_cnt=0]",      cpha_i, abort_bits[k]),
                       int'(u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt), 0);
            check_bit ($sformatf("EARLY_CS_C%0d_%02dB [tx_loaded=0]",      cpha_i, abort_bits[k]),
                       u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.tx_loaded, 1'b0);
            check_bit ($sformatf("EARLY_CS_C%0d_%02dB [SPI_BUSY=0]",       cpha_i, abort_bits[k]),
                       u_dut.w_spi_busy, 1'b0);
            check_bit ($sformatf("EARLY_CS_C%0d_%02dB [rx_empty=1]",       cpha_i, abort_bits[k]),
                       u_dut.u_apb_interface.w_rx_empty, 1'b1);

            // Giao dịch hợp lệ ngay sau đó phải đồng bộ lại từ bit MSB
            spi_m_bfm.xfer_single(32'h0000_1230 | k, m_rx, 1'b0);
            check_eq32($sformatf("EARLY_CS_C%0d_%02dB_RECOV_MISO", cpha_i, abort_bits[k]),
                       m_rx, 32'h0000_5A50 | k);
            apb_if.read_check($sformatf("EARLY_CS_C%0d_%02dB_RECOV_MOSI", cpha_i, abort_bits[k]),
                              ADDR32_SPI_RXDATA, 32'h0000_1230 | k, 1'b0);
        end
    end
    u_cov.sample_slave_evt(COV_SLV_PREMATURE_CS);

    // (a2) Hủy CS_in = 1 sớm ngay giữa khung (bit 0 < DATA_LEN) ĐỒNG THỜI tại
    //      sườn s_trail (CPHA = 1) -> xác minh s_sample_en = 0 (không lấy mẫu bit hủy)
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0); // Slave Mode 1 (CPOL=0, CPHA=1)
    spi_m_bfm.configure(1'b0, 1'b1, 5'd7);
    spi_m_bfm.set_idle(1'b0, 12);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b1);

    hit_mid_trail_abort = 1'b0;
    begin : blk_mid_trail_abort
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state     === `S_TRANSFER) &&
                        (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_trail     === 1'b1)        &&
                        (u_dut.u_spi_core.w_slave_active                    === 1'b0)        &&
                        (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_frame_end === 1'b0)        &&
                        (u_dut.u_spi_core.w_sample_en                       === 1'b0)) begin
                        hit_mid_trail_abort = 1'b1;
                    end
                end
            end
            begin
                // Kéo CS_in = 0, phát sườn Leading bit 0, rồi nhả CS_in = 1 ĐỒNG THỜI sườn Trailing bit 0
                spi_m_bfm.assert_cs(12);
                spi_m_bfm.SCLK_in = 1'b1;
                spi_m_bfm.MOSI_in = 1'b1;
                spi_m_bfm.wait_pclk(12);

                spi_m_bfm.SCLK_in = 1'b0; // Trailing edge bit 0 (s_bit_cnt = 0 != 7)
                spi_m_bfm.CS_in   = 1'b1; // Nhả CS_in đồng thời (t_CSH = 0 giữa khung)
                spi_m_bfm.MOSI_in = 1'b0;
                spi_m_bfm.wait_pclk(16);
            end
        join_any
        disable fork;
    end

    check_bit ("EARLY_CS_TRAIL_C1 [hit !slave_active & !s_frame_end -> sample=0]",
               hit_mid_trail_abort, 1'b1);
    check_cond("EARLY_CS_TRAIL_C1 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit ("EARLY_CS_TRAIL_C1 [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);

    // -------------------------------------------------------------------------
    // (b) Corner Case 1: Tắt SPI_EN = 0 khi Slave đang giữa S_TRANSFER
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0, 12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_FFFF);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);

    begin : blk_slv_abort_xfer_en0
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_A5A5, m_rx_dummy, 1'b0);
                wait (1'b0);
            end
            begin
                wait ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state   === `S_TRANSFER) &&
                      (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt >= 5'd5));
                cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
                wait_pclk_cycles(1);
            end
        join_any
        disable fork;
    end
    spi_m_bfm.reset_bus(1'b0);

    check_cond("SLV_ABORT_XFER_EN0 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit ("SLV_ABORT_XFER_EN0 [MISO_out=0]", u_dut.MISO_out,   1'b0);
    check_bit ("SLV_ABORT_XFER_EN0 [SPI_BUSY=0]", u_dut.w_spi_busy, 1'b0);
    check_bit ("SLV_ABORT_XFER_EN0 [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);
    u_cov.sample_sys_evt(COV_SYS_ABORT_S);

    // -------------------------------------------------------------------------
    // (c) Corner Case 2: Tắt SPI_EN = 0 ĐÚNG chu kỳ S_DONE (CPOL = 0, CPHA = 1)
    //     Canh filter_sr_sclk == 4'b1000 ở bit cuối -> APB ACCESS chốt cùng sườn vào S_DONE
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b1, 5'd7, 12, 12, 16, 12);
    spi_m_bfm.set_idle(1'b0, 12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00FF);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b1);

    hit_sdone_en0 = 1'b0;
    begin : blk_slv_abort_sdone_en0
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_005A, m_rx_dummy, 1'b0);
                wait (1'b0);
            end
            begin
                forever begin
                    @(negedge PCLK);
                    if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_DONE) &&
                        (u_dut.w_spi_en === 1'b0)) begin
                        hit_sdone_en0 = 1'b1;
                    end
                end
            end
            begin
                cyc = 0;
                @(posedge PCLK); #1;
                while (!((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state   === `S_TRANSFER) &&
                         (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt === 5'd7)        &&
                         (u_dut.u_spi_core.u_input_conditioner.filter_sr_sclk === 4'b1000)) &&
                       (cyc < DEFAULT_TIMEOUT_CYC)) begin
                    @(posedge PCLK); #1;
                    cyc++;
                end
                apb_if.write(ADDR32_SPI_CTRL,
                             build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0),
                             err, 1'b0, 1'b1);
                wait_pclk_cycles(2);
            end
        join_any
        disable fork;
    end
    spi_m_bfm.reset_bus(1'b0);

    check_bit ("SLV_ABORT_SDONE_EN0 [hit S_DONE & SPI_EN=0]", hit_sdone_en0, 1'b1);
    check_cond("SLV_ABORT_SDONE_EN0 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit ("SLV_ABORT_SDONE_EN0 [MISO_out=0]", u_dut.MISO_out,   1'b0);
    check_bit ("SLV_ABORT_SDONE_EN0 [SPI_BUSY=0]", u_dut.w_spi_busy, 1'b0);
    check_bit ("SLV_ABORT_SDONE_EN0 [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);

    // -------------------------------------------------------------------------
    // (d) Corner Case 3: Đổi trực tiếp ROLE = 0 -> 1 (giữ SPI_EN = 1) giữa S_TRANSFER
    //     và ngay tại S_DONE (TX_fifo chỉ nạp 1 từ nên đã rỗng sau s_lead #1)
    // -------------------------------------------------------------------------
    // 3a. Đổi ROLE = 1 giữa S_TRANSFER
    apply_system_reset();
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0, 12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_FFFF);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);

    begin : blk_slv_abort_xfer_role1
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_C3C3, m_rx_dummy, 1'b0);
                wait (1'b0);
            end
            begin
                wait ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state   === `S_TRANSFER) &&
                      (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt >= 5'd5));
                // Giữ SPI_EN = 1, chuyển trực tiếp sang Master (ROLE = 1)
                cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
                wait_pclk_cycles(1);
            end
        join_any
        disable fork;
    end
    spi_m_bfm.reset_bus(1'b0);

    check_cond("SLV_ABORT_XFER_ROLE1 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit ("SLV_ABORT_XFER_ROLE1 [MISO_out=0]", u_dut.MISO_out,   1'b0);
    check_bit ("SLV_ABORT_XFER_ROLE1 [SPI_BUSY=0]", u_dut.w_spi_busy, 1'b0);
    check_eq4 ("SLV_ABORT_XFER_ROLE1 [CS_out=1111]",u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit ("SLV_ABORT_XFER_ROLE1 [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);

    // 3b. Đổi ROLE = 1 đúng chu kỳ S_DONE (CPOL = 0, CPHA = 1)
    apply_system_reset();
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b1, 5'd7, 12, 12, 16, 12);
    spi_m_bfm.set_idle(1'b0, 12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00FF);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b1);

    hit_sdone_role1 = 1'b0;
    begin : blk_slv_abort_sdone_role1
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_00A5, m_rx_dummy, 1'b0);
                wait (1'b0);
            end
            begin
                forever begin
                    @(negedge PCLK);
                    if ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_DONE) &&
                        (u_dut.w_spi_en === 1'b1) && (u_dut.w_role === 1'b1)) begin
                        hit_sdone_role1 = 1'b1;
                    end
                end
            end
            begin
                cyc = 0;
                @(posedge PCLK); #1;
                while (!((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state   === `S_TRANSFER) &&
                         (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt === 5'd7)        &&
                         (u_dut.u_spi_core.u_input_conditioner.filter_sr_sclk === 4'b1000)) &&
                       (cyc < DEFAULT_TIMEOUT_CYC)) begin
                    @(posedge PCLK); #1;
                    cyc++;
                end
                apb_if.write(ADDR32_SPI_CTRL,
                             build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b1),
                             err, 1'b0, 1'b1);
                wait_pclk_cycles(2);
            end
        join_any
        disable fork;
    end
    spi_m_bfm.reset_bus(1'b0);

    check_bit ("SLV_ABORT_SDONE_ROLE1 [hit S_DONE & ROLE=1]", hit_sdone_role1, 1'b1);
    check_cond("SLV_ABORT_SDONE_ROLE1 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit ("SLV_ABORT_SDONE_ROLE1 [MISO_out=0]", u_dut.MISO_out,   1'b0);
    check_bit ("SLV_ABORT_SDONE_ROLE1 [SPI_BUSY=0]", u_dut.w_spi_busy, 1'b0);
    check_bit ("SLV_ABORT_SDONE_ROLE1 [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);

    // Hồi phục cuối: cấu hình lại Slave và kiểm tra giao dịch song công 16-bit sạch sẽ
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0, 12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_7E3C);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    spi_m_bfm.xfer_single(32'h0000_C3E7, m_rx, 1'b0);
    check_eq32("SLV_ABORT_RECOV_MISO", m_rx, 32'h0000_7E3C);
    apb_if.read_check("SLV_ABORT_RECOV_MOSI", ADDR32_SPI_RXDATA, 32'h0000_C3E7, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 05 (được gọi bởi tb_top.sv khi +TEST=BI05 hoặc ALL)
//==============================================================================
task automatic run_bi05();
    log_banner("BI05: SPI SLAVE & INPUT CONDITIONING");
    task_bi05_slave_4modes();
    task_bi05_glitch_filter();
    task_bi05_slave_burst_txload();
    task_bi05_slave_tcsh_zero();
    task_bi05_slave_abort();
endtask