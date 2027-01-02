//==============================================================================
// File        : tc_bi06_sys_stress.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI06 - System Integration & Coverage Closure Directed Testcases
//                 - 1.1: task_bi06_streaming_apb_spi     (40-word continuous
//                                                         Master 6.25MHz & Slave
//                                                         streaming + IRQ + APB
//                                                         interleaved R/W)
//                 - 2.1: task_bi06_dynamic_role_switch   (Master M0 32b CS0 ->
//                                                         Slave M3 16b ->
//                                                         Master M2 8b CS3 ->
//                                                         Slave M1 24b, no reset
//                                                         + ICG off/on between)
//                 - 3.1: task_bi06_toggle_branch_closure (DIVISOR=16'h8001 1-bit,
//                                                         symmetric 32b patterns,
//                                                         m_gap_cnt=16'hFFFF sat)
// Version     : 13/12/26
//==============================================================================

//------------------------------------------------------------------------------
// Helper nội bộ: Kiểm tra gated_clk hoàn toàn đóng băng ở mức 0 trong N chu kỳ
//------------------------------------------------------------------------------
task automatic bi06_check_gated_clk_frozen(input string tag, input int num_cycles);
    int c;
    bit seen_high;
    seen_high = 1'b0;

    for (c = 0; c < num_cycles; c++) begin
        @(posedge PCLK); #4;
        if (u_dut.u_clk_gating.gated_clk !== 1'b0) seen_high = 1'b1;
        @(negedge PCLK); #4;
        if (u_dut.u_clk_gating.gated_clk !== 1'b0) seen_high = 1'b1;
    end
    check_bit({tag, " [gated_clk frozen at 0]"}, seen_high, 1'b0);
endtask

//==============================================================================
// BI06 - 1.1: Continuous Streaming > 16 Words (On-the-Fly Refill/Drain)
//==============================================================================
task automatic task_bi06_streaming_apb_spi();
    localparam int STREAM_LEN = 40; // Vượt 2.5 lần dung lượng FIFO 16-word

    int          i;
    int          tx_sent;
    int          rx_got;
    int          apb_interleave_cnt;
    int          guard_cnt;
    int          ovr_err_cnt;
    logic [31:0] ctrl_exp;
    logic [31:0] baud_exp;
    logic [31:0] st;
    logic [31:0] rd_val;
    logic [31:0] mst_tx[0:STREAM_LEN-1];
    logic [31:0] slv_tx[0:STREAM_LEN-1];
    logic [31:0] m_tx_arr[];
    logic [31:0] m_rx_arr[];
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI06-1.1: Continuous Streaming 40 Words (Master 6.25MHz & Slave + Interleaved APB)");

    // Tạo mảng 40 từ dữ liệu 16-bit đối xứng / tăng dần
    for (i = 0; i < STREAM_LEN; i++) begin
        mst_tx[i] = 32'h0000_A000 | ((i & 8'hFF) << 4) | (i[3:0] ^ 4'h5);
        slv_tx[i] = 32'h0000_5000 | ((i & 8'hFF) << 4) | (i[3:0] ^ 4'hA);
    end

    // -------------------------------------------------------------------------
    // (a) Master Streaming 40 words ở tốc độ tối đa 6.25 MHz (DIVISOR = 4)
    //     Nạp/rút song song bằng spi_irq (RX_INT_EN=1) xen kẽ đọc CTRL/BAUD/STATUS
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < STREAM_LEN; i++) begin
        spi_s_bfm.push_tx(slv_tx[i]);
    end

    baud_exp = 32'h0000_0004;
    ctrl_exp = build_ctrl(5'd15, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0); // SPI_EN=0 để nạp đệm đầu

    // Nạp sẵn 8 word mở đầu vào TX_fifo rồi bật SPI_EN = 1 để bắt đầu Burst liên tục
    for (i = 0; i < 8; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx[i]);
    end
    apb_if.write_ok(ADDR32_SPI_CTRL, ctrl_exp);

    tx_sent            = 8;
    rx_got             = 0;
    apb_interleave_cnt = 0;
    ovr_err_cnt        = 0;
    guard_cnt          = 0;

    saved_verbose = g_verbose;
    g_verbose     = 1'b0;

    while (((tx_sent < STREAM_LEN) || (rx_got < STREAM_LEN)) && (guard_cnt < 50000)) begin
        guard_cnt++;

        // 1. Đọc SPI_STATUS để giám sát cờ FIFO & đảm bảo không tràn RX_OVERRUN
        apb_if.read_status(st);
        if (st[`STAT_RX_OVR_BIT] !== 1'b0) ovr_err_cnt++;

        // 2. Corner Case: Chèn đọc SPI_CTRL và SPI_BAUD xen kẽ ngay trong lúc Burst chạy
        if (guard_cnt[0] == 1'b0) begin
            apb_if.read_check("STRM_M_INTLV_CTRL", ADDR32_SPI_CTRL, ctrl_exp, 1'b0);
        end else begin
            apb_if.read_check("STRM_M_INTLV_BAUD", ADDR32_SPI_BAUD, baud_exp, 1'b0);
        end
        apb_interleave_cnt++;

        // 3. Nạp nối tiếp TXDATA khi TX_fifo còn chỗ trống (giữ Burst không đứt quãng)
        if ((tx_sent < STREAM_LEN) && (st[`STAT_TX_FULL_BIT] === 1'b0)) begin
            apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx[tx_sent]);
            tx_sent++;
        end

        // 4. Rút RXDATA ngay khi spi_irq bật (RX_INT_EN = 1 & RX_EMPTY = 0)
        if ((rx_got < STREAM_LEN) && (spi_irq === 1'b1)) begin
            apb_if.read_check($sformatf("STRM_M_RX_%02d", rx_got),
                              ADDR32_SPI_RXDATA, slv_tx[rx_got], 1'b0);
            rx_got++;
        end
    end

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    // Kiểm tra trọn vẹn 40 word ở phía External Slave BFM
    for (i = 0; i < STREAM_LEN; i++) begin
        spi_s_bfm.check_rx($sformatf("STRM_M_SLV_%02d", i), mst_tx[i]);
    end
    g_verbose = saved_verbose;

    check_int("STRM_M [tx_sent = 40]",                   tx_sent,                 STREAM_LEN);
    check_int("STRM_M [rx_got  = 40]",                   rx_got,                  STREAM_LEN);
    check_int("STRM_M [RX_OVERRUN = 0]",                 ovr_err_cnt,             0);
    check_int("STRM_M [Burst lien tuc cs_assert_cnt=1]", spi_s_bfm.cs_assert_cnt, 1);
    check_bit("STRM_M [TX_EMPTY=1 sau khi xong]",        u_dut.w_tx_empty,        1'b1);
    check_bit("STRM_M [RX_EMPTY=1 sau khi xong]",        u_dut.u_apb_interface.w_rx_empty, 1'b1);
    check_bit("STRM_M [spi_irq=0 sau khi xong]",         spi_irq,                 1'b0);
    check_cond("STRM_M [chen doc APB xen ke > 40 lan]",  apb_interleave_cnt > 40,
               $sformatf("apb_interleave_cnt=%0d", apb_interleave_cnt));
    u_cov.sample_sys_evt(COV_SYS_STREAM_M);

    // -------------------------------------------------------------------------
    // (b) Slave Streaming 40 words liên tục (External Master Burst giữ CS_in = 0)
    //     CPU nạp TXDATA / rút RXDATA theo spi_irq xen kẽ đọc CTRL/BAUD/STATUS
    // -------------------------------------------------------------------------
    apply_system_reset();
    m_tx_arr = new[STREAM_LEN];
    for (i = 0; i < STREAM_LEN; i++) begin
        m_tx_arr[i] = mst_tx[i];
    end

    baud_exp = 32'h0000_0008; // Giá trị tham chiếu dùng kiểm tra đọc xen kẽ SPI_BAUD
    ctrl_exp = build_ctrl(5'd15, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    cfg_dut_baud(16'd8);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);

    spi_m_bfm.configure(1'b0, 1'b0, 5'd15, 12, 12, 12, 14);
    spi_m_bfm.set_idle(1'b0, 12);

    // Nạp sẵn 8 word đầu vào TX_fifo Slave rồi bật SPI_EN = 1 (RX_INT_EN = 1)
    for (i = 0; i < 8; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx[i]);
    end
    apb_if.write_ok(ADDR32_SPI_CTRL, ctrl_exp);

    tx_sent            = 8;
    rx_got             = 0;
    apb_interleave_cnt = 0;
    ovr_err_cnt        = 0;
    guard_cnt          = 0;

    g_verbose = 1'b0;
    begin : blk_slv_stream
        fork
            begin
                // Nhánh 1: External Master BFM phát Burst 40 words không nhả CS_in
                spi_m_bfm.xfer_burst(m_tx_arr, m_rx_arr, 1'b0);
            end
            begin
                // Nhánh 2: CPU APB song song nạp TXDATA, rút RXDATA qua spi_irq & đọc xen kẽ
                while (((tx_sent < STREAM_LEN) || (rx_got < STREAM_LEN)) && (guard_cnt < 100000)) begin
                    guard_cnt++;

                    apb_if.read_status(st);
                    if (st[`STAT_RX_OVR_BIT] !== 1'b0) ovr_err_cnt++;

                    if (guard_cnt[0] == 1'b0) begin
                        apb_if.read_check("STRM_S_INTLV_CTRL", ADDR32_SPI_CTRL, ctrl_exp, 1'b0);
                    end else begin
                        apb_if.read_check("STRM_S_INTLV_BAUD", ADDR32_SPI_BAUD, baud_exp, 1'b0);
                    end
                    apb_interleave_cnt++;

                    if ((tx_sent < STREAM_LEN) && (st[`STAT_TX_FULL_BIT] === 1'b0)) begin
                        apb_if.write_ok(ADDR32_SPI_TXDATA, slv_tx[tx_sent]);
                        tx_sent++;
                    end

                    if ((rx_got < STREAM_LEN) && (spi_irq === 1'b1)) begin
                        apb_if.read_check($sformatf("STRM_S_RX_%02d", rx_got),
                                          ADDR32_SPI_RXDATA, m_tx_arr[rx_got], 1'b0);
                        rx_got++;
                    end
                end
            end
        join
    end

    // Kiểm tra trọn vẹn 40 word phản hồi MISO_out ở phía External Master BFM
    for (i = 0; i < STREAM_LEN; i++) begin
        check_eq32($sformatf("STRM_S_MISO_%02d", i), m_rx_arr[i], slv_tx[i]);
    end
    g_verbose = saved_verbose;

    check_int("STRM_S [tx_sent = 40]",                  tx_sent,            STREAM_LEN);
    check_int("STRM_S [rx_got  = 40]",                  rx_got,             STREAM_LEN);
    check_int("STRM_S [RX_OVERRUN = 0]",                ovr_err_cnt,        0);
    check_bit("STRM_S [TX_EMPTY=1 sau khi xong]",       u_dut.w_tx_empty,   1'b1);
    check_bit("STRM_S [RX_EMPTY=1 sau khi xong]",       u_dut.u_apb_interface.w_rx_empty, 1'b1);
    check_bit("STRM_S [SPI_BUSY=0 sau khi xong]",       u_dut.w_spi_busy,   1'b0);
    check_bit("STRM_S [spi_irq=0 sau khi xong]",        spi_irq,            1'b0);
    check_cond("STRM_S [chen doc APB xen ke > 40 lan]", apb_interleave_cnt > 40,
               $sformatf("apb_interleave_cnt=%0d", apb_interleave_cnt));
    u_cov.sample_sys_evt(COV_SYS_STREAM_S);
endtask

//==============================================================================
// BI06 - 2.1: Runtime Mode Switching (Master <-> Slave) Without Reset + ICG Off/On
//==============================================================================
task automatic task_bi06_dynamic_role_switch();
    logic [31:0] m_tx_2w[];
    logic [31:0] m_rx_2w[];
    bit          to_flag;

    log_section("BI06-2.1: Runtime Mode Switching (M0 32b CS0 -> S3 16b -> M2 8b CS3 -> S1 24b) + ICG");
    // Chỉ Reset cứng DUY NHẤT 1 lần trước khi vào chuỗi chuyển đổi động 4 bước
    apply_system_reset();
    cfg_dut_baud(16'd4);

    // -------------------------------------------------------------------------
    // Bước 1: Master Mode 0 (CPOL=0, CPHA=0), 32-bit, CS0 (4'b1110)
    // -------------------------------------------------------------------------
    spi_m_bfm.set_idle(1'b0, 12);
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd31, 1'b0, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h1357_9BDF);
    spi_s_bfm.push_tx(32'h2468_ACE0);

    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hDEAD_BEEF);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hCAFE_BABE);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_eq4 ("DYN_S1_M0_32B [CS0=1110]",    spi_s_bfm.last_active_cs, `CS_OUT_SLAVE0);
    check_eq4 ("DYN_S1_M0_32B [CS idle]",     u_dut.CS_out,             `CS_OUT_IDLE);
    check_bit ("DYN_S1_M0_32B [MISO_out=0]",  u_dut.MISO_out,           1'b0);
    spi_s_bfm.check_rx("DYN_S1_M0_32B_W0_MOSI", 32'hDEAD_BEEF);
    spi_s_bfm.check_rx("DYN_S1_M0_32B_W1_MOSI", 32'hCAFE_BABE);
    apb_if.read_check ("DYN_S1_M0_32B_W0_MISO", ADDR32_SPI_RXDATA, 32'h1357_9BDF, 1'b0);
    apb_if.read_check ("DYN_S1_M0_32B_W1_MISO", ADDR32_SPI_RXDATA, 32'h2468_ACE0, 1'b0);

    // Chuyển tiếp 1 (M -> S): Tắt đồng thời SPI_EN = 0 & CLK_GATE_EN = 0 (kiểm tra ICG off)
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(2); // 1 chu kỳ dọn dẹp spi_en_d1 + chốt latch mức 0
    bi06_check_gated_clk_frozen("DYN_T1_ICG_OFF", 4);
    check_bit("DYN_T1_OFF [MOSI_out=0]", u_dut.MOSI_out, 1'b0);
    check_bit("DYN_T1_OFF [MISO_out=0]", u_dut.MISO_out, 1'b0);

    // -------------------------------------------------------------------------
    // Bước 2: Mở lại CLK_GATE_EN -> Slave Mode 3 (CPOL=1, CPHA=1), 16-bit (không Reset)
    // -------------------------------------------------------------------------
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b1, 1'b1, 5'd15);
    spi_m_bfm.set_idle(1'b1, 12); // Ổn định SCLK_in=1, CS_in=1 qua input_conditioner
    spi_s_bfm.reset_bfm(1'b1);

    m_tx_2w    = new[2];
    m_tx_2w[0] = 32'h0000_A55A;
    m_tx_2w[1] = 32'h0000_C396;
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_5AA5);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_3C69);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b0, 2'b00, 1'b1);

    spi_m_bfm.xfer_burst(m_tx_2w, m_rx_2w, 1'b0);
    check_eq4 ("DYN_S2_S3_16B [CS_out=1111]",     u_dut.CS_out,            `CS_OUT_IDLE);
    check_int ("DYN_S2_S3_16B [CS_out khong ha]", spi_s_bfm.cs_assert_cnt, 0);
    check_bit ("DYN_S2_S3_16B [MOSI_out=0]",      u_dut.MOSI_out,          1'b0);
    check_eq32("DYN_S2_S3_16B_W0_MISO", m_rx_2w[0], 32'h0000_5AA5);
    check_eq32("DYN_S2_S3_16B_W1_MISO", m_rx_2w[1], 32'h0000_3C69);
    apb_if.read_check("DYN_S2_S3_16B_W0_MOSI [RX[31:16]=0]", ADDR32_SPI_RXDATA, 32'h0000_A55A, 1'b0);
    apb_if.read_check("DYN_S2_S3_16B_W1_MOSI [RX[31:16]=0]", ADDR32_SPI_RXDATA, 32'h0000_C396, 1'b0);
    u_cov.sample_sys_evt(COV_SYS_ROLE_M2S);

    // Chuyển tiếp 2 (S -> M): Tắt đồng thời SPI_EN = 0 & CLK_GATE_EN = 0
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 2'b00, 1'b0);
    wait_pclk_cycles(2);
    bi06_check_gated_clk_frozen("DYN_T2_ICG_OFF", 4);
    check_bit("DYN_T2_OFF [MISO_out=0]", u_dut.MISO_out, 1'b0);

    // -------------------------------------------------------------------------
    // Bước 3: Mở lại CLK_GATE_EN -> Master Mode 2 (CPOL=1, CPHA=0), 8-bit, CS3 (4'b0111)
    // -------------------------------------------------------------------------
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b11, 1'b0);
    wait_pclk_cycles(2); // Đồng bộ SCLK_out = CPOL (1) trước khi bắt đầu truyền
    check_bit("DYN_S3_M2_8B [SCLK_out=CPOL1]", u_dut.SCLK_out, 1'b1);

    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd7, 1'b0, 2'b11, 32'h0000_0000); // Chỉ lắng nghe CS3
    spi_s_bfm.push_tx(32'h0000_00F1);
    spi_s_bfm.push_tx(32'h0000_008E);

    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FF3A); // Kiểm chứng cắt 8 bit thấp (0x3A)
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FFC5);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b11, 1'b1);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_eq4 ("DYN_S3_M2_8B [CS3=0111]",   spi_s_bfm.last_active_cs, `CS_OUT_SLAVE3);
    check_eq4 ("DYN_S3_M2_8B [CS idle]",    u_dut.CS_out,             `CS_OUT_IDLE);
    check_bit ("DYN_S3_M2_8B [MISO_out=0]", u_dut.MISO_out,           1'b0);
    spi_s_bfm.check_rx("DYN_S3_M2_8B_W0_MOSI", 32'h0000_003A);
    spi_s_bfm.check_rx("DYN_S3_M2_8B_W1_MOSI", 32'h0000_00C5);
    apb_if.read_check ("DYN_S3_M2_8B_W0_MISO [RX[31:8]=0]", ADDR32_SPI_RXDATA, 32'h0000_00F1, 1'b0);
    apb_if.read_check ("DYN_S3_M2_8B_W1_MISO [RX[31:8]=0]", ADDR32_SPI_RXDATA, 32'h0000_008E, 1'b0);
    u_cov.sample_sys_evt(COV_SYS_ROLE_S2M);

    // Chuyển tiếp 3 (M -> S): Tắt đồng thời SPI_EN = 0 & CLK_GATE_EN = 0
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b1, 2'b11, 1'b0);
    wait_pclk_cycles(2);
    bi06_check_gated_clk_frozen("DYN_T3_ICG_OFF", 4);
    check_eq4("DYN_T3_OFF [CS_out=1111]", u_dut.CS_out,   `CS_OUT_IDLE);
    check_bit("DYN_T3_OFF [MOSI_out=0]",  u_dut.MOSI_out, 1'b0);

    // -------------------------------------------------------------------------
    // Bước 4: Mở lại CLK_GATE_EN -> Slave Mode 1 (CPOL=0, CPHA=1), 24-bit (không Reset)
    // -------------------------------------------------------------------------
    cfg_dut_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b1, 5'd23);
    spi_m_bfm.set_idle(1'b0, 12); // Ổn định SCLK_in=0, CS_in=1 qua input_conditioner
    spi_s_bfm.reset_bfm(1'b1);

    m_tx_2w[0] = 32'h00AB_CD12;
    m_tx_2w[1] = 32'h0034_56EF;
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFF98_7654); // Cắt đúng 24 bit thấp (0x98_7654)
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFE_DCBA);
    cfg_dut_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b1);

    spi_m_bfm.xfer_burst(m_tx_2w, m_rx_2w, 1'b0);
    check_eq4 ("DYN_S4_S1_24B [CS_out=1111]",     u_dut.CS_out,            `CS_OUT_IDLE);
    check_int ("DYN_S4_S1_24B [CS_out khong ha]", spi_s_bfm.cs_assert_cnt, 0);
    check_bit ("DYN_S4_S1_24B [MOSI_out=0]",      u_dut.MOSI_out,          1'b0);
    check_eq32("DYN_S4_S1_24B_W0_MISO", m_rx_2w[0], 32'h0098_7654);
    check_eq32("DYN_S4_S1_24B_W1_MISO", m_rx_2w[1], 32'h00FE_DCBA);
    apb_if.read_check("DYN_S4_S1_24B_W0_MOSI [RX[31:24]=0]", ADDR32_SPI_RXDATA, 32'h00AB_CD12, 1'b0);
    apb_if.read_check("DYN_S4_S1_24B_W1_MOSI [RX[31:24]=0]", ADDR32_SPI_RXDATA, 32'h0034_56EF, 1'b0);
endtask

//==============================================================================
// BI06 - 3.1: High-Bit Toggle & Counter Saturation Closure
//==============================================================================
task automatic task_bi06_toggle_branch_closure();
    int          i;
    logic [31:0] pat_a[0:3];
    logic [31:0] pat_b[0:3];
    logic [31:0] m_tx_arr[];
    logic [31:0] m_rx_arr[];
    bit          to_flag;

    log_section("BI06-3.1: High-Bit DIVISOR=16'h8001, Symmetric Patterns & m_gap_cnt Saturation");

    // -------------------------------------------------------------------------
    // (a) Normal Case 1: Khung 1-bit với DIVISOR = 16'h8001 (32.769 chu kỳ/nửa chu kỳ)
    //     Đóng đồng thời cp_divisor.high_bit_8001 và cp_cs_baud_burst.div_high_bit
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd0, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_0001);

    cfg_dut_baud(16'h8001);
    cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    check_eq16("CLOS_DIV8001 [eff_divisor=0x8001]", u_dut.u_spi_core.u_spi_fsm.eff_divisor, 16'h8001);

    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0001);
    wait_master_idle(150000, to_flag);

    check_bit("CLOS_DIV8001 [khong timeout]",   to_flag,                         1'b0);
    check_int("CLOS_DIV8001 [t_CSS = 32769]",   spi_s_bfm.last_setup_cycles,     32769);
    check_int("CLOS_DIV8001 [T_high = 32769]",  spi_s_bfm.last_sclk_high_cycles, 32769);
    spi_s_bfm.check_rx("CLOS_DIV8001_MOSI", 32'h0000_0001);
    apb_if.read_check ("CLOS_DIV8001_MISO", ADDR32_SPI_RXDATA, 32'h0000_0001, 1'b0);

    // -------------------------------------------------------------------------
    // (b) Normal Case 2: Truyền 4 mẫu dữ liệu 32-bit đối xứng
    //     (0xAAAA_AAAA, 0x5555_5555, 0xFFFF_FFFF, 0x0000_0000) trên cả Master và Slave
    // -------------------------------------------------------------------------
    pat_a[0] = 32'hAAAA_AAAA;  pat_b[0] = 32'h5555_5555;
    pat_a[1] = 32'h5555_5555;  pat_b[1] = 32'hAAAA_AAAA;
    pat_a[2] = 32'hFFFF_FFFF;  pat_b[2] = 32'h0000_0000;
    pat_a[3] = 32'h0000_0000;  pat_b[3] = 32'hFFFF_FFFF;

    // Trên Master (32-bit Burst 4 từ)
    apply_system_reset();
    cfg_dut_baud(16'd4);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd31, 1'b1, 2'b00, 32'h0000_0000);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    for (i = 0; i < 4; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, pat_a[i]);
        spi_s_bfm.push_tx(pat_b[i]);
    end
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    for (i = 0; i < 4; i++) begin
        spi_s_bfm.check_rx($sformatf("CLOS_SYM_MST_%0d_MOSI", i), pat_a[i]);
        apb_if.read_check ($sformatf("CLOS_SYM_MST_%0d_MISO", i), ADDR32_SPI_RXDATA, pat_b[i], 1'b0);
    end

    // Trên Slave (32-bit Burst 4 từ)
    apply_system_reset();
    m_tx_arr = new[4];
    for (i = 0; i < 4; i++) m_tx_arr[i] = pat_a[i];

    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    spi_m_bfm.configure(1'b0, 1'b0, 5'd31);
    spi_m_bfm.set_idle(1'b0, 12);
    for (i = 0; i < 4; i++) apb_if.write_ok(ADDR32_SPI_TXDATA, pat_b[i]);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);

    spi_m_bfm.xfer_burst(m_tx_arr, m_rx_arr, 1'b0);
    for (i = 0; i < 4; i++) begin
        check_eq32($sformatf("CLOS_SYM_SLV_%0d_MISO", i), m_rx_arr[i], pat_b[i]);
        apb_if.read_check($sformatf("CLOS_SYM_SLV_%0d_MOSI", i), ADDR32_SPI_RXDATA, pat_a[i], 1'b0);
    end

    // -------------------------------------------------------------------------
    // (c) Corner Case: Giữ master_fsm ở M_IDLE > 65.536 chu kỳ để m_gap_cnt
    //     chạm ngưỡng bão hòa 16'hFFFF (không tràn quay về 0) -> đóng gap_sat_ffff
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // Master M_IDLE, tx_empty=1

    wait_pclk_cycles(GAP_SAT_CYCLES); // 65.600 chu kỳ > 65.535
    check_eq16("CLOS_GAP_SAT [cham bao hoa 0xFFFF]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt, 16'hFFFF);

    // Chờ thêm 20 chu kỳ -> xác minh giữ cứng 16'hFFFF không bị tràn về 16'h0000
    wait_pclk_cycles(20);
    check_eq16("CLOS_GAP_SAT [giu cung 0xFFFF khong tran]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt, 16'hFFFF);

    // Khởi phát ngay 1 giao dịch Master -> m_gap_done=1 chạy tức thì & xóa m_gap_cnt về 0
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_0096);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0069);

    wait (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER);
    check_eq16("CLOS_GAP_SAT_CLR [m_gap_cnt=0 khi roi M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt, 16'h0000);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("CLOS_GAP_SAT_RECOV_MOSI", 32'h0000_0069);
    apb_if.read_check ("CLOS_GAP_SAT_RECOV_MISO", ADDR32_SPI_RXDATA, 32'h0000_0096, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 06 (được gọi bởi tb_top.sv khi +TEST=BI06 hoặc ALL)
//==============================================================================
task automatic run_bi06();
    log_banner("BI06: SYSTEM INTEGRATION & COVERAGE CLOSURE");
    task_bi06_streaming_apb_spi();
    task_bi06_dynamic_role_switch();
    task_bi06_toggle_branch_closure();
endtask