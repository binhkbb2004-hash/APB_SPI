//==============================================================================
// File        : tc_bi01_reset_clk.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI01 - Reset & Clock Gating Directed Testcases (included in tb_top)
//                 - 1.1: task_bi01_por_default    (POR, 2-cyc sync, close/short pulse)
//                 - 1.2: task_bi01_mid_reset      (Reset mid Master/Slave/APB + recovery)
//                 - 2.1: task_bi01_manual_icg     (Manual gate off/on, B2B toggle)
//                 - 2.2: task_bi01_icg_override   (CLK_GATE_EN=0 while SPI_EN=1)
//                 - 2.3: task_bi01_safe_shutdown  (spi_en_d1 1-cyc cleanup + wake-up)
// Version     : 06/12/26
//==============================================================================

//------------------------------------------------------------------------------
// Helper nội bộ: Kiểm tra gated_clk hoàn toàn đóng băng ở mức 0 trong N chu kỳ PCLK
//------------------------------------------------------------------------------
task automatic bi01_verify_gated_clk_off(input string tag, input int num_cycles);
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

//------------------------------------------------------------------------------
// Helper nội bộ: Kiểm tra gated_clk đang hoạt động bình thường theo PCLK
//------------------------------------------------------------------------------
task automatic bi01_verify_gated_clk_on(input string tag);
    logic hi_val;
    logic lo_val;

    @(posedge PCLK); #4;
    hi_val = u_dut.u_clk_gating.gated_clk;
    @(negedge PCLK); #4;
    lo_val = u_dut.u_clk_gating.gated_clk;

    check_bit({tag, " [gated_clk high when PCLK=1]"}, hi_val, 1'b1);
    check_bit({tag, " [gated_clk low  when PCLK=0]"}, lo_val, 1'b0);
endtask

//------------------------------------------------------------------------------
// Helper nội bộ: Kiểm tra nhanh toàn bộ chân vật lý & trạng thái nghỉ sau Reset
//------------------------------------------------------------------------------
task automatic bi01_check_reset_pins(input string tag);
    check_bit({tag, " [rstn_sync=0]"},      u_dut.w_rstn_sync, 1'b0);
    check_eq4({tag, " [CS_out=4'b1111]"},   u_dut.CS_out,      `CS_OUT_IDLE);
    check_bit({tag, " [SCLK_out=0]"},       u_dut.SCLK_out,    1'b0);
    check_bit({tag, " [MOSI_out=0]"},       u_dut.MOSI_out,    1'b0);
    check_bit({tag, " [MISO_out=0]"},       u_dut.MISO_out,    1'b0);
    check_bit({tag, " [spi_irq=0]"},        spi_irq,           1'b0);
    check_bit({tag, " [SPI_BUSY=0]"},       u_dut.w_spi_busy,  1'b0);
    check_bit({tag, " [tx_empty=1]"},       u_dut.w_tx_empty, 1'b1);
    check_bit({tag, " [rx_empty=1]"},       u_dut.u_apb_interface.w_rx_empty, 1'b1);
    check_bit({tag, " [rx_overrun=0]"},     u_dut.u_apb_interface.u_register_bank.rx_overrun_reg, 1'b0);
endtask

//==============================================================================
// BI01 - 1.1: Power-on Reset & Default Values
//==============================================================================
task automatic task_bi01_por_default();
    log_section("BI01-1.1: Power-on Reset & Default Values");

    // --- Normal Case: Nhả PRESETn bất đồng bộ lệch sườn PCLK, kiểm tra 2 chu kỳ đồng bộ ---
    PRESETn = 1'b0;
    apb_if.reset_bus();
    spi_s_bfm.reset_bfm(1'b1);
    spi_m_bfm.reset_bus(1'b0);

    repeat (3) @(posedge PCLK);
    #3;
    bi01_check_reset_pins("POR_ASSERT");

    // Nhả PRESETn lệch sườn PCLK (+3 ns)
    #2;
    PRESETn = 1'b1;
    #1;
    check_bit("POR_REL_ASYNC [rstn_sync=0 ngay sau nha]", u_dut.w_rstn_sync, 1'b0);

    // Chu kỳ PCLK #1 sau khi nhả -> meta_dff_q=1, sync_dff_q (rstn_sync) vẫn = 0
    @(posedge PCLK); #4;
    check_bit("POR_REL_CYC1 [rstn_sync=0]", u_dut.w_rstn_sync, 1'b0);

    // Chu kỳ PCLK #2 sau khi nhả -> rstn_sync lên mức 1 đồng bộ
    @(posedge PCLK); #4;
    check_bit("POR_REL_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);

    // Kiểm tra giá trị mặc định toàn hệ thống
    apb_if.read_check("POR_DEF_SPI_CTRL",   ADDR32_SPI_CTRL,   `RST_SPI_CTRL_VAL,  1'b0);
    apb_if.read_check("POR_DEF_SPI_STATUS", ADDR32_SPI_STATUS, RST_SPI_STATUS_VAL, 1'b0);
    apb_if.read_check("POR_DEF_SPI_BAUD",   ADDR32_SPI_BAUD,   RST_SPI_BAUD_VAL,   1'b0);

    check_eq4("POR_DEF_CS_out",   u_dut.CS_out,   `CS_OUT_IDLE);
    check_bit("POR_DEF_SCLK_out", u_dut.SCLK_out, 1'b0);
    check_bit("POR_DEF_MOSI_out", u_dut.MOSI_out, 1'b0);
    check_bit("POR_DEF_MISO_out", u_dut.MISO_out, 1'b0);
    check_bit("POR_DEF_spi_irq",  spi_irq,        1'b0);

    u_cov.sample_reset_ctx(COV_RST_POR_IDLE);

    // --- Corner Case A: Nhả PRESETn sát sườn lên PCLK (trước posedge 1 ns) ---
    cfg_dut_baud(16'h002A);
    apb_if.read_check("POR_PRE_CLOSE_BAUD", ADDR32_SPI_BAUD, 32'h0000_002A, 1'b0);

    @(posedge PCLK); #4;
    PRESETn = 1'b0;
    apb_if.reset_bus();
    repeat (2) @(posedge PCLK);

    @(negedge PCLK); #(CLK_HALF_PERIOD - 1);
    PRESETn = 1'b1; // Nhả cách posedge PCLK đúng 1 ns
    check_bit("POR_CLOSE_PRE_EDGE [rstn_sync=0]", u_dut.w_rstn_sync, 1'b0);

    @(posedge PCLK); #4;
    check_bit("POR_CLOSE_CYC1 [rstn_sync=0]", u_dut.w_rstn_sync, 1'b0);
    @(posedge PCLK); #4;
    check_bit("POR_CLOSE_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);
    apb_if.read_check("POR_CLOSE_RESTORE_BAUD", ADDR32_SPI_BAUD, RST_SPI_BAUD_VAL, 1'b0);

    // --- Corner Case B: Xung PRESETn = 0 cực ngắn (< 1 chu kỳ PCLK = 5 ns) ---
    cfg_dut_baud(16'h0033);
    apb_if.read_check("POR_PRE_SHORT_BAUD", ADDR32_SPI_BAUD, 32'h0000_0033, 1'b0);

    @(posedge PCLK); #3;
    PRESETn = 1'b0; // Kéo thấp bất đồng bộ giữa 2 sườn lên PCLK
    #2;
    check_bit("POR_SHORT_ASYNC_ASSERT [rstn_sync=0 tuc thi]", u_dut.w_rstn_sync, 1'b0);
    #3;
    PRESETn = 1'b1; // Tổng độ rộng xung reset = 5 ns (< 20 ns T_PCLK)

    @(posedge PCLK); #4;
    check_bit("POR_SHORT_CYC1 [rstn_sync=0]", u_dut.w_rstn_sync, 1'b0);
    @(posedge PCLK); #4;
    check_bit("POR_SHORT_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);
    apb_if.read_check("POR_SHORT_RESTORE_BAUD", ADDR32_SPI_BAUD, RST_SPI_BAUD_VAL, 1'b0);
endtask

//==============================================================================
// BI01 - 1.2: On-the-Fly Reset During APB & SPI Activity
//==============================================================================
task automatic task_bi01_mid_reset();
    bit          to_flag;
    logic [31:0] rx_word;
    logic [31:0] slv_rx_word;
    int          k;

    log_section("BI01-1.2: On-the-Fly Reset During Master, Slave & APB Activity");

    // -------------------------------------------------------------------------
    // (a) Reset bất đồng bộ giữa khung SPI Master (M_TRANSFER)
    //     Tạo sẵn: word trong RX_fifo (rx_empty=0, spi_irq=1), word chờ trong TX_fifo,
    //     và khung hiện tại đang truyền giữa chừng (CS_out=4'b1110, SPI_BUSY=1)
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_A111);
    spi_s_bfm.push_tx(32'h0000_B222);
    spi_s_bfm.push_tx(32'h0000_C333);

    cfg_dut_baud(16'd6);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // RX_INT_EN=1
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_1111); // Word 1 hoàn tất -> vào RX_fifo
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_2222); // Word 2 đang truyền giữa chừng
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_3333); // Word 3 nằm chờ trong TX_fifo

    // Chờ Word 1 vào RX_fifo (rx_empty=0 -> spi_irq=1) và Word 2 đang giữa M_TRANSFER
    wait ((u_dut.u_apb_interface.w_rx_empty === 1'b0) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt >= 5'd4));
    check_bit("MID_MST_PRE [spi_irq=1]",   spi_irq,      1'b1);
    check_eq4("MID_MST_PRE [CS_out=1110]", u_dut.CS_out, `CS_OUT_SLAVE0);

    // Kéo PRESETn = 0 bất đồng bộ giữa khung
    #4;
    PRESETn = 1'b0;
    apb_if.reset_bus();
    spi_s_bfm.reset_bfm(1'b1);
    #5;
    bi01_check_reset_pins("MID_MST_ASSERT");
    check_cond("MID_MST_ASSERT [m_state=M_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_IDLE);
    u_cov.sample_reset_ctx(COV_RST_MID_MASTER);

    // Nhả PRESETn và chờ đúng 2 chu kỳ PCLK -> khởi phát ngay giao dịch Master mới
    repeat (2) @(posedge PCLK); #3;
    PRESETn = 1'b1;
    repeat (2) @(posedge PCLK); #4;
    check_bit("MID_MST_REL_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);

    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_5A5A);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_A5A5);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("MID_MST_RECOVERY_RX", ADDR32_SPI_RXDATA, 32'h0000_5A5A, 1'b0);
    spi_s_bfm.check_rx("MID_MST_RECOVERY_SLV", 32'h0000_A5A5);

    // -------------------------------------------------------------------------
    // (b) Reset bất đồng bộ giữa khung SPI Slave (S_TRANSFER)
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0);

    cfg_dut_ctrl(5'd15, 1'b1, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1); // Slave, TX_INT_EN=1
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_CAFE);

    begin : blk_mid_slv_rst
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_F00D, slv_rx_word, 1'b0);
            end
            begin
                wait ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_TRANSFER) &&
                      (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt >= 5'd4));
                #4;
                PRESETn = 1'b0;
                spi_m_bfm.reset_bus(1'b0);
            end
        join_any
        disable fork;
    end

    #5;
    bi01_check_reset_pins("MID_SLV_ASSERT");
    check_cond("MID_SLV_ASSERT [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    u_cov.sample_reset_ctx(COV_RST_MID_SLAVE);

    // Nhả PRESETn và chờ đúng 2 chu kỳ PCLK -> khởi phát ngay giao dịch Slave mới
    repeat (2) @(posedge PCLK); #3;
    PRESETn = 1'b1;
    repeat (2) @(posedge PCLK); #4;
    check_bit("MID_SLV_REL_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);

    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_1234);
    spi_m_bfm.xfer_single(32'h0000_5678, slv_rx_word, 1'b0);
    check_eq32("MID_SLV_RECOVERY_MISO", slv_rx_word, 32'h0000_1234);
    apb_if.read_check("MID_SLV_RECOVERY_RX", ADDR32_SPI_RXDATA, 32'h0000_5678, 1'b0);

    // -------------------------------------------------------------------------
    // (c) Reset bất đồng bộ trong lúc đang truy cập APB (kèm RX_OVERRUN = 1 & spi_irq = 1)
    //     Chạy nhanh 17 khung 1-bit Master để bật RX_FULL=1, RX_OVERRUN=1, spi_irq=1
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd0, 1'b1, 2'b00, 32'h0000_0001);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // 1-bit Master

    for (k = 0; k < 17; k++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0001);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    end
    check_bit("MID_APB_PRE [RX_OVERRUN=1]",
              u_dut.u_apb_interface.u_register_bank.rx_overrun_reg, 1'b1);
    check_bit("MID_APB_PRE [spi_irq=1]", spi_irq, 1'b1);

    // Khởi tạo giao dịch APB Write vào SPI_BAUD = 0x0055 và cắt Reset ngay giữa pha ACCESS
    apb_if.drive_setup(ADDR32_SPI_BAUD, 1'b1, 32'h0000_0055);
    @(posedge PCLK); #4;
    apb_if.PENABLE = 1'b1; // Đang ở pha ACCESS
    #5;
    PRESETn = 1'b0;
    apb_if.reset_bus();
    #5;
    bi01_check_reset_pins("MID_APB_ASSERT");
    u_cov.sample_reset_ctx(COV_RST_MID_APB);

    // Nhả PRESETn đủ 2 chu kỳ PCLK -> xác minh SPI_BAUD không bị chốt 0x55 và APB phục hồi ngay
    repeat (2) @(posedge PCLK); #3;
    PRESETn = 1'b1;
    repeat (2) @(posedge PCLK); #4;
    check_bit("MID_APB_REL_CYC2 [rstn_sync=1]", u_dut.w_rstn_sync, 1'b1);
    apb_if.read_check("MID_APB_RESTORE_STATUS", ADDR32_SPI_STATUS, RST_SPI_STATUS_VAL, 1'b0);
    apb_if.read_check("MID_APB_RESTORE_BAUD",   ADDR32_SPI_BAUD,   RST_SPI_BAUD_VAL,   1'b0);

    // Giao dịch APB mới ngay sau reset
    cfg_dut_baud(16'h0010);
    apb_if.read_check("MID_APB_RECOVERY_WR_RD", ADDR32_SPI_BAUD, 32'h0000_0010, 1'b0);
endtask

//==============================================================================
// BI01 - 2.1: Manual Clock Gate Enable/Disable (Idle Mode)
//==============================================================================
task automatic task_bi01_manual_icg();
    logic [31:0] ctrl_rd;
    bit          to_flag;
    int          gclk_edges;
    int          iter;

    log_section("BI01-2.1: Manual Clock Gate Enable/Disable (Idle Mode)");
    apply_system_reset();

    // --- Normal Case: SPI_EN = 0, tắt CLK_GATE_EN = 0 -> kiểm tra gated_clk đóng băng ---
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(1); // Chờ latch chốt mức 0 ở nửa chu kỳ PCLK=0
    bi01_verify_gated_clk_off("ICG_MANUAL_OFF", 5);

    apb_if.read_ok(ADDR32_SPI_CTRL, ctrl_rd);
    check_bit("ICG_MANUAL_OFF [SPI_CTRL.CLK_GATE_EN=0]", ctrl_rd[`CTRL_CLK_GATE_BIT], 1'b0);
    u_cov.sample_icg_mode(COV_ICG_IDLE_OFF);

    // Mở lại CLK_GATE_EN = 1 -> kiểm tra gated_clk chạy lại & SPI Master hoạt động bình thường
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(1);
    bi01_verify_gated_clk_on("ICG_MANUAL_ON");

    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_ABCD);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_1234);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("ICG_REENABLE_RX",  ADDR32_SPI_RXDATA, 32'h0000_ABCD, 1'b0);
    spi_s_bfm.check_rx("ICG_REENABLE_SLV", 32'h0000_1234);

    // Tắt SPI_EN = 0 và chờ spi_en_d1 về 0 trước khi chạy Corner Case
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    wait_pclk_cycles(2);

    // --- Corner Case: Đảo CLK_GATE_EN liên tục qua 6 giao dịch APB Back-to-Back ---
    gclk_edges = 0;
    begin : blk_icg_b2b
        fork
            begin
                forever begin
                    @(posedge u_dut.u_clk_gating.gated_clk);
                    gclk_edges++;
                end
            end
            begin
                // 6 lần ghi B2B (0, 1, 0, 1, 0, 1) -> mỗi lệnh 2 chu kỳ PCLK (tổng 12 PCLK)
                // Do trễ chốt cuối ACCESS, 3 pha mở clock x 2 chu kỳ = đúng 6 xung gated_clk
                for (iter = 0; iter < 6; iter++) begin
                    apb_if.write_ok(
                        ADDR32_SPI_CTRL,
                        build_ctrl(5'd15, 1'b0, 1'b0, iter[0], 1'b0, 1'b0, 1'b1, 2'b00, 1'b0),
                        (iter < 5),     
                        (iter == 0)     
                    );
                end
            end
        join_any
        disable fork;
    end

    check_int("ICG_B2B_TOGGLE [so xung gated_clk=6/12]", gclk_edges, 6);
    apb_if.read_ok(ADDR32_SPI_CTRL, ctrl_rd);
    check_bit("ICG_B2B_FINAL [CLK_GATE_EN=1]", ctrl_rd[`CTRL_CLK_GATE_BIT], 1'b1);
    check_eq4("ICG_B2B_FINAL [CS_out=1111]",   u_dut.CS_out, `CS_OUT_IDLE);
    check_bit("ICG_B2B_FINAL [SPI_BUSY=0]",    u_dut.w_spi_busy, 1'b0);
endtask

//==============================================================================
// BI01 - 2.2: Hardware Override Protection (CLK_GATE_EN = 0 while SPI_EN = 1)
//==============================================================================
task automatic task_bi01_icg_override();
    logic [31:0] ctrl_rd;
    bit          to_flag;

    log_section("BI01-2.2: Hardware Override Protection (CLK_GATE_EN=0 while SPI_EN=1)");
    apply_system_reset();

    // (a) Ghi đồng thời SPI_EN = 1 và CLK_GATE_EN = 0 trước khi truyền
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_5AA5);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_A55A);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    check_bit("ICG_OVR_PRE [w_clk_gate_en=1]", u_dut.w_clk_gate_en, 1'b1);
    u_cov.sample_icg_mode(COV_ICG_OVERRIDE);

    // Đọc lại SPI_CTRL[6] trong lúc đang chạy -> vẫn trả về 0 theo giá trị thanh ghi SW
    apb_if.read_ok(ADDR32_SPI_CTRL, ctrl_rd);
    check_bit("ICG_OVR_PRE [SPI_CTRL.CLK_GATE_EN=0]", ctrl_rd[`CTRL_CLK_GATE_BIT], 1'b0);
    check_bit("ICG_OVR_PRE [SPI_CTRL.SPI_EN=1]",      ctrl_rd[`CTRL_SPI_EN_BIT],   1'b1);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("ICG_OVR_PRE_RX",  ADDR32_SPI_RXDATA, 32'h0000_5AA5, 1'b0);
    spi_s_bfm.check_rx("ICG_OVR_PRE_SLV", 32'h0000_A55A);

    // (b) Ghi CLK_GATE_EN = 0 (giữ SPI_EN = 1) ngay trong lúc đang truyền M_TRANSFER
    spi_s_bfm.push_tx(32'h0000_BEEF);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_DEAD);

    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt >= 5'd3));
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    check_bit("ICG_OVR_MID [w_clk_gate_en=1]", u_dut.w_clk_gate_en, 1'b1);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("ICG_OVR_MID_RX",  ADDR32_SPI_RXDATA, 32'h0000_BEEF, 1'b0);
    spi_s_bfm.check_rx("ICG_OVR_MID_SLV", 32'h0000_DEAD);
endtask

//==============================================================================
// BI01 - 2.3: Safe Shutdown & Wake-up (spi_en_d1 1-cycle cleanup)
//==============================================================================
task automatic task_bi01_safe_shutdown();
    bit          to_flag;
    logic [31:0] slv_rx_word;
    logic [31:0] slv_rx_dummy;

    log_section("BI01-2.3: Safe Shutdown (spi_en_d1) & Wake-up (Master + Slave)");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case: Master đang giữa M_TRANSFER (CPOL=1, CS_out=4'b1110, SPI_BUSY=1)
    //     Ghi đồng thời SPI_EN=0 và CLK_GATE_EN=0 trong 1 lệnh APB duy nhất
    // -------------------------------------------------------------------------
    cfg_dut_baud(16'd6);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0); // CPOL=1
    wait_pclk_cycles(2);

    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_CAFE);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_DEAD);

    // Chờ vào giữa M_TRANSFER và SCLK_out đang ở mức tích cực (~CPOL = 0)
    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt >= 5'd3) &&
          (u_dut.SCLK_out === 1'b0));
    check_eq4("SD_MST_PRE [CS_out=1110]", u_dut.CS_out,     `CS_OUT_SLAVE0);
    check_bit("SD_MST_PRE [SPI_BUSY=1]",  u_dut.w_spi_busy, 1'b1);

    // 1 lệnh APB duy nhất: SPI_EN = 0 và CLK_GATE_EN = 0 (giữ CPOL = 1)
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0);

    // Ngay cuối chu kỳ ghi (T0 + 1ns): spi_en_d1 = 1 giữ CLK_GATE_EN = 1 thêm 1 chu kỳ
    check_bit("SD_MST_T0 [SPI_EN=0]",       u_dut.w_spi_en, 1'b0);
    check_bit("SD_MST_T0 [spi_en_d1=1]",    u_dut.u_apb_interface.u_register_bank.spi_en_d1, 1'b1);
    check_bit("SD_MST_T0 [CLK_GATE_EN=1]",  u_dut.w_clk_gate_en, 1'b1);
    u_cov.sample_icg_mode(COV_ICG_SHUTDOWN_D1);

    // Sau đúng 1 chu kỳ dọn dẹp (T1 + 1ns): CS_out->1111, SCLK_out->CPOL(1), BUSY->0, clock tắt
    @(posedge PCLK); #4;
    check_eq4("SD_MST_T1 [CS_out=1111]",    u_dut.CS_out,     `CS_OUT_IDLE);
    check_bit("SD_MST_T1 [SCLK_out=CPOL1]", u_dut.SCLK_out,   1'b1);
    check_bit("SD_MST_T1 [SPI_BUSY=0]",     u_dut.w_spi_busy, 1'b0);
    check_bit("SD_MST_T1 [MOSI_out=0]",     u_dut.MOSI_out,   1'b0);
    check_bit("SD_MST_T1 [spi_en_d1=0]",    u_dut.u_apb_interface.u_register_bank.spi_en_d1, 1'b0);
    check_bit("SD_MST_T1 [CLK_GATE_EN=0]",  u_dut.w_clk_gate_en, 1'b0);
    bi01_verify_gated_clk_off("SD_MST_OFF", 4);

    // -------------------------------------------------------------------------
    // (b) Corner Case 1: Đánh thức Master bằng SPI_EN = 1, CLK_GATE_EN = 0
    // -------------------------------------------------------------------------
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_1357);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    u_cov.sample_icg_mode(COV_ICG_WAKEUP_GATE0);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_2468);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("WAKE_GATE0_MST_RX",  ADDR32_SPI_RXDATA, 32'h0000_1357, 1'b0);
    spi_s_bfm.check_rx("WAKE_GATE0_MST_SLV", 32'h0000_2468);

    // -------------------------------------------------------------------------
    // (c) Corner Case 2: Lặp Safe Shutdown rồi đánh thức Master bằng SPI_EN = 1, CLK_GATE_EN = 1
    // -------------------------------------------------------------------------
    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_AAAA);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_5555);
    wait ((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER) &&
          (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt >= 5'd3));

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b1, 2'b00, 1'b0);
    @(posedge PCLK); #4;
    check_eq4("SD_MST2_T1 [CS_out=1111]", u_dut.CS_out, `CS_OUT_IDLE);
    bi01_verify_gated_clk_off("SD_MST2_OFF", 3);

    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b1, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_9BDF);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_8ACE);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    apb_if.read_check("WAKE_GATE1_MST_RX",  ADDR32_SPI_RXDATA, 32'h0000_9BDF, 1'b0);
    spi_s_bfm.check_rx("WAKE_GATE1_MST_SLV", 32'h0000_8ACE);

    // -------------------------------------------------------------------------
    // (d) Corner Case 3: Safe Shutdown khi Slave đang giữa S_TRANSFER + Đánh thức 2 cách
    // -------------------------------------------------------------------------
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0); // Về Slave IDLE
    spi_m_bfm.configure(1'b0, 1'b0, 5'd15);
    spi_m_bfm.set_idle(1'b0);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_FFFF);

    begin : blk_sd_slv1
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_A5A5, slv_rx_dummy, 1'b0);
            end
            begin
                wait ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_TRANSFER) &&
                      (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt >= 5'd3));
                cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
            end
        join_any
        disable fork;
    end

    check_bit("SD_SLV_T0 [spi_en_d1=1]",   u_dut.u_apb_interface.u_register_bank.spi_en_d1, 1'b1);
    check_bit("SD_SLV_T0 [CLK_GATE_EN=1]", u_dut.w_clk_gate_en, 1'b1);

    @(posedge PCLK); #4;
    check_bit("SD_SLV_T1 [SPI_BUSY=0]",    u_dut.w_spi_busy, 1'b0);
    check_bit("SD_SLV_T1 [MISO_out=0]",    u_dut.MISO_out,   1'b0);
    check_cond("SD_SLV_T1 [s_state=S_IDLE]",
               u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_IDLE);
    check_bit("SD_SLV_T1 [CLK_GATE_EN=0]", u_dut.w_clk_gate_en, 1'b0);
    spi_m_bfm.reset_bus(1'b0);
    bi01_verify_gated_clk_off("SD_SLV_OFF", 4);

    // Đánh thức Slave với SPI_EN = 1, CLK_GATE_EN = 0 (chờ 12 cyc để input_conditioner xả CS_in=1)
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    wait_pclk_cycles(12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_7788);
    spi_m_bfm.xfer_single(32'h0000_3344, slv_rx_word, 1'b0);
    check_eq32("WAKE_GATE0_SLV_MISO", slv_rx_word, 32'h0000_7788);
    apb_if.read_check("WAKE_GATE0_SLV_RX", ADDR32_SPI_RXDATA, 32'h0000_3344, 1'b0);

    // Safe Shutdown lần 2 trên Slave và đánh thức với SPI_EN = 1, CLK_GATE_EN = 1
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_C0DE);
    begin : blk_sd_slv2
        fork
            begin
                spi_m_bfm.xfer_single(32'h0000_F00D, slv_rx_dummy, 1'b0);
            end
            begin
                wait ((u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_state === `S_TRANSFER) &&
                      (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt >= 5'd3));
                cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
            end
        join_any
        disable fork;
    end
    @(posedge PCLK); #4;
    spi_m_bfm.reset_bus(1'b0);
    bi01_verify_gated_clk_off("SD_SLV2_OFF", 3);

    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    wait_pclk_cycles(12);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_99AA);
    spi_m_bfm.xfer_single(32'h0000_5566, slv_rx_word, 1'b0);
    check_eq32("WAKE_GATE1_SLV_MISO", slv_rx_word, 32'h0000_99AA);
    apb_if.read_check("WAKE_GATE1_SLV_RX", ADDR32_SPI_RXDATA, 32'h0000_5566, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 01 (được gọi bởi tb_top.sv khi +TEST=BI01 hoặc ALL)
//==============================================================================
task automatic run_bi01();
    log_banner("BI01: RESET & CLOCK GATING");
    task_bi01_por_default();
    task_bi01_mid_reset();
    task_bi01_manual_icg();
    task_bi01_icg_override();
    task_bi01_safe_shutdown();
endtask