//==============================================================================
// File        : tc_bi02_apb_reg.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI02 - AMBA 3 APB & Register Bank Directed Testcases
//                 - 1.1: task_bi02_apb_protocol  (Zero Wait-State Single/B2B,
//                                                 SETUP/ACCESS PRDATA, PADDR[31:8])
//                 - 1.2: task_bi02_apb_slverr    (WO read, RO write, unmapped,
//                                                 IDLE/SETUP PSLVERR=0, no corrupt)
//                 - 2.1: task_bi02_reg_rw_walk   (SPI_CTRL & SPI_BAUD Walking-1/0,
//                                                 All-1/0, Reserved read-as-0)
//                 - 2.2: task_bi02_status_ro_w1c (SPI_STATUS RO bits & W1C clear)
// Version     : 06/12/26
//==============================================================================

//==============================================================================
// BI02 - 1.1: Zero Wait-State Single & Back-to-Back Transfers + PADDR[31:8]
//==============================================================================
task automatic task_bi02_apb_protocol();
    logic [31:0] ctrl_cfg;
    logic [31:0] setup_rdata;
    logic [31:0] access_rdata;
    logic        err;
    bit          to_flag;
    int          b2b_psel_drop;
    int          b2b_cycles;

    log_section("BI02-1.1: Zero Wait-State Single, Back-to-Back & PADDR[31:8]");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case 1: Giao dịch đơn lẻ (IDLE -> SETUP -> ACCESS -> IDLE)
    //     qua cả 5 thanh ghi, kiểm tra PREADY=1 và PRDATA ổn định từ SETUP -> ACCESS
    // -------------------------------------------------------------------------
    // Tạo sẵn 1 word dữ liệu khác 0 trong RX_fifo (0x0000_A55A) để đọc SPI_RXDATA
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_A55A);
    cfg_dut_baud(16'h0006);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_1234);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("SINGLE_PREP_SLV", 32'h0000_1234);

    // Tắt SPI_EN = 0 để ghi TXDATA giữ nguyên trong TX_fifo không tự phát
    ctrl_cfg = build_ctrl(5'd7, 1'b1, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b10, 1'b0);
    apb_if.write_check("SINGLE_WR_CTRL",   ADDR32_SPI_CTRL,   ctrl_cfg,      1'b0);
    apb_if.write_check("SINGLE_WR_BAUD",   ADDR32_SPI_BAUD,   32'h0000_0018, 1'b0);
    apb_if.write_check("SINGLE_WR_TXDATA", ADDR32_SPI_TXDATA, 32'h0000_BEEF, 1'b0);
    apb_if.write_check("SINGLE_WR_STATUS", ADDR32_SPI_STATUS, 32'h0000_0000, 1'b0);

    // Đọc từng thanh ghi bằng drive_setup + drive_access để xác minh PRDATA ổn định
    // ngay tại pha SETUP (negedge SETUP) và khớp pha ACCESS (negedge ACCESS)
    apb_if.drive_setup(ADDR32_SPI_CTRL, 1'b0);
    setup_rdata = apb_if.PRDATA;
    apb_if.drive_access(access_rdata, err, 1'b0);
    check_bit ("SINGLE_RD_CTRL [PSLVERR]",    err,          1'b0);
    check_eq32("SINGLE_RD_CTRL [SETUP]",      setup_rdata,  ctrl_cfg);
    check_eq32("SINGLE_RD_CTRL [ACCESS]",     access_rdata, ctrl_cfg);

    apb_if.drive_setup(ADDR32_SPI_BAUD, 1'b0);
    setup_rdata = apb_if.PRDATA;
    apb_if.drive_access(access_rdata, err, 1'b0);
    check_bit ("SINGLE_RD_BAUD [PSLVERR]",    err,          1'b0);
    check_eq32("SINGLE_RD_BAUD [SETUP]",      setup_rdata,  32'h0000_0018);
    check_eq32("SINGLE_RD_BAUD [ACCESS]",     access_rdata, 32'h0000_0018);

    // TX_fifo có 1 word (TX_EMPTY=0), RX_fifo có 1 word (RX_EMPTY=0) -> STATUS = 0x0000_0000
    apb_if.drive_setup(ADDR32_SPI_STATUS, 1'b0);
    setup_rdata = apb_if.PRDATA;
    apb_if.drive_access(access_rdata, err, 1'b0);
    check_bit ("SINGLE_RD_STATUS [PSLVERR]",  err,          1'b0);
    check_eq32("SINGLE_RD_STATUS [SETUP]",    setup_rdata,  32'h0000_0000);
    check_eq32("SINGLE_RD_STATUS [ACCESS]",   access_rdata, 32'h0000_0000);

    apb_if.drive_setup(ADDR32_SPI_RXDATA, 1'b0);
    setup_rdata = apb_if.PRDATA;
    apb_if.drive_access(access_rdata, err, 1'b0);
    check_bit ("SINGLE_RD_RXDATA [PSLVERR]",  err,          1'b0);
    check_eq32("SINGLE_RD_RXDATA [SETUP]",    setup_rdata,  32'h0000_A55A);
    check_eq32("SINGLE_RD_RXDATA [ACCESS]",   access_rdata, 32'h0000_A55A);

    // -------------------------------------------------------------------------
    // (b) Normal Case 2: Chuỗi giao dịch Back-to-Back không chu kỳ nghỉ
    //     (SETUP -> ACCESS -> SETUP -> ACCESS) qua cả 5 địa chỉ thanh ghi
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_11AA);
    spi_s_bfm.push_tx(32'h0000_22BB);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_5501);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_5502);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("B2B_PREP_SLV1", 32'h0000_5501);
    spi_s_bfm.check_rx("B2B_PREP_SLV2", 32'h0000_5502);

    // Tắt SPI_EN = 0 trước khi chạy chuỗi 8 giao dịch B2B liên tiếp (16 chu kỳ PCLK)
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    ctrl_cfg = build_ctrl(5'd23, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 2'b11, 1'b0);

    b2b_psel_drop = 0;
    b2b_cycles    = 0;

    // Canh sườn PCLK để đo chính xác 8 giao dịch x 2 chu kỳ = 16 chu kỳ không có IDLE
    @(posedge PCLK); #4;
    begin : blk_apb_b2b
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    b2b_cycles++;
                    if (apb_if.PSEL !== 1'b1) b2b_psel_drop++;
                end
            end
            begin
                // Giao dịch 1 (no_lead_wait=1, keep_b2b=1): Write SPI_CTRL
                apb_if.write(ADDR32_SPI_CTRL, ctrl_cfg, err, 1'b1, 1'b1);
                check_bit("B2B_1_WR_CTRL [PSLVERR]", err, 1'b0);

                // Giao dịch 2: Read SPI_CTRL
                apb_if.read_check("B2B_2_RD_CTRL", ADDR32_SPI_CTRL, ctrl_cfg, 1'b0, 1'b1);

                // Giao dịch 3: Write SPI_BAUD
                apb_if.write_check("B2B_3_WR_BAUD", ADDR32_SPI_BAUD, 32'h0000_0025, 1'b0, 1'b1);

                // Giao dịch 4: Read SPI_BAUD
                apb_if.read_check("B2B_4_RD_BAUD", ADDR32_SPI_BAUD, 32'h0000_0025, 1'b0, 1'b1);

                // Giao dịch 5: Write SPI_TXDATA
                apb_if.write_check("B2B_5_WR_TXDATA", ADDR32_SPI_TXDATA, 32'h0000_CAFE, 1'b0, 1'b1);

                // Giao dịch 6: Read SPI_STATUS (TX_EMPTY=0, RX_EMPTY=0 -> 0x0000_0000)
                apb_if.read_check("B2B_6_RD_STATUS", ADDR32_SPI_STATUS, 32'h0000_0000, 1'b0, 1'b1);

                // Giao dịch 7: Read SPI_RXDATA word 1
                apb_if.read_check("B2B_7_RD_RXDATA1", ADDR32_SPI_RXDATA, 32'h0000_11AA, 1'b0, 1'b1);

                // Giao dịch 8 (keep_b2b=0 kết thúc về IDLE): Read SPI_RXDATA word 2
                apb_if.read_check("B2B_8_RD_RXDATA2", ADDR32_SPI_RXDATA, 32'h0000_22BB, 1'b0, 1'b0);
            end
        join_any
        disable fork;
    end

    check_int("B2B_ZERO_WAIT_CYCLES [8 xfer = 16 PCLK]", b2b_cycles,    16);
    check_int("B2B_NO_IDLE_BUBBLE [PSEL drop = 0]",      b2b_psel_drop, 0);

    // -------------------------------------------------------------------------
    // (c) Corner Case: Thay đổi 24 bit địa chỉ cao PADDR[31:8]
    //     (0xFFFF_FFxx, 0xA5A5_00xx, 0x5A5A_FFxx) -> giải mã chỉ theo PADDR[7:0]
    // -------------------------------------------------------------------------
    apply_system_reset();
    ctrl_cfg = build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b01, 1'b0);

    // Ghi SPI_CTRL qua 0xFFFF_FF00, đọc lại qua 0xA5A5_0000 và 0x5A5A_FF00
    apb_if.write_check("HIADDR_WR_CTRL_FFFF", 32'hFFFF_FF00, ctrl_cfg, 1'b0);
    apb_if.read_check ("HIADDR_RD_CTRL_A5A5", 32'hA5A5_0000, ctrl_cfg, 1'b0);
    apb_if.read_check ("HIADDR_RD_CTRL_5A5A", 32'h5A5A_FF00, ctrl_cfg, 1'b0);

    // Ghi SPI_BAUD qua 0xA5A5_0008, đọc lại qua 0x5A5A_FF08 và 0xFFFF_FF08
    apb_if.write_check("HIADDR_WR_BAUD_A5A5", 32'hA5A5_0008, 32'h0000_000A, 1'b0);
    apb_if.read_check ("HIADDR_RD_BAUD_5A5A", 32'h5A5A_FF08, 32'h0000_000A, 1'b0);
    apb_if.read_check ("HIADDR_RD_BAUD_FFFF", 32'hFFFF_FF08, 32'h0000_000A, 1'b0);

    // Đọc SPI_STATUS qua cả 3 tiền tố địa chỉ cao
    apb_if.read_check ("HIADDR_RD_STAT_FFFF", 32'hFFFF_FF04, RST_SPI_STATUS_VAL, 1'b0);
    apb_if.read_check ("HIADDR_RD_STAT_A5A5", 32'hA5A5_0004, RST_SPI_STATUS_VAL, 1'b0);
    apb_if.read_check ("HIADDR_RD_STAT_5A5A", 32'h5A5A_FF04, RST_SPI_STATUS_VAL, 1'b0);

    // Ghi SPI_TXDATA qua 0xFFFF_FF0C, truyền Master 1 khung, đọc SPI_RXDATA qua 0x5A5A_FF10
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b01, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_7E3C);
    apb_if.write_check("HIADDR_WR_TX_FFFF", 32'hFFFF_FF0C, 32'h0000_C3E7, 1'b0);
    apb_if.write_check("HIADDR_EN_CTRL",    32'hA5A5_0000,
                       build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b01, 1'b1), 1'b0);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("HIADDR_SLV_RX", 32'h0000_C3E7);
    apb_if.read_check ("HIADDR_RD_RX_5A5A", 32'h5A5A_FF10, 32'h0000_7E3C, 1'b0);
endtask

//==============================================================================
// BI02 - 1.2: Invalid Address & Access Violation (PSLVERR)
//==============================================================================
task automatic task_bi02_apb_slverr();
    logic [31:0] saved_ctrl;
    logic [31:0] saved_baud;
    logic [31:0] rdata;
    logic        err;
    bit          to_flag;
    logic [31:0] inv_addrs[0:6];
    int          i;

    log_section("BI02-1.2: Invalid Address & Access Violation (PSLVERR)");
    apply_system_reset();

    // Chuẩn bị trạng thái nền có dữ liệu thực trong CTRL, BAUD, TX_fifo và RX_fifo
    // để xác minh lệnh lỗi không hề làm biến đổi thanh ghi hoặc FIFO
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_CAFE);
    cfg_dut_baud(16'h0004);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_4321);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.check_rx("SLVERR_PREP_SLV", 32'h0000_4321);

    saved_ctrl = build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 2'b10, 1'b0);
    saved_baud = 32'h0000_003C;
    apb_if.write_ok(ADDR32_SPI_CTRL,   saved_ctrl);
    apb_if.write_ok(ADDR32_SPI_BAUD,   saved_baud);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_9876); // 1 word nằm chờ trong TX_fifo

    // -------------------------------------------------------------------------
    // (a) Corner Case 1: PSLVERR = 0 tuyệt đối trong pha IDLE dù PADDR sai/vi phạm
    // -------------------------------------------------------------------------
    @(posedge PCLK); #4;
    apb_if.PSEL    = 1'b0;
    apb_if.PENABLE = 1'b0;
    apb_if.PWRITE  = 1'b0;
    apb_if.PADDR   = 32'h0000_0014; // Địa chỉ không tồn tại khi IDLE
    @(negedge PCLK);
    check_bit ("SLVERR_IDLE_UNMAP [PSLVERR=0]", apb_if.PSLVERR, 1'b0);
    check_eq32("SLVERR_IDLE_UNMAP [PRDATA=0]",  apb_if.PRDATA,  32'h0000_0000);

    @(posedge PCLK); #4;
    apb_if.PWRITE  = 1'b0;
    apb_if.PADDR   = ADDR32_SPI_TXDATA; // Đặt sẵn đọc WO khi IDLE
    @(negedge PCLK);
    check_bit ("SLVERR_IDLE_WO_RD [PSLVERR=0]", apb_if.PSLVERR, 1'b0);

    @(posedge PCLK); #4;
    apb_if.PWRITE  = 1'b1;
    apb_if.PADDR   = ADDR32_SPI_RXDATA; // Đặt sẵn ghi RO khi IDLE
    @(negedge PCLK);
    check_bit ("SLVERR_IDLE_RO_WR [PSLVERR=0]", apb_if.PSLVERR, 1'b0);
    apb_if.reset_bus();

    // -------------------------------------------------------------------------
    // (b) Normal Case + Corner Case 2: Đọc WO (0x0C), Ghi RO (0x10), Đọc/Ghi địa chỉ sai
    //     Kiểm tra đồng thời: SETUP PSLVERR == 0, ACCESS PSLVERR == 1, PRDATA == 0
    // -------------------------------------------------------------------------
    // 1. Đọc thanh ghi WO (SPI_TXDATA 0x0C)
    apb_if.read(ADDR32_SPI_TXDATA, rdata, err);
    check_bit ("SLVERR_RD_WO [SETUP PSLVERR=0]",  apb_if.last_setup_slverr, 1'b0);
    check_bit ("SLVERR_RD_WO [ACCESS PSLVERR=1]", err,                      1'b1);
    check_eq32("SLVERR_RD_WO [PRDATA=0]",         rdata,                    32'h0000_0000);

    // 2. Ghi thanh ghi RO (SPI_RXDATA 0x10)
    apb_if.write(ADDR32_SPI_RXDATA, 32'hDEAD_BEEF, err);
    check_bit ("SLVERR_WR_RO [SETUP PSLVERR=0]",  apb_if.last_setup_slverr, 1'b0);
    check_bit ("SLVERR_WR_RO [ACCESS PSLVERR=1]", err,                      1'b1);

    // 3. Đọc và ghi các địa chỉ không tồn tại & địa chỉ lệch biên (phủ đủ PADDR[1:0] = 00, 01, 10, 11)
    inv_addrs[0] = 32'h0000_0014;
    inv_addrs[1] = 32'h0000_0018;
    inv_addrs[2] = 32'h0000_00FC;
    inv_addrs[3] = 32'h0000_0001; // Lệch biên +1 byte (PADDR[1:0]=2'b01, giữa 0x00 và 0x04)
    inv_addrs[4] = 32'h0000_0006; // Lệch biên +2 byte (PADDR[1:0]=2'b10, giữa 0x04 và 0x08)
    inv_addrs[5] = 32'h0000_000F; // Lệch biên +3 byte (PADDR[1:0]=2'b11, giữa 0x0C và 0x10)
    inv_addrs[6] = 32'hFFFF_FF14; // Địa chỉ sai kèm 24-bit cao khác 0

    for (i = 0; i < 7; i++) begin
        apb_if.write(inv_addrs[i], 32'hBAD0_0000 | i, err);
        check_bit($sformatf("SLVERR_WR_INV_0x%02h [SETUP=0]",  inv_addrs[i][7:0]),
                  apb_if.last_setup_slverr, 1'b0);
        check_bit($sformatf("SLVERR_WR_INV_0x%02h [ACCESS=1]", inv_addrs[i][7:0]),
                  err, 1'b1);

        apb_if.read(inv_addrs[i], rdata, err);
        check_bit ($sformatf("SLVERR_RD_INV_0x%02h [SETUP=0]",  inv_addrs[i][7:0]),
                   apb_if.last_setup_slverr, 1'b0);
        check_bit ($sformatf("SLVERR_RD_INV_0x%02h [ACCESS=1]", inv_addrs[i][7:0]),
                   err, 1'b1);
        check_eq32($sformatf("SLVERR_RD_INV_0x%02h [PRDATA=0]", inv_addrs[i][7:0]),
                   rdata, 32'h0000_0000);
    end

    // -------------------------------------------------------------------------
    // (c) Corner Case 3: Xác minh toàn bộ thanh ghi & TX/RX FIFO không bị biến đổi
    // -------------------------------------------------------------------------
    apb_if.read_check("SLVERR_PRESERVE_CTRL",   ADDR32_SPI_CTRL,   saved_ctrl,      1'b0);
    apb_if.read_check("SLVERR_PRESERVE_BAUD",   ADDR32_SPI_BAUD,   saved_baud,      1'b0);
    apb_if.read_check("SLVERR_PRESERVE_STATUS", ADDR32_SPI_STATUS, 32'h0000_0000,   1'b0);
    apb_if.read_check("SLVERR_PRESERVE_RXDATA", ADDR32_SPI_RXDATA, 32'h0000_CAFE,   1'b0);
    check_eq32("SLVERR_PRESERVE_TX_FWFT", u_dut.w_tx_data, 32'h0000_9876);
endtask

//==============================================================================
// BI02 - 2.1: SPI_CTRL (0x00) & SPI_BAUD (0x08) Walking-1/0 + Reserved Bits
//==============================================================================
task automatic task_bi02_reg_rw_walk();
    int          b;
    logic [31:0] pat;
    bit          saved_verbose;

    log_section("BI02-2.1: SPI_CTRL & SPI_BAUD Walking-1/0 & Reserved Bits");
    apply_system_reset();

    // Tạm tắt verbose trong vòng lặp Walking-1/0 (chỉ in FAIL nếu có + 1 dòng tóm tắt)
    saved_verbose = g_verbose;

    // -------------------------------------------------------------------------
    // (a) SPI_CTRL (0x00): R/W = [13:0] (0x0000_3FFF), Reserved = [31:14]
    // -------------------------------------------------------------------------
    g_verbose = 1'b0;
    for (b = 0; b < 14; b++) begin
        pat = (32'h0000_0001 << b);
        apb_if.write_check($sformatf("CTRL_WALK1_B%02d", b), ADDR32_SPI_CTRL, pat, 1'b0);
        apb_if.read_check ($sformatf("CTRL_WALK1_B%02d", b), ADDR32_SPI_CTRL, pat, 1'b0);
    end
    for (b = 0; b < 14; b++) begin
        pat = 32'h0000_3FFF & ~(32'h0000_0001 << b);
        apb_if.write_check($sformatf("CTRL_WALK0_B%02d", b), ADDR32_SPI_CTRL, pat, 1'b0);
        apb_if.read_check ($sformatf("CTRL_WALK0_B%02d", b), ADDR32_SPI_CTRL, pat, 1'b0);
    end
    g_verbose = saved_verbose;
    log_info("Hoan tat Walking-1 & Walking-0 cho SPI_CTRL[13:0] (28 mau)");

    // All-1s, All-0s và Corner Case ghi bit 1 vào vùng Reserved [31:14]
    apb_if.write_check("CTRL_ALL1_WR", ADDR32_SPI_CTRL, 32'hFFFF_FFFF, 1'b0);
    apb_if.read_check ("CTRL_ALL1_RD", ADDR32_SPI_CTRL, 32'h0000_3FFF, 1'b0);

    apb_if.write_check("CTRL_ALL0_WR", ADDR32_SPI_CTRL, 32'h0000_0000, 1'b0);
    apb_if.read_check ("CTRL_ALL0_RD", ADDR32_SPI_CTRL, 32'h0000_0000, 1'b0);

    // Đưa CLK_GATE_EN = 1 trở lại và ghi mức 1 vào toàn bộ bit Reserved [31:14]
    apb_if.write_check("CTRL_RSVD_WR", ADDR32_SPI_CTRL, 32'hFFFF_C000 | `RST_SPI_CTRL_VAL, 1'b0);
    apb_if.read_check ("CTRL_RSVD_RD", ADDR32_SPI_CTRL, `RST_SPI_CTRL_VAL, 1'b0);

    // -------------------------------------------------------------------------
    // (b) SPI_BAUD (0x08): R/W = [15:0] (0x0000_FFFF), Reserved = [31:16]
    // -------------------------------------------------------------------------
    g_verbose = 1'b0;
    for (b = 0; b < 16; b++) begin
        pat = (32'h0000_0001 << b);
        apb_if.write_check($sformatf("BAUD_WALK1_B%02d", b), ADDR32_SPI_BAUD, pat, 1'b0);
        apb_if.read_check ($sformatf("BAUD_WALK1_B%02d", b), ADDR32_SPI_BAUD, pat, 1'b0);
    end
    for (b = 0; b < 16; b++) begin
        pat = 32'h0000_FFFF & ~(32'h0000_0001 << b);
        apb_if.write_check($sformatf("BAUD_WALK0_B%02d", b), ADDR32_SPI_BAUD, pat, 1'b0);
        apb_if.read_check ($sformatf("BAUD_WALK0_B%02d", b), ADDR32_SPI_BAUD, pat, 1'b0);
    end
    g_verbose = saved_verbose;
    log_info("Hoan tat Walking-1 & Walking-0 cho SPI_BAUD[15:0] (32 mau)");

    // All-1s, All-0s và Corner Case ghi bit 1 vào vùng Reserved [31:16]
    apb_if.write_check("BAUD_ALL1_WR", ADDR32_SPI_BAUD, 32'hFFFF_FFFF, 1'b0);
    apb_if.read_check ("BAUD_ALL1_RD", ADDR32_SPI_BAUD, 32'h0000_FFFF, 1'b0);

    apb_if.write_check("BAUD_ALL0_WR", ADDR32_SPI_BAUD, 32'h0000_0000, 1'b0);
    apb_if.read_check ("BAUD_ALL0_RD", ADDR32_SPI_BAUD, 32'h0000_0000, 1'b0);

    apb_if.write_check("BAUD_RSVD_WR", ADDR32_SPI_BAUD, 32'hA5A5_1234, 1'b0);
    apb_if.read_check ("BAUD_RSVD_RD", ADDR32_SPI_BAUD, 32'h0000_1234, 1'b0);
endtask

//==============================================================================
// BI02 - 2.2: SPI_STATUS (0x04) RO Protection & W1C Attribute
//==============================================================================
task automatic task_bi02_status_ro_w1c();
    logic [31:0] st;
    bit          to_flag;
    int          k;

    log_section("BI02-2.2: SPI_STATUS (0x04) RO Protection & W1C Attribute");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case 1: Ghi 0xFFFF_FFFF và 0x0000_0000 khi nghỉ (không có tràn)
    // -------------------------------------------------------------------------
    apb_if.write_check("STAT_IDLE_WR_ALL1", ADDR32_SPI_STATUS, 32'hFFFF_FFFF, 1'b0);
    apb_if.read_check ("STAT_IDLE_RD_ALL1", ADDR32_SPI_STATUS, RST_SPI_STATUS_VAL, 1'b0);

    apb_if.write_check("STAT_IDLE_WR_ALL0", ADDR32_SPI_STATUS, 32'h0000_0000, 1'b0);
    apb_if.read_check ("STAT_IDLE_RD_ALL0", ADDR32_SPI_STATUS, RST_SPI_STATUS_VAL, 1'b0);

    // -------------------------------------------------------------------------
    // (b) Normal Case 2: Bảo vệ RO khi TX_EMPTY=0, SPI_BUSY=1 và RX_EMPTY=0
    // -------------------------------------------------------------------------
    // Nạp 1 word vào TX_fifo khi SPI_EN=0 -> TX_EMPTY=0, RX_EMPTY=1 -> STATUS = 0x04
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_55AA);
    apb_if.write_check("STAT_TXNE_WR_ALL1", ADDR32_SPI_STATUS, 32'hFFFF_FFFF, 1'b0);
    apb_if.read_check ("STAT_TXNE_RD_ALL1", ADDR32_SPI_STATUS, 32'h0000_0004, 1'b0);

    // Chạy 1 khung Master chậm (DIVISOR=20) để kiểm tra bảo vệ RO khi SPI_BUSY=1
    spi_s_bfm.configure(1'b0, 1'b0, 5'd15, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_A1B2);
    cfg_dut_baud(16'd20);
    cfg_dut_ctrl(5'd15, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

    wait (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER);
    apb_if.write_check("STAT_BUSY_WR_ALL0", ADDR32_SPI_STATUS, 32'h0000_0000, 1'b0);
    apb_if.read_status(st);
    check_bit("STAT_BUSY_PROTECT [SPI_BUSY=1]", st[`STAT_SPI_BUSY_BIT], 1'b1);

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    // Sau khi xong: TX_EMPTY=1, RX_EMPTY=0, SPI_BUSY=0 -> STATUS = 0x0000_0001
    apb_if.write_check("STAT_RXNE_WR_ALL1", ADDR32_SPI_STATUS, 32'hFFFF_FFFF, 1'b0);
    apb_if.read_check ("STAT_RXNE_RD_ALL1", ADDR32_SPI_STATUS, 32'h0000_0001, 1'b0);

    // -------------------------------------------------------------------------
    // (c) Corner Case: Khi RX_OVERRUN = 1, ghi PWDATA[5] = 0 KHÔNG được xóa cờ;
    //     chỉ khi ghi PWDATA[5] = 1 mới xóa RX_OVERRUN về 0 theo chuẩn W1C
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd0, 1'b1, 2'b00, 32'h0000_0001);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);

    // Chạy 17 khung 1-bit không đọc RX -> RX_FULL=1, RX_OVERRUN=1, TX_EMPTY=1 -> 0x29
    for (k = 0; k < 17; k++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0001);
        wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    end
    apb_if.read_check("STAT_OVR_SET", ADDR32_SPI_STATUS, 32'h0000_0029, 1'b0);

    // Ghi 0xFFFF_FFDF (mọi bit = 1 trừ bit 5 = 0) -> RX_OVERRUN phải giữ nguyên mức 1
    apb_if.write_check("STAT_OVR_WR_BIT5_0_A", ADDR32_SPI_STATUS, 32'hFFFF_FFDF, 1'b0);
    apb_if.read_check ("STAT_OVR_STILL_1_A",   ADDR32_SPI_STATUS, 32'h0000_0029, 1'b0);

    // Ghi 0x0000_0000 -> RX_OVERRUN vẫn phải giữ nguyên mức 1
    apb_if.write_check("STAT_OVR_WR_BIT5_0_B", ADDR32_SPI_STATUS, 32'h0000_0000, 1'b0);
    apb_if.read_check ("STAT_OVR_STILL_1_B",   ADDR32_SPI_STATUS, 32'h0000_0029, 1'b0);

    // Ghi W1C (bit 5 = 1: 0x0000_0020) -> xóa sạch RX_OVERRUN về 0, giữ nguyên RX_FULL/TX_EMPTY (0x09)
    apb_if.write_check("STAT_OVR_WR_W1C_1",    ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK, 1'b0);
    apb_if.read_check ("STAT_OVR_CLEARED_0",   ADDR32_SPI_STATUS, 32'h0000_0009, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 02 (được gọi bởi tb_top.sv khi +TEST=BI02 hoặc ALL)
//==============================================================================
task automatic run_bi02();
    log_banner("BI02: AMBA 3 APB & REGISTER BANK");
    task_bi02_apb_protocol();
    task_bi02_apb_slverr();
    task_bi02_reg_rw_walk();
    task_bi02_status_ro_w1c();
endtask