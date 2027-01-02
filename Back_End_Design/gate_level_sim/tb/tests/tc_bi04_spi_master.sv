//==============================================================================
// File        : tc_bi04_spi_master.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI04 - SPI Master Operation Directed Testcases (included in tb_top)
//                 - 1.1: task_bi04_master_4modes    (4 SPI Modes + CPOL toggle idle)
//                 - 1.2: task_bi04_master_datalen   (1..32-bit sweep, 1-bit pulses,
//                                                    8-bit after 32-bit 0xFFFF_FFFF)
//                 - 2.1: task_bi04_master_cs_sel    (4-ch CS_SEL 1-cold & M_SETUP)
//                 - 2.2: task_bi04_master_cs_gap    (CS gap D=4,8,16 & thr boundary)
//                 - 3.1: task_bi04_baud_clamp       (DIVISOR 4,5,10,50 & 0..3->4)
//                 - 3.2: task_bi04_baud_dyn_change  (Dynamic DIVISOR 40 -> 6)
//                 - 4.1: task_bi04_master_burst     (Burst 6w, late-refill, 1-bit)
//                 - 4.2: task_bi04_master_abort     (SPI_EN=0 in M_SETUP/XFER/DONE
//                                                    & ROLE 1->0 mid-frame abort)
// Version     : 11/12/26
//==============================================================================

//------------------------------------------------------------------------------
// Helper nội bộ: Canh đúng chu kỳ (m_state=M_TRANSFER, m_bit_cnt, SCLK_out, baud_cnt)
//------------------------------------------------------------------------------
task automatic bi04_wait_master_point (
    input logic [4:0]  tgt_bit,
    input logic        tgt_sclk,
    input logic [15:0] tgt_baud_cnt,
    input string       tag
);
    int cyc;
    cyc = 0;
    @(posedge PCLK); #4;
    while (!((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_TRANSFER) &&
             (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt === tgt_bit)     &&
             (u_dut.SCLK_out                                    === tgt_sclk)    &&
             (u_dut.u_spi_core.u_baud_gen.baud_cnt              === tgt_baud_cnt)) &&
           (cyc < DEFAULT_TIMEOUT_CYC)) begin
        @(posedge PCLK); #4;
        cyc++;
    end
    if (cyc >= DEFAULT_TIMEOUT_CYC) begin
        log_fail($sformatf("%s TIMEOUT cho diem canh Master (bit=%0d, sclk=%b, baud_cnt=%0d)",
                           tag, tgt_bit, tgt_sclk, tgt_baud_cnt));
    end
endtask

//==============================================================================
// BI04 - 1.1: All 4 SPI Modes (CPOL/CPHA Matrix) Full-Duplex
//==============================================================================
task automatic task_bi04_master_4modes();
    int          mode_i;
    logic        cpol_v;
    logic        cpha_v;
    logic [31:0] mst_tx[0:3];
    logic [31:0] slv_tx[0:3];
    bit          to_flag;

    log_section("BI04-1.1: All 4 SPI Modes (CPOL/CPHA Matrix) Full-Duplex");
    apply_system_reset();
    cfg_dut_baud(16'd4);

    mst_tx[0] = 32'h0000_A55A;  slv_tx[0] = 32'h0000_5AA5;
    mst_tx[1] = 32'h0000_C396;  slv_tx[1] = 32'h0000_3C69;
    mst_tx[2] = 32'h0000_81FF;  slv_tx[2] = 32'h0000_7E01;
    mst_tx[3] = 32'h0000_F00D;  slv_tx[3] = 32'h0000_CAFE;

    // --- Normal Case: Song công 16-bit qua đủ 4 chế độ Mode 0..3 ---
    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v = mode_i[1];
        cpha_v = mode_i[0];

        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b0);
        wait_pclk_cycles(2);
        check_bit($sformatf("M4_MODE%0d_IDLE_SCLK [SCLK=CPOL]", mode_i), u_dut.SCLK_out, cpol_v);
        check_eq4($sformatf("M4_MODE%0d_IDLE_CS   [CS=1111]",   mode_i), u_dut.CS_out,   `CS_OUT_IDLE);

        spi_s_bfm.reset_bfm(1'b1);
        spi_s_bfm.configure(cpol_v, cpha_v, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
        spi_s_bfm.push_tx(slv_tx[mode_i]);

        apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx[mode_i]);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b1);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_bit($sformatf("M4_MODE%0d_POST_SCLK [SCLK=CPOL]", mode_i), u_dut.SCLK_out, cpol_v);
        spi_s_bfm.check_rx($sformatf("M4_MODE%0d_MOSI", mode_i), mst_tx[mode_i]);
        apb_if.read_check ($sformatf("M4_MODE%0d_MISO", mode_i), ADDR32_SPI_RXDATA, slv_tx[mode_i], 1'b0);
    end

    // --- Corner Case: Đổi CPOL qua lại 0 <-> 1 khi nghỉ (SPI_EN=0 và M_IDLE) ---
    // (a) Đổi khi SPI_EN = 0: 0 -> 1 -> 0 -> 1
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(1);
    check_bit("CPOL_TOG_DIS_0", u_dut.SCLK_out, 1'b0);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(1);
    check_bit("CPOL_TOG_DIS_1", u_dut.SCLK_out, 1'b1);

    // (b) Đổi khi đang bật SPI_EN = 1 ở trạng thái M_IDLE (CS_out = 4'b1111)
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    wait_pclk_cycles(1);
    check_bit("CPOL_TOG_IDLE_1", u_dut.SCLK_out, 1'b1);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_pclk_cycles(1);
    check_bit("CPOL_TOG_IDLE_0", u_dut.SCLK_out, 1'b0);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    wait_pclk_cycles(1);
    check_bit("CPOL_TOG_IDLE_1B", u_dut.SCLK_out, 1'b1);
    check_eq4("CPOL_TOG_CS_IDLE", u_dut.CS_out,   `CS_OUT_IDLE);

    // Khởi phát ngay giao dịch Mode 2 (CPOL=1, CPHA=0) sau chuỗi đảo CPOL
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_1357);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_2468);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("CPOL_TOG_XFER_MOSI", 32'h0000_2468);
    apb_if.read_check ("CPOL_TOG_XFER_MISO", ADDR32_SPI_RXDATA, 32'h0000_1357, 1'b0);
endtask

//==============================================================================
// BI04 - 1.2: Frame Length Sweep (DATA_LEN 1-bit to 32-bit)
//==============================================================================
task automatic task_bi04_master_datalen();
    // Độ dài chẵn (8, 16, 24, 32-bit) và độ dài lẻ (2, 7, 13, 19, 31-bit) theo đúng VPlan
    localparam int NUM_NORM_LENS = 9;
    localparam logic [4:0] NORM_LENS [0:NUM_NORM_LENS-1] = '{
        5'd1,   // 2-bit
        5'd6,   // 7-bit
        5'd7,   // 8-bit
        5'd12,  // 13-bit
        5'd15,  // 16-bit
        5'd18,  // 19-bit
        5'd23,  // 24-bit
        5'd30,  // 31-bit
        5'd31   // 32-bit
    };

    int          mode_i;
    int          len_i;
    logic        cpol_v;
    logic        cpha_v;
    logic [4:0]  dlen_v;
    logic [31:0] mst_tx_raw;
    logic [31:0] slv_tx_raw;
    logic [31:0] exp_mst_rx;
    logic [31:0] exp_slv_rx;
    int          shift_cnt;
    int          sample_cnt;
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI04-1.2: Frame Length Sweep (DATA_LEN 1-bit to 32-bit, All 4 Modes)");
    apply_system_reset();
    cfg_dut_baud(16'd4);

    // --- Normal Case: Quét đủ 9 độ dài (2, 7, 8, 13, 16, 19, 24, 31, 32-bit) x 4 Modes ---
    saved_verbose = g_verbose;
    g_verbose     = 1'b0;

    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v = mode_i[1];
        cpha_v = mode_i[0];

        for (len_i = 0; len_i < NUM_NORM_LENS; len_i++) begin
            dlen_v = NORM_LENS[len_i];

            // Bật sẵn các bit cao vượt dlen_v (0xFFFF_FFFF phần trên) để kiểm chứng
            // barrel shifter chỉ xuất [dlen_v:0] và RXDATA[31:dlen_v+1] luôn bằng 0
            mst_tx_raw = (32'hA5C3_69F1 ^ ({mode_i[1:0], 30'd0}) ^ (32'(len_i) * 32'h0101_0101)) |
                         (32'h1 << dlen_v);
            slv_tx_raw = (32'h5A3C_961E ^ ({mode_i[1:0], 28'd0}) ^ (32'(len_i) * 32'h0202_0202)) |
                         32'h0000_0001;

            exp_slv_rx = mask_by_len(mst_tx_raw, dlen_v);
            exp_mst_rx = mask_by_len(slv_tx_raw, dlen_v);

            cfg_dut_ctrl(dlen_v, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b0);
            wait_pclk_cycles(1);

            spi_s_bfm.reset_bfm(1'b1);
            spi_s_bfm.configure(cpol_v, cpha_v, dlen_v, 1'b1, 2'b00, 32'h0000_0000);
            spi_s_bfm.push_tx(slv_tx_raw);

            apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx_raw);
            cfg_dut_ctrl(dlen_v, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b1);
            wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

            spi_s_bfm.check_rx($sformatf("DLEN_M%0d_L%02d_MOSI", mode_i, dlen_v + 1), exp_slv_rx);
            apb_if.read_check ($sformatf("DLEN_M%0d_L%02d_MISO", mode_i, dlen_v + 1),
                               ADDR32_SPI_RXDATA, exp_mst_rx, 1'b0);
        end
    end

    g_verbose = saved_verbose;
    log_info("Hoan tat quet 36 to hop do dai (2,7,8,13,16,19,24,31,32-bit x 4 Modes)");

    // --- Corner Case A: Khung cực tiểu 1-bit (DATA_LEN = 0) ở cả 4 SPI Mode ---
    // Xác minh: đúng 0 xung shift_en và đúng 1 xung sample_en mỗi khung (đóng 4 bin 1-bit)
    for (mode_i = 0; mode_i < 4; mode_i++) begin
        cpol_v     = mode_i[1];
        cpha_v     = mode_i[0];
        shift_cnt  = 0;
        sample_cnt = 0;

        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b0);
        wait_pclk_cycles(2);

        spi_s_bfm.reset_bfm(1'b1);
        spi_s_bfm.configure(cpol_v, cpha_v, 5'd0, 1'b1, 2'b00, 32'h0000_0000);
        spi_s_bfm.push_tx(32'h0000_0001);

        // Nạp mẫu có 31 bit cao = 1, bit 0 = 1 (mode chẵn) hoặc bit 0 = 0 (mode lẻ)
        mst_tx_raw = mode_i[0] ? 32'hFFFF_FFFE : 32'hFFFF_FFFF;
        exp_slv_rx = mask_by_len(mst_tx_raw, 5'd0);
        apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx_raw);

        begin : blk_1bit_pulse_cnt
            fork
                begin
                    forever begin
                        @(posedge u_dut.u_clk_gating.gated_clk);
                        if (u_dut.u_spi_core.w_shift_en  === 1'b1) shift_cnt++;
                        if (u_dut.u_spi_core.w_sample_en === 1'b1) sample_cnt++;
                    end
                end
                begin
                    cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b1);
                    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
                end
            join_any
            disable fork;
        end

        check_int($sformatf("DLEN_1B_M%0d [shift_en=0]",  mode_i), shift_cnt,  0);
        check_int($sformatf("DLEN_1B_M%0d [sample_en=1]", mode_i), sample_cnt, 1);
        spi_s_bfm.check_rx($sformatf("DLEN_1B_M%0d_MOSI", mode_i), exp_slv_rx);
        apb_if.read_check ($sformatf("DLEN_1B_M%0d_MISO", mode_i),
                           ADDR32_SPI_RXDATA, 32'h0000_0001, 1'b0);
    end

    // --- Corner Case B: Khung 8-bit ngay sau khung 32-bit 0xFFFF_FFFF (không Reset) ---
    // Xác minh shift_rx xóa đồng bộ sạch cả 24 bit cao [31:8]
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(2);
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd31, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'hFFFF_FFFF);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FFFF);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("DLEN_32B_ALL1_MOSI", 32'hFFFF_FFFF);
    apb_if.read_check ("DLEN_32B_ALL1_MISO", ADDR32_SPI_RXDATA, 32'hFFFF_FFFF, 1'b0);

    // Chuyển ngay sang khung 8-bit (không gọi apply_system_reset)
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_005A);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FFA5); // 24 bit cao = 1, 8 bit thấp = 0xA5
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("DLEN_8B_AFTER_32B_MOSI", 32'h0000_00A5);
    apb_if.read_check ("DLEN_8B_AFTER_32B_MISO [RX[31:8]=0]",
                       ADDR32_SPI_RXDATA, 32'h0000_005A, 1'b0);
endtask

//==============================================================================
// BI04 - 2.1: 4-Channel CS_SEL 1-Cold Decoding & Registered CS_out
//==============================================================================
task automatic task_bi04_master_cs_sel();
    int          ch;
    logic [1:0]  cs_sel_v;
    logic [31:0] mst_tx;
    logic [31:0] slv_tx;
    logic [15:0] div_use;
    bit          to_flag;

    log_section("BI04-2.1: 4-Channel CS_SEL 1-Cold Decoding & M_SETUP Delay");
    apply_system_reset();

    // Kiểm tra lần lượt 4 kênh CS_SEL = 0..3 kèm 2 mức eff_divisor (4 và 10)
    // để xác minh đồng thời mã 1-cold và độ trễ M_SETUP = đúng eff_divisor chu kỳ
    for (ch = 0; ch < 4; ch++) begin
        cs_sel_v = ch[1:0];
        div_use  = (ch < 2) ? 16'd4 : 16'd10;
        mst_tx   = 32'h0000_A000 | (ch << 4) | 32'h0005;
        slv_tx   = 32'h0000_5000 | (ch << 4) | 32'h000A;

        cfg_dut_baud(div_use);

        // Cài Slave BFM chỉ lắng nghe ĐÚNG kênh cs_sel_v (any_cs = 0)
        spi_s_bfm.reset_bfm(1'b1);
        spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b0, cs_sel_v, 32'h0000_0000);
        spi_s_bfm.push_tx(slv_tx);

        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, cs_sel_v, 1'b1);
        apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_eq4($sformatf("CS_CH%0d [1-cold CS_out]",      ch),
                  spi_s_bfm.last_active_cs, expected_cs_out(cs_sel_v));
        check_eq4($sformatf("CS_CH%0d [CS_out idle=1111]",   ch),
                  u_dut.CS_out, `CS_OUT_IDLE);
        check_int($sformatf("CS_CH%0d [M_SETUP=eff_div=%0d]", ch, div_use),
                  spi_s_bfm.last_setup_cycles, int'(div_use));
        check_int($sformatf("CS_CH%0d [cs_assert_cnt=1]",    ch),
                  spi_s_bfm.cs_assert_cnt, 1);
        spi_s_bfm.check_rx($sformatf("CS_CH%0d_MOSI", ch), mst_tx);
        apb_if.read_check ($sformatf("CS_CH%0d_MISO", ch), ADDR32_SPI_RXDATA, slv_tx, 1'b0);
    end
endtask

//==============================================================================
// BI04 - 2.2: Inter-Transaction CS Deselect Gap (m_gap_cnt)
//==============================================================================
task automatic task_bi04_master_cs_gap();
    int          idx;
    logic [15:0] divs[0:2];
    logic [15:0] d;
    logic        err;
    bit          to_flag;
    bit          saw_busy_in_gap;
    bit          saw_hold_at_thr_m1;
    bit          saw_go_at_thr;
    int          cyc;

    log_section("BI04-2.2: Inter-Transaction CS Deselect Gap (D = 4, 8, 16 & Boundary)");

    // --- Normal Case: 2 giao dịch đơn lẻ sát nhau tại DIVISOR = 4, 8, 16 ---
    divs[0] = 16'd4;
    divs[1] = 16'd8;
    divs[2] = 16'd16;

    for (idx = 0; idx < 3; idx++) begin
        d = divs[idx];
        apply_system_reset();
        spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
        spi_s_bfm.push_tx(32'h0000_00A1 + idx);
        spi_s_bfm.push_tx(32'h0000_00B1 + idx);

        cfg_dut_baud(d);
        cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

        // Giao dịch 1 (đơn khung 8-bit)
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0011 + idx);

        // Canh đúng m_frame_end khung 1 để ghi từ 2 chốt đúng sườn cuối M_DONE
        bi04_wait_master_point(5'd7, 1'b1, d - 16'd1, $sformatf("GAP_D%0d", d));
        apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_0021 + idx, err, 1'b0, 1'b1);
        check_bit($sformatf("GAP_D%0d [WR2 PSLVERR=0]", d), err, 1'b0);

        saw_busy_in_gap = (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE) &&
                          (u_dut.CS_out === `CS_OUT_IDLE) &&
                          (u_dut.w_spi_busy === 1'b1);
        check_bit($sformatf("GAP_D%0d [SPI_BUSY=1 & CS=1111 trong gap]", d), saw_busy_in_gap, 1'b1);

        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_int($sformatf("GAP_D%0d [cs_assert_cnt=2]",      d), spi_s_bfm.cs_assert_cnt,      2);
        check_int($sformatf("GAP_D%0d [last_cs_gap_cycles=D]", d), spi_s_bfm.last_cs_gap_cycles, int'(d));
        spi_s_bfm.check_rx($sformatf("GAP_D%0d_SLV1", d), 32'h0000_0011 + idx);
        spi_s_bfm.check_rx($sformatf("GAP_D%0d_SLV2", d), 32'h0000_0021 + idx);
        apb_if.read_check ($sformatf("GAP_D%0d_RX1",  d), ADDR32_SPI_RXDATA, 32'h0000_00A1 + idx, 1'b0);
        apb_if.read_check ($sformatf("GAP_D%0d_RX2",  d), ADDR32_SPI_RXDATA, 32'h0000_00B1 + idx, 1'b0);
    end

    // --- Corner Case: Nạp word 2 ngay tại chu kỳ cuối trước ngưỡng gap_threshold = eff_divisor - 2 ---
    // Với DIVISOR = 16 -> gap_threshold = 14:
    //   Ghi word 2 sao cho tx_empty về 0 đúng lúc m_gap_cnt = 13 (= gap_threshold - 1):
    //   - Ở m_gap_cnt == 13: m_gap_done == 0 -> bắt buộc giữ M_IDLE thêm 1 chu kỳ
    //   - Ở m_gap_cnt == 14: m_gap_done == 1 -> chuyển ngay sang M_SETUP (tổng CS high = đúng 16)
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_00C1);
    spi_s_bfm.push_tx(32'h0000_00C2);
    cfg_dut_baud(16'd16);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0031);
    // Đợi giao dịch 1 xong vào M_IDLE và đếm tới m_gap_cnt == 11 (2 chu kỳ APB -> chốt ở 13)
    wait (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_DONE);
    cyc = 0;
    @(posedge PCLK); #4;
    while (!((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_IDLE) &&
             (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt === 16'd11)) &&
           (cyc < 40)) begin
        @(posedge PCLK); #4;
        cyc++;
    end

    saw_hold_at_thr_m1 = 1'b0;
    saw_go_at_thr      = 1'b0;
    begin : blk_gap_thr_edge
        bit prev_at_13;
        bit prev_at_14;
        prev_at_13 = 1'b0;
        prev_at_14 = 1'b0;
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (prev_at_13 &&
                        (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_IDLE) &&
                        (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt === 16'd14)) begin
                        saw_hold_at_thr_m1 = 1'b1;
                    end
                    if (prev_at_14 &&
                        (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_SETUP)) begin
                        saw_go_at_thr = 1'b1;
                    end
                    prev_at_13 = (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_IDLE) &&
                                 (u_dut.w_tx_empty                                  === 1'b0)    &&
                                 (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt === 16'd13);
                    prev_at_14 = (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_IDLE) &&
                                 (u_dut.w_tx_empty                                  === 1'b0)    &&
                                 (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt === 16'd14);
                end
            end
            begin
                apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_0032, err, 1'b0, 1'b1);
                wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
            end
        join_any
        disable fork;
    end

    check_bit("GAP_THR_EDGE [giu M_IDLE tai gap_cnt=13]",      saw_hold_at_thr_m1, 1'b1);
    check_bit("GAP_THR_EDGE [chuyen M_SETUP tai gap_cnt=14]",  saw_go_at_thr,      1'b1);
    check_int("GAP_THR_EDGE [tong CS high = dung 16 chu ky]",  spi_s_bfm.last_cs_gap_cycles, 16);
    spi_s_bfm.check_rx("GAP_THR_EDGE_SLV1", 32'h0000_0031);
    spi_s_bfm.check_rx("GAP_THR_EDGE_SLV2", 32'h0000_0032);
    apb_if.read_check ("GAP_THR_EDGE_RX1",  ADDR32_SPI_RXDATA, 32'h0000_00C1, 1'b0);
    apb_if.read_check ("GAP_THR_EDGE_RX2",  ADDR32_SPI_RXDATA, 32'h0000_00C2, 1'b0);
endtask

//==============================================================================
// BI04 - 3.1: Divisor Sweep & Minimum Clamping (DIVISOR < 4)
//==============================================================================
task automatic task_bi04_baud_clamp();
    int          i;
    logic [15:0] test_divs[0:7];
    logic [15:0] d_cfg;
    int          d_eff;
    bit          to_flag;

    log_section("BI04-3.1: Divisor Sweep (4, 5, 10, 50) & Minimum Clamping (0..3 -> 4)");

    // Corner Case: DIVISOR = 0, 1, 2, 3 (kẹp về 4)
    // Normal Case: DIVISOR = 4 (6.25 MHz), 5, 10, 50 (duty cycle 50%)
    test_divs[0] = 16'd0;
    test_divs[1] = 16'd1;
    test_divs[2] = 16'd2;
    test_divs[3] = 16'd3;
    test_divs[4] = 16'd4;
    test_divs[5] = 16'd5;
    test_divs[6] = 16'd10;
    test_divs[7] = 16'd50;

    for (i = 0; i < 8; i++) begin
        d_cfg = test_divs[i];
        d_eff = (d_cfg < 16'd4) ? 4 : int'(d_cfg);

        apply_system_reset();
        spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
        spi_s_bfm.push_tx(32'h0000_0050 + i);

        cfg_dut_baud(d_cfg);
        cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
        check_eq16($sformatf("BAUD_D%0d [eff_divisor]", d_cfg),
                   u_dut.u_spi_core.u_spi_fsm.eff_divisor, d_eff[15:0]);

        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00A0 + i);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_int($sformatf("BAUD_D%0d [t_CSS]",      d_cfg), spi_s_bfm.last_setup_cycles,     d_eff);
        check_int($sformatf("BAUD_D%0d [T_high]",     d_cfg), spi_s_bfm.last_sclk_high_cycles, d_eff);
        check_int($sformatf("BAUD_D%0d [T_low]",      d_cfg), spi_s_bfm.last_sclk_low_cycles,  d_eff);
        check_int($sformatf("BAUD_D%0d [min_T_half]", d_cfg), spi_s_bfm.min_sclk_half_cycles,  d_eff);
        check_int($sformatf("BAUD_D%0d [max_T_half]", d_cfg), spi_s_bfm.max_sclk_half_cycles,  d_eff);
        spi_s_bfm.check_rx($sformatf("BAUD_D%0d_MOSI", d_cfg), 32'h0000_00A0 + i);
        apb_if.read_check ($sformatf("BAUD_D%0d_MISO", d_cfg), ADDR32_SPI_RXDATA, 32'h0000_0050 + i, 1'b0);
    end
endtask

//==============================================================================
// BI04 - 3.2: Dynamic DIVISOR Reduction Mid-Frame (>= Comparator)
//==============================================================================
task automatic task_bi04_baud_dyn_change();
    int wait_cyc;
    bit to_flag;

    log_section("BI04-3.2: Dynamic DIVISOR Reduction Mid-Frame (40 -> 6)");
    apply_system_reset();

    // Khởi phát khung 8-bit tốc độ chậm (DIVISOR = 40)
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_00A5);
    cfg_dut_baud(16'd40);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_005A);

    // Chờ vào giữa nửa chu kỳ khi baud_cnt đã vượt quá 10 (lớn hơn ngưỡng mới 6 - 1 = 5)
    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt === 5'd1)        &&
          (u_dut.u_spi_core.u_baud_gen.baud_cnt              >= 16'd12));

    // Ghi giảm ngay SPI_BAUD xuống DIVISOR = 6 -> bộ so sánh >= lật SCLK_out tức thì
    cfg_dut_baud(16'd6);

    wait_cyc = 0;
    while ((u_dut.w_spi_busy !== 1'b0) && (wait_cyc < 300)) begin
        @(posedge PCLK); #4;
        wait_cyc++;
    end
    check_cond("DYN_DIV_NO_HANG [hoan tat nhanh < 300 cyc]",
               (u_dut.w_spi_busy === 1'b0) && (wait_cyc < 300),
               $sformatf("wait_cyc=%0d", wait_cyc));
    check_int("DYN_DIV [T_half moi = 6]", spi_s_bfm.min_sclk_half_cycles, 6);

    // Xác minh dữ liệu của chính khung vừa giảm DIVISOR vẫn đồng pha 2 chiều
    spi_s_bfm.check_rx("DYN_DIV_MID_MOSI", 32'h0000_005A);
    apb_if.read_check ("DYN_DIV_MID_MISO", ADDR32_SPI_RXDATA, 32'h0000_00A5, 1'b0);
    u_cov.sample_master_evt(COV_MST_DYN_DIV_REDUCE);

    // Chạy tiếp 1 khung mới ở DIVISOR = 6 xác minh ổn định 50% duty cycle
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_00C3);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_003C);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_int("DYN_DIV_RECOV [T_high=6]", spi_s_bfm.last_sclk_high_cycles, 6);
    check_int("DYN_DIV_RECOV [T_low=6]",  spi_s_bfm.last_sclk_low_cycles,  6);
    spi_s_bfm.check_rx("DYN_DIV_RECOV_MOSI", 32'h0000_003C);
    apb_if.read_check ("DYN_DIV_RECOV_MISO", ADDR32_SPI_RXDATA, 32'h0000_00C3, 1'b0);
endtask

//==============================================================================
// BI04 - 4.1: Continuous Multi-Word Burst (CPHA = 0 & CPHA = 1)
//==============================================================================
task automatic task_bi04_master_burst();
    int          m;
    int          i;
    int          cpha_i;
    logic        cpol_v;
    logic        cpha_v;
    logic        err;
    bit          to_flag;
    logic [31:0] mst_tx[0:5];
    logic [31:0] slv_tx[0:5];

    log_section("BI04-4.1: Continuous Multi-Word Burst (6w, Late-Refill & 1-bit Burst)");

    // -------------------------------------------------------------------------
    // (a) Normal Case: Burst 6 words liên tục qua cả 4 Mode (CPHA=0 & CPHA=1)
    // -------------------------------------------------------------------------
    mst_tx[0] = 32'h0000_1234;  slv_tx[0] = 32'h0000_ABCD;
    mst_tx[1] = 32'h0000_5678;  slv_tx[1] = 32'h0000_EF01;
    mst_tx[2] = 32'h0000_9ABC;  slv_tx[2] = 32'h0000_2345;
    mst_tx[3] = 32'h0000_DEF0;  slv_tx[3] = 32'h0000_6789;
    mst_tx[4] = 32'h0000_55AA;  slv_tx[4] = 32'h0000_AA55;
    mst_tx[5] = 32'h0000_CAFE;  slv_tx[5] = 32'h0000_BEEF;

    for (m = 0; m < 4; m++) begin
        cpol_v = m[1];
        cpha_v = m[0];

        apply_system_reset();
        cfg_dut_baud(16'd4);
        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b0);
        wait_pclk_cycles(2);

        spi_s_bfm.reset_bfm(1'b1);
        spi_s_bfm.configure(cpol_v, cpha_v, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
        for (i = 0; i < 6; i++) begin
            spi_s_bfm.push_tx(slv_tx[i]);
            apb_if.write_ok(ADDR32_SPI_TXDATA, mst_tx[i]);
        end

        cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cpha_v, cpol_v, 1'b1, 2'b00, 1'b1);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_int($sformatf("BURST6_M%0d [cs_assert_cnt=1]", m), spi_s_bfm.cs_assert_cnt, 1);
        check_int($sformatf("BURST6_M%0d [min_T_half=4]",    m), spi_s_bfm.min_sclk_half_cycles, 4);
        if (cpha_v == 1'b0) begin
            check_int($sformatf("BURST6_M%0d [CPHA0 seamless max_T_half=4]", m),
                      spi_s_bfm.max_sclk_half_cycles, 4);
            u_cov.sample_master_evt(COV_MST_BURST_C0);
        end else begin
            check_int($sformatf("BURST6_M%0d [CPHA1 M_DONE max_T_half=5]", m),
                      spi_s_bfm.max_sclk_half_cycles, 5);
            u_cov.sample_master_evt(COV_MST_BURST_C1);
        end

        for (i = 0; i < 6; i++) begin
            spi_s_bfm.check_rx($sformatf("BURST6_M%0d_W%0d_MOSI", m, i), mst_tx[i]);
            apb_if.read_check ($sformatf("BURST6_M%0d_W%0d_MISO", m, i),
                               ADDR32_SPI_RXDATA, slv_tx[i], 1'b0);
        end
    end

    // -------------------------------------------------------------------------
    // (b) Corner Case 1: Nạp thêm word 2 sát sườn kết thúc khung 1
    //     - CPHA=0 (DIVISOR=8): chốt nạp đúng trước baud_cnt=7 (trigger tại 5)
    //       -> M_TRANSFER ở lại M_TRANSFER, nối Burst liền mạch (cs_assert_cnt=1)
    //     - CPHA=1 (DIVISOR=8): chốt nạp đúng trước M_DONE (trigger tại 6)
    //       -> M_DONE thấy !tx_empty, nhảy thẳng M_TRANSFER (cs_assert_cnt=1)
    // -------------------------------------------------------------------------
    for (cpha_i = 0; cpha_i < 2; cpha_i++) begin
        apply_system_reset();
        cfg_dut_baud(16'd8);
        spi_s_bfm.configure(1'b0, cpha_i[0], 5'd7, 1'b1, 2'b00, 32'h0000_0000);
        spi_s_bfm.push_tx(32'h0000_00D1 + cpha_i);
        spi_s_bfm.push_tx(32'h0000_00E1 + cpha_i);
        cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b1, 2'b00, 1'b1);

        // Ban đầu chỉ nạp duy nhất 1 word (tx_empty = 1 trong suốt khung 1)
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0061 + cpha_i);

        bi04_wait_master_point(5'd7, 1'b1, (cpha_i == 0) ? 16'd5 : 16'd6,
                               $sformatf("LATE_BURST_C%0d", cpha_i));
        apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_0071 + cpha_i, err, 1'b0, 1'b1);
        check_bit($sformatf("LATE_BURST_C%0d [WR2 PSLVERR=0]", cpha_i), err, 1'b0);

        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
        check_int($sformatf("LATE_BURST_C%0d [noi Burst lien mach cs_cnt=1]", cpha_i),
                  spi_s_bfm.cs_assert_cnt, 1);
        spi_s_bfm.check_rx($sformatf("LATE_BURST_C%0d_W1_MOSI", cpha_i), 32'h0000_0061 + cpha_i);
        spi_s_bfm.check_rx($sformatf("LATE_BURST_C%0d_W2_MOSI", cpha_i), 32'h0000_0071 + cpha_i);
        apb_if.read_check ($sformatf("LATE_BURST_C%0d_W1_MISO", cpha_i),
                           ADDR32_SPI_RXDATA, 32'h0000_00D1 + cpha_i, 1'b0);
        apb_if.read_check ($sformatf("LATE_BURST_C%0d_W2_MISO", cpha_i),
                           ADDR32_SPI_RXDATA, 32'h0000_00E1 + cpha_i, 1'b0);
    end

    // -------------------------------------------------------------------------
    // (c) Corner Case 2: Burst 4 khung cực tiểu 1-bit (DATA_LEN = 0) ở cả CPHA = 0 & 1
    // -------------------------------------------------------------------------
    for (cpha_i = 0; cpha_i < 2; cpha_i++) begin
        apply_system_reset();
        cfg_dut_baud(16'd4);
        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b1, 2'b00, 1'b0);
        spi_s_bfm.configure(1'b0, cpha_i[0], 5'd0, 1'b1, 2'b00, 32'h0000_0000);

        // Mẫu xen kẽ 1, 0, 1, 0 cho Master và 0, 1, 0, 1 cho Slave
        for (i = 0; i < 4; i++) begin
            apb_if.write_ok(ADDR32_SPI_TXDATA, {31'd0, ~i[0]});
            spi_s_bfm.push_tx({31'd0, i[0]});
        end
        cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, cpha_i[0], 1'b0, 1'b1, 2'b00, 1'b1);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

        check_int($sformatf("BURST_1B_C%0d [cs_assert_cnt=1]", cpha_i),
                  spi_s_bfm.cs_assert_cnt, 1);
        for (i = 0; i < 4; i++) begin
            spi_s_bfm.check_rx($sformatf("BURST_1B_C%0d_W%0d_MOSI", cpha_i, i), {31'd0, ~i[0]});
            apb_if.read_check ($sformatf("BURST_1B_C%0d_W%0d_MISO", cpha_i, i),
                               ADDR32_SPI_RXDATA, {31'd0, i[0]}, 1'b0);
        end
    end
endtask

//==============================================================================
// BI04 - 4.2: Mid-Frame Disable (SPI_EN = 0) & Role Switch Abort
//==============================================================================
logic [31:0] aborted_rx;

task automatic task_bi04_master_abort();
    logic err;
    bit   to_flag;
    bit   hit_setup_abort;
    bit   hit_done_abort;
    int   cyc;

    log_section("BI04-4.2: Mid-Frame Disable (M_SETUP/M_TRANSFER/M_DONE) & ROLE Switch Abort");

    // -------------------------------------------------------------------------
    // (a) Normal Case 1: Tắt SPI_EN = 0 đúng chu kỳ M_SETUP
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_baud(16'd10);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_00AA);
    spi_s_bfm.push_tx(32'h0000_00BB);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

    // Chạy khung 1 rồi nạp từ 2 đúng cuối M_DONE để tạo cửa sổ m_gap_cnt (0..8)
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0011);
    bi04_wait_master_point(5'd7, 1'b1, 16'd9, "ABORT_SETUP_PREP");
    apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_0022, err, 1'b0, 1'b1);

    cyc = 0;
    while (!((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_IDLE) &&
             (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt === 16'd7)) &&
           (cyc < 50)) begin
        @(posedge PCLK); #4;
        cyc++;
    end

    hit_setup_abort = 1'b0;
    begin : blk_abort_m_setup
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_SETUP) &&
                        (u_dut.w_spi_en === 1'b0)) begin
                        hit_setup_abort = 1'b1;
                    end
                end
            end
            begin
                apb_if.write(ADDR32_SPI_CTRL,
                             build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0),
                             err, 1'b0, 1'b1);
                wait_pclk_cycles(2);
            end
        join_any
        disable fork;
    end
    check_bit ("ABORT_M_SETUP [hit m_state=M_SETUP & !m_en]", hit_setup_abort, 1'b1);
    check_cond("ABORT_M_SETUP [m_state=M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE);
    check_eq4 ("ABORT_M_SETUP [CS_out=1111]", u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit ("ABORT_M_SETUP [MOSI_out=0]",  u_dut.MOSI_out,   1'b0);
    check_bit ("ABORT_M_SETUP [SPI_BUSY=0]",  u_dut.w_spi_busy, 1'b0);

    // Bật lại SPI_EN = 1 -> tự phát nốt word 2 (0x22)
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("ABORT_M_SETUP_RECOV_SLV1", 32'h0000_0011);
    spi_s_bfm.check_rx("ABORT_M_SETUP_RECOV_SLV2", 32'h0000_0022);
    apb_if.read_check ("ABORT_M_SETUP_RECOV_RX1",  ADDR32_SPI_RXDATA, 32'h0000_00AA, 1'b0);
    apb_if.read_check ("ABORT_M_SETUP_RECOV_RX2",  ADDR32_SPI_RXDATA, 32'h0000_00BB, 1'b0);

    // -------------------------------------------------------------------------
    // (b) Normal Case 2: Tắt SPI_EN = 0 giữa M_TRANSFER (CPOL = 1, bit #5)
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_baud(16'd8);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(2);

    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_CAFE);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_DEAD);

    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt === 5'd5));

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(1);

    check_cond("ABORT_M_XFER [m_state=M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE);
    check_bit ("ABORT_M_XFER [SPI_BUSY=0]",     u_dut.w_spi_busy, 1'b0);
    check_eq4 ("ABORT_M_XFER [CS_out=1111]",    u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit ("ABORT_M_XFER [SCLK_out=CPOL1]", u_dut.SCLK_out,   1'b1);
    check_bit ("ABORT_M_XFER [MOSI_out=0]",     u_dut.MOSI_out,   1'b0);
    check_bit ("ABORT_M_XFER [rx_empty=1]",     u_dut.u_apb_interface.w_rx_empty, 1'b1);
    check_int ("ABORT_M_XFER [SLV abort_cnt=1]",spi_s_bfm.abort_cnt, 1);
    u_cov.sample_sys_evt(COV_SYS_ABORT_M);

    // -------------------------------------------------------------------------
    // (c) Normal Case 3: Tắt SPI_EN = 0 đúng chu kỳ M_DONE (Burst CPHA = 1)
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_baud(16'd6);
    spi_s_bfm.configure(1'b0, 1'b1, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_00C1);
    spi_s_bfm.push_tx(32'h0000_00C2);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b0);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0031);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0032);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b1);

    bi04_wait_master_point(5'd7, 1'b1, 16'd4, "ABORT_DONE");

    hit_done_abort = 1'b0;
    begin : blk_abort_m_done
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_DONE) &&
                        (u_dut.w_spi_en === 1'b0) && (u_dut.w_tx_empty === 1'b0)) begin
                        hit_done_abort = 1'b1;
                    end
                end
            end
            begin
                apb_if.write(ADDR32_SPI_CTRL,
                             build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b0),
                             err, 1'b0, 1'b1);
                wait_pclk_cycles(2);
            end
        join_any
        disable fork;
    end
    check_bit ("ABORT_M_DONE [hit m_state=M_DONE & !m_en]", hit_done_abort, 1'b1);
    check_cond("ABORT_M_DONE [m_state=M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE);
    check_eq4 ("ABORT_M_DONE [CS_out=1111]", u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit ("ABORT_M_DONE [MOSI_out=0]",  u_dut.MOSI_out,   1'b0);
    check_bit ("ABORT_M_DONE [SPI_BUSY=0]",  u_dut.w_spi_busy, 1'b0);
    check_bit ("ABORT_M_DONE [rx_empty=1]",  u_dut.u_apb_interface.w_rx_empty, 1'b1);

    // Loại bỏ từ 1 bị cắt ngay sườn lấy mẫu cuối (DUT đã hủy rx_push và khóa MOSI_out=0)
    if (spi_s_bfm.rx_size() > 0) begin
        spi_s_bfm.pop_rx(aborted_rx);
    end

    // Hồi phục: bật lại SPI_EN = 1 -> phát sạch từ 2 (0x32 <-> 0xC2) còn trong TX_fifo
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("ABORT_M_DONE_RECOV_SLV2", 32'h0000_0032);
    apb_if.read_check ("ABORT_M_DONE_RECOV_RX2",  ADDR32_SPI_RXDATA, 32'h0000_00C2, 1'b0);

    // -------------------------------------------------------------------------
    // (d) Corner Case: Đổi trực tiếp ROLE = 1 -> 0 trong khi SPI_EN = 1 đang truyền dở
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_m_bfm.set_idle(1'b0); // Giữ CS_in = 1 để Slave không kích hoạt ngoài ý muốn
    cfg_dut_baud(16'd8);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_BEEF);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_F00D);

    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt === 5'd6));

    // Giữ SPI_EN = 1, chuyển trực tiếp ROLE = 0 (Slave) ngay giữa M_TRANSFER
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    wait_pclk_cycles(1);

    check_cond("ABORT_ROLE_SW [m_state=M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE);
    check_eq4 ("ABORT_ROLE_SW [CS_out=1111]",     u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit ("ABORT_ROLE_SW [MOSI_out=0]",      u_dut.MOSI_out,   1'b0);
    check_bit ("ABORT_ROLE_SW [SPI_BUSY=0]",      u_dut.w_spi_busy, 1'b0);
    check_bit ("ABORT_ROLE_SW [rx_empty=1]",      u_dut.u_apb_interface.w_rx_empty, 1'b1);
    check_int ("ABORT_ROLE_SW [SLV abort_cnt=1]", spi_s_bfm.abort_cnt, 1);

    // Chuyển lại ROLE = 1 (Master) và xác minh giao dịch mới chạy sạch sẽ
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_7788);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_1122);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("ABORT_ROLE_SW_RECOV_MOSI", 32'h0000_1122);
    apb_if.read_check ("ABORT_ROLE_SW_RECOV_MISO", ADDR32_SPI_RXDATA, 32'h0000_7788, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 04 (được gọi bởi tb_top.sv khi +TEST=BI04 hoặc ALL)
//==============================================================================
task automatic run_bi04();
    log_banner("BI04: SPI MASTER OPERATION");
    task_bi04_master_4modes();
    task_bi04_master_datalen();
    task_bi04_master_cs_sel();
    task_bi04_master_cs_gap();
    task_bi04_baud_clamp();
    task_bi04_baud_dyn_change();
    task_bi04_master_burst();
    task_bi04_master_abort();
endtask