//==============================================================================
// File        : tc_bi03_fifo_irq.sv
// Location    : Code/tb/tests/
// Project     : APB-SPI Hardware IP
// Description : BI03 - TX/RX FIFO & Interrupt (IRQ) Directed Testcases
//                 - 1.1: task_bi03_fifo_fill_drain     (16-word Fill/Drain, FWFT,
//                                                       5-bit pointer wraparound)
//                 - 1.2: task_bi03_fifo_ovf_udf_simul  (TX full drop, RX empty rd,
//                                                       Simul R/W at mid/full/empty)
//                 - 2.1: task_bi03_rx_overrun_prio     (RX_OVERRUN, 16-word keep,
//                                                       W1C clear, HW/SW collision)
//                 - 3.1: task_bi03_irq_sources         (3 IRQ sources, masking,
//                                                       multi-source level OR)
//                 - 3.2: task_bi03_irq_spi_en_gate     (Master gating by SPI_EN)
// Version     : 08/12/26
//==============================================================================

//------------------------------------------------------------------------------
// Helper nội bộ: Canh đúng chu kỳ (m_state=M_TRANSFER, m_bit_cnt, SCLK_out, baud_cnt)
// để căn pha ACCESS của APB rơi trùng chính xác 1 chu kỳ tx_pop / rx_push
//------------------------------------------------------------------------------
task automatic bi03_wait_master_point (
    input logic [4:0]  tgt_bit,
    input logic        tgt_sclk,
    input logic [15:0] tgt_baud_cnt,
    input string       tag
);
    int cyc;
    cyc = 0;
    @(posedge PCLK); #1;
    while (!((u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state   === `M_TRANSFER) &&
             (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_bit_cnt === tgt_bit)     &&
             (u_dut.SCLK_out                                    === tgt_sclk)    &&
             (u_dut.u_spi_core.u_baud_gen.baud_cnt              === tgt_baud_cnt)) &&
           (cyc < DEFAULT_TIMEOUT_CYC)) begin
        @(posedge PCLK); #1;
        cyc++;
    end
    if (cyc >= DEFAULT_TIMEOUT_CYC) begin
        log_fail($sformatf("%s TIMEOUT cho diem canh Master (bit=%0d, sclk=%b, baud_cnt=%0d)",
                           tag, tgt_bit, tgt_sclk, tgt_baud_cnt));
    end
endtask

//------------------------------------------------------------------------------
// Helper nội bộ: Nạp đầy 16 word phân biệt vào RX_fifo bằng Master 8-bit tốc độ cao
//------------------------------------------------------------------------------
task automatic bi03_fill_rx_fifo_16 (
    input logic [31:0] base_tx,
    input logic [31:0] base_rx
);
    int i;
    bit to_flag;

    spi_s_bfm.reset_bfm(1'b1);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < 16; i++) begin
        spi_s_bfm.push_tx(base_rx + i);
    end

    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0); // SPI_EN=0
    for (i = 0; i < 16; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, base_tx + i);
    end
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // Auto-start Burst 16 từ
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    spi_s_bfm.clear_queues();
endtask

//==============================================================================
// BI03 - 1.1: Fill-to-Full, Drain-to-Empty & FWFT Operation + Pointer Wraparound
//==============================================================================
task automatic task_bi03_fifo_fill_drain();
    int          i;
    logic [31:0] st;
    logic [31:0] tx_w;
    logic [31:0] rx_w;
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI03-1.1: TX/RX FIFO Fill-to-Full, Drain-to-Empty, FWFT & Wraparound");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case: Nạp 16 word 32-bit vào TX_fifo (SPI_EN=0), kiểm tra cờ & FWFT
    // -------------------------------------------------------------------------
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);

    check_eq32("FIFO_INIT [tx_data=0 khi rong]", u_dut.w_tx_data, 32'h0000_0000);
    apb_if.read_check("FIFO_INIT [STATUS=0x05]", ADDR32_SPI_STATUS, 32'h0000_0005, 1'b0);

    saved_verbose = g_verbose;
    g_verbose     = 1'b0;
    for (i = 0; i < 16; i++) begin
        tx_w = 32'hA000_0001 + i;
        apb_if.write_ok(ADDR32_SPI_TXDATA, tx_w);
        apb_if.read_status(st);

        // Word 1 hạ TX_EMPTY ngay lập tức; word 16 bật TX_FULL; FWFT luôn xuất sẵn word 0
        check_bit ($sformatf("TX_FILL_%02d [TX_EMPTY=0]", i), st[`STAT_TX_EMPTY_BIT], 1'b0);
        check_bit ($sformatf("TX_FILL_%02d [TX_FULL]",    i), st[`STAT_TX_FULL_BIT],  (i == 15));
        check_eq32($sformatf("TX_FILL_%02d [FWFT=W0]",    i), u_dut.w_tx_data,       32'hA000_0001);
    end
    g_verbose = saved_verbose;
    check_bit("TX_FILL_16 [TX_FULL=1]",  u_dut.u_apb_interface.w_tx_full,  1'b1);
    check_bit("TX_FILL_16 [TX_EMPTY=0]", u_dut.u_apb_interface.w_tx_empty, 1'b0);
    check_eq32("TX_FILL_16 [FWFT=W0]",   u_dut.w_tx_data,                  32'hA000_0001);

    // Chuyển toàn bộ 16 word 32-bit sang RX_fifo qua giao tiếp Master <-> Slave BFM
    spi_s_bfm.configure(1'b0, 1'b0, 5'd31, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < 16; i++) begin
        spi_s_bfm.push_tx(32'h5000_0001 + i);
    end
    cfg_dut_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    // Sau Burst 16 từ: TX_EMPTY=1, TX_FULL=0, RX_EMPTY=0, RX_FULL=1 -> STATUS = 0x09
    apb_if.read_check("FIFO_POST_16 [STATUS=0x09]", ADDR32_SPI_STATUS, 32'h0000_0009, 1'b0);

    // Kiểm tra đủ 16 word ở Slave BFM và rút đủ 16 word từ RX_fifo theo đúng thứ tự FIFO
    g_verbose = 1'b0;
    for (i = 0; i < 16; i++) begin
        spi_s_bfm.check_rx($sformatf("SLV_RX16_%02d", i), 32'hA000_0001 + i);
        apb_if.read_check ($sformatf("DUT_RX16_%02d", i), ADDR32_SPI_RXDATA, 32'h5000_0001 + i, 1'b0);
        apb_if.read_status(st);
        check_bit($sformatf("RX_DRAIN_%02d [RX_FULL=0]", i), st[`STAT_RX_FULL_BIT],  1'b0);
        check_bit($sformatf("RX_DRAIN_%02d [RX_EMPTY]",  i), st[`STAT_RX_EMPTY_BIT], (i == 15));
    end
    g_verbose = saved_verbose;
    log_info("Hoan tat Fill-to-Full / Drain-to-Empty 16 words 32-bit va FWFT");

    // -------------------------------------------------------------------------
    // (b) Corner Case: Xoay vòng con trỏ 5-bit qua mọi pha MSB (0->1 và 1->0)
    //     Hiện tại cả TX/RX wr_ptr = rd_ptr = 5'd16 (MSB = 1)
    //     - Đợt A: chạy 12 word -> ptr: 16 -> 28 (MSB = 1)
    //     - Đợt B: nạp đầy 16 word -> wr_ptr: 28 -> 12 (xoay vòng 31->0, MSB 1->0)
    //       làm bật TX_FULL với wr_ptr[4]=0 != rd_ptr[4]=1; truyền sang RX_fifo
    //       làm bật RX_FULL qua biên xoay vòng 31->0; đọc sạch -> ptr = 12 (MSB = 0)
    //     - Đợt C: nạp thêm 8 word -> wr_ptr: 12 -> 20 (xoay vòng 15->16, MSB 0->1)
    // -------------------------------------------------------------------------
    check_cond("WRAP_PRE [TX/RX ptr=16, MSB=1]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === 5'd16) &&
               (u_dut.u_apb_interface.u_rx_fifo.wr_ptr === 5'd16));

    // Đợt A: 12 word (8-bit cho gọn tốc độ mô phỏng)
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < 12; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0010 + i);
        spi_s_bfm.push_tx(32'h0000_0080 + i);
    end
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    g_verbose = 1'b0;
    for (i = 0; i < 12; i++) begin
        spi_s_bfm.check_rx($sformatf("WRAP_A_SLV_%02d", i), 32'h0000_0010 + i);
        apb_if.read_check ($sformatf("WRAP_A_RX_%02d",  i), ADDR32_SPI_RXDATA, 32'h0000_0080 + i, 1'b0);
    end
    g_verbose = saved_verbose;
    check_cond("WRAP_A_POST [ptr=28]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === 5'd28) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === 5'd28));

    // Đợt B: Nạp 16 word vượt biên 31 -> 0 (wr_ptr = 5'd12, rd_ptr = 5'd28 -> FULL!)
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    for (i = 0; i < 16; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0030 + i);
        spi_s_bfm.push_tx(32'h0000_00A0 + i);
    end
    check_bit ("WRAP_B_TX_FULL [MSB 0!=1]", u_dut.u_apb_interface.w_tx_full, 1'b1);
    check_cond("WRAP_B_TX_PTR [wr=12, rd=28]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === 5'd12) &&
               (u_dut.u_apb_interface.u_tx_fifo.rd_ptr === 5'd28));

    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_bit ("WRAP_B_RX_FULL [MSB 0!=1]", u_dut.u_apb_interface.w_rx_full, 1'b1);
    check_cond("WRAP_B_RX_PTR [wr=12, rd=28]",
               (u_dut.u_apb_interface.u_rx_fifo.wr_ptr === 5'd12) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === 5'd28));

    g_verbose = 1'b0;
    for (i = 0; i < 16; i++) begin
        spi_s_bfm.check_rx($sformatf("WRAP_B_SLV_%02d", i), 32'h0000_0030 + i);
        apb_if.read_check ($sformatf("WRAP_B_RX_%02d",  i), ADDR32_SPI_RXDATA, 32'h0000_00A0 + i, 1'b0);
    end
    g_verbose = saved_verbose;
    apb_if.read_check("WRAP_B_POST [STATUS=0x05]", ADDR32_SPI_STATUS, 32'h0000_0005, 1'b0);

    // Đợt C: Nạp thêm 8 word quay tiếp qua biên 15 -> 16 (ptr: 12 -> 20)
    for (i = 0; i < 8; i++) begin
        spi_s_bfm.push_tx(32'h0000_00C0 + i);
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0050 + i);
    end
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    g_verbose = 1'b0;
    for (i = 0; i < 8; i++) begin
        spi_s_bfm.check_rx($sformatf("WRAP_C_SLV_%02d", i), 32'h0000_0050 + i);
        apb_if.read_check ($sformatf("WRAP_C_RX_%02d",  i), ADDR32_SPI_RXDATA, 32'h0000_00C0 + i, 1'b0);
    end
    g_verbose = saved_verbose;
    check_cond("WRAP_C_POST [ptr=20, da xoay qua ca 2 pha MSB]",
               (u_dut.u_apb_interface.u_tx_fifo.rd_ptr === 5'd20) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === 5'd20));
endtask

//==============================================================================
// BI03 - 1.2: Overflow Write, Underflow Read & Simultaneous Push/Pop
//==============================================================================
task automatic task_bi03_fifo_ovf_udf_simul();
    int          i;
    logic [31:0] rd_val;
    logic        err;
    logic [4:0]  pre_wr;
    logic [4:0]  pre_rd;
    bit          hit_simul;
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI03-1.2: Overflow/Underflow Protection & Simultaneous Push/Pop");

    // -------------------------------------------------------------------------
    // (a) Normal Case: Ghi word 17 khi TX_FULL=1 (PSLVERR=0, drop âm thầm, bảo toàn 16 từ)
    //                  & Đọc SPI_RXDATA khi RX_EMPTY=1 (PSLVERR=0, PRDATA=0, giữ rd_ptr)
    // -------------------------------------------------------------------------
    apply_system_reset();
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);

    // Đọc khi RX_EMPTY = 1 -> PSLVERR = 0, PRDATA = 0, rd_ptr giữ nguyên 0
    pre_rd = u_dut.u_apb_interface.u_rx_fifo.rd_ptr;
    apb_if.read_check("RX_UDF_RD1", ADDR32_SPI_RXDATA, 32'h0000_0000, 1'b0);
    apb_if.read_check("RX_UDF_RD2", ADDR32_SPI_RXDATA, 32'h0000_0000, 1'b0);
    check_cond("RX_UDF [rd_ptr giu nguyen, rx_empty=1]",
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === pre_rd) &&
               (u_dut.u_apb_interface.w_rx_empty === 1'b1));

    // Nạp đầy 16 word vào TX_fifo
    for (i = 0; i < 16; i++) begin
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0040 + i);
    end
    pre_wr = u_dut.u_apb_interface.u_tx_fifo.wr_ptr;
    check_bit("TX_OVF_PRE [TX_FULL=1]", u_dut.u_apb_interface.w_tx_full, 1'b1);

    // Ghi word thứ 17 & 18 khi TX_FULL = 1 -> PSLVERR = 0, wr_ptr giữ nguyên, dữ liệu cũ bảo toàn
    apb_if.write_check("TX_OVF_W17", ADDR32_SPI_TXDATA, 32'h0000_00EE, 1'b0);
    apb_if.write_check("TX_OVF_W18", ADDR32_SPI_TXDATA, 32'h0000_00FF, 1'b0);
    check_cond("TX_OVF [wr_ptr khong doi, tx_full=1]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === pre_wr) &&
               (u_dut.u_apb_interface.w_tx_full === 1'b1));

    // Phát hết 16 word sang Slave BFM để xác minh 16 từ cũ bảo toàn nguyên vẹn (không có 0xEE/0xFF)
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_int("TX_OVF_SLV_CNT [dung 16 word]", spi_s_bfm.rx_size(), 16);
    saved_verbose = g_verbose;
    g_verbose     = 1'b0;
    for (i = 0; i < 16; i++) begin
        spi_s_bfm.check_rx($sformatf("TX_OVF_KEEP_%02d", i), 32'h0000_0040 + i);
    end
    g_verbose = saved_verbose;
    log_info("Xac minh bao toan nguyen ven 16 words TX_fifo khi ghi tran");

    // -------------------------------------------------------------------------
    // (b) Corner Case 1: TX_fifo Push & Pop đồng thời ở mức giữa (count = 8)
    //     Nạp 9 word (0x10..0x18), sau M_SETUP còn 8 word -> đẩy 0x19 đúng chu kỳ tx_pop
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < 10; i++) spi_s_bfm.push_tx(32'h0000_00A0 + i);

    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    for (i = 0; i < 9; i++) apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0010 + i);

    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    // Chờ trước sườn trail cuối khung 0 đúng 1 chu kỳ (bit 7, SCLK=1, baud_cnt=2)
    bi03_wait_master_point(5'd7, 1'b1, 16'd2, "TX_SIMUL_MID");
    pre_wr = u_dut.u_apb_interface.u_tx_fifo.wr_ptr;
    pre_rd = u_dut.u_apb_interface.u_tx_fifo.rd_ptr;
    check_int("TX_SIMUL_MID_PRE [count=8]", int'(pre_wr - pre_rd), 8);

    hit_simul = 1'b0;
    begin : blk_tx_simul_mid
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.u_apb_interface.w_tx_push && !u_dut.u_apb_interface.w_tx_full &&
                        u_dut.w_tx_pop                  && !u_dut.u_apb_interface.w_tx_empty) begin
                        hit_simul = 1'b1;
                    end
                end
            end
            begin
                apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_0019, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit ("TX_SIMUL_MID [trung chu ky push&pop]", hit_simul, 1'b1);
    check_bit ("TX_SIMUL_MID [PSLVERR=0]",             err,       1'b0);
    check_cond("TX_SIMUL_MID [wr+1, rd+1, count=8]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === (pre_wr + 5'd1)) &&
               (u_dut.u_apb_interface.u_tx_fifo.rd_ptr === (pre_rd + 5'd1)));

    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    g_verbose = 1'b0;
    for (i = 0; i < 10; i++) begin
        spi_s_bfm.check_rx($sformatf("TX_SIMUL_MID_SLV_%02d", i), 32'h0000_0010 + i);
        apb_if.read_check ($sformatf("TX_SIMUL_MID_RX_%02d",  i), ADDR32_SPI_RXDATA, 32'h0000_00A0 + i, 1'b0);
    end
    g_verbose = saved_verbose;

    // -------------------------------------------------------------------------
    // (c) Corner Case 2: TX_fifo Push & Pop đồng thời tại biên đầy (count = 16)
    //     Kỳ vọng: wr_en=0 (drop 0xEE), rd_en=1 (pop bình thường) -> count: 16 -> 15
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    for (i = 0; i < 16; i++) apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0030 + i);

    // Bật Master -> M_SETUP rút từ 0 (count=15), ngay đầu M_TRANSFER nạp lại 0x40 -> count=16!
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_state === `M_TRANSFER);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0040);

    bi03_wait_master_point(5'd7, 1'b1, 16'd2, "TX_SIMUL_FULL");
    pre_wr = u_dut.u_apb_interface.u_tx_fifo.wr_ptr;
    pre_rd = u_dut.u_apb_interface.u_tx_fifo.rd_ptr;
    check_bit("TX_SIMUL_FULL_PRE [tx_full=1]", u_dut.u_apb_interface.w_tx_full, 1'b1);

    hit_simul = 1'b0;
    begin : blk_tx_simul_full
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.u_apb_interface.w_tx_push && u_dut.u_apb_interface.w_tx_full &&
                        u_dut.w_tx_pop                  && !u_dut.u_apb_interface.w_tx_empty) begin
                        hit_simul = 1'b1;
                    end
                end
            end
            begin
                apb_if.write(ADDR32_SPI_TXDATA, 32'h0000_00EE, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit ("TX_SIMUL_FULL [trung chu ky push&pop khi day]", hit_simul, 1'b1);
    check_bit ("TX_SIMUL_FULL [PSLVERR=0]",                     err,       1'b0);
    check_bit ("TX_SIMUL_FULL [tx_full ha 1->0]",               u_dut.u_apb_interface.w_tx_full, 1'b0);
    check_cond("TX_SIMUL_FULL [wr giu nguyen, rd+1, count=15]",
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr === pre_wr) &&
               (u_dut.u_apb_interface.u_tx_fifo.rd_ptr === (pre_rd + 5'd1)));

    // Rút sớm 2 word từ RX_fifo để tránh tràn RX trong lúc 17 từ truyền xong
    wait_pclk_cycles(20);
    apb_if.read_ok(ADDR32_SPI_RXDATA, rd_val);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_int("TX_SIMUL_FULL_SLV_CNT [dung 17 word, 0xEE bi drop]", spi_s_bfm.rx_size(), 17);
    g_verbose = 1'b0;
    for (i = 0; i < 16; i++) spi_s_bfm.check_rx($sformatf("TX_SF_SLV_%02d", i), 32'h0000_0030 + i);
    spi_s_bfm.check_rx("TX_SF_SLV_16", 32'h0000_0040);
    g_verbose = saved_verbose;

    // -------------------------------------------------------------------------
    // (d) Corner Case 3: RX_fifo Push & Pop đồng thời ở mức giữa (count = 8)
    //     Kỳ vọng: cả wr_ptr và rd_ptr tăng +1, count giữ nguyên 8, dữ liệu khớp
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    for (i = 0; i < 8; i++) spi_s_bfm.push_tx(32'h0000_00B0 + i);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0);
    for (i = 0; i < 8; i++) apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0020 + i);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    // Gửi khung đơn thứ 9 (0xB8) -> rx_push xảy ra tại M_DONE (1 chu kỳ sau baud_cnt=3)
    spi_s_bfm.push_tx(32'h0000_00B8);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0028);
    bi03_wait_master_point(5'd7, 1'b1, 16'd3, "RX_SIMUL_MID");
    pre_wr = u_dut.u_apb_interface.u_rx_fifo.wr_ptr;
    pre_rd = u_dut.u_apb_interface.u_rx_fifo.rd_ptr;
    check_int("RX_SIMUL_MID_PRE [count=8]", int'(pre_wr - pre_rd), 8);

    hit_simul = 1'b0;
    begin : blk_rx_simul_mid
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.w_rx_push && !u_dut.u_apb_interface.w_rx_full &&
                        u_dut.u_apb_interface.w_rx_pop && !u_dut.u_apb_interface.w_rx_empty) begin
                        hit_simul = 1'b1;
                    end
                end
            end
            begin
                apb_if.read(ADDR32_SPI_RXDATA, rd_val, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit ("RX_SIMUL_MID [trung chu ky push&pop]", hit_simul, 1'b1);
    check_bit ("RX_SIMUL_MID [PSLVERR=0]",             err,       1'b0);
    check_eq32("RX_SIMUL_MID [PRDATA=0xB0]",           rd_val,    32'h0000_00B0);
    check_cond("RX_SIMUL_MID [wr+1, rd+1, count=8]",
               (u_dut.u_apb_interface.u_rx_fifo.wr_ptr === (pre_wr + 5'd1)) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === (pre_rd + 5'd1)));

    g_verbose = 1'b0;
    for (i = 1; i <= 8; i++) begin
        apb_if.read_check($sformatf("RX_SM_DRAIN_%02d", i), ADDR32_SPI_RXDATA, 32'h0000_00B0 + i, 1'b0);
    end
    g_verbose = saved_verbose;

    // -------------------------------------------------------------------------
    // (e) Corner Case 4: RX_fifo Push & Pop đồng thời tại biên đầy (count = 16)
    //     Kỳ vọng: wr_en=0 (drop 0xEE + bật RX_OVERRUN=1), rd_en=1 (đọc 0xC0, 16->15)
    // -------------------------------------------------------------------------
    apply_system_reset();
    bi03_fill_rx_fifo_16(32'h0000_0010, 32'h0000_00C0);
    check_bit("RX_SIMUL_FULL_PRE [rx_full=1]",    u_dut.u_apb_interface.w_rx_full, 1'b1);
    check_bit("RX_SIMUL_FULL_PRE [rx_overrun=0]", u_dut.u_apb_interface.u_register_bank.rx_overrun_reg, 1'b0);

    spi_s_bfm.push_tx(32'h0000_00EE);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0099);
    bi03_wait_master_point(5'd7, 1'b1, 16'd3, "RX_SIMUL_FULL");
    pre_wr = u_dut.u_apb_interface.u_rx_fifo.wr_ptr;
    pre_rd = u_dut.u_apb_interface.u_rx_fifo.rd_ptr;

    hit_simul = 1'b0;
    begin : blk_rx_simul_full
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.w_rx_push && u_dut.u_apb_interface.w_rx_full &&
                        u_dut.u_apb_interface.w_rx_pop && !u_dut.u_apb_interface.w_rx_empty) begin
                        hit_simul = 1'b1;
                    end
                end
            end
            begin
                apb_if.read(ADDR32_SPI_RXDATA, rd_val, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit ("RX_SIMUL_FULL [trung chu ky push&pop khi day]", hit_simul, 1'b1);
    check_bit ("RX_SIMUL_FULL [PSLVERR=0]",                     err,       1'b0);
    check_eq32("RX_SIMUL_FULL [PRDATA=0xC0]",                   rd_val,    32'h0000_00C0);
    check_bit ("RX_SIMUL_FULL [rx_full ha 1->0]",               u_dut.u_apb_interface.w_rx_full, 1'b0);
    check_bit ("RX_SIMUL_FULL [RX_OVERRUN=1]",                  u_dut.u_apb_interface.u_register_bank.rx_overrun_reg, 1'b1);
    check_cond("RX_SIMUL_FULL [wr giu nguyen, rd+1, count=15]",
               (u_dut.u_apb_interface.u_rx_fifo.wr_ptr === pre_wr) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === (pre_rd + 5'd1)));

    g_verbose = 1'b0;
    for (i = 1; i < 16; i++) begin
        apb_if.read_check($sformatf("RX_SF_DRAIN_%02d", i), ADDR32_SPI_RXDATA, 32'h0000_00C0 + i, 1'b0);
    end
    g_verbose = saved_verbose;
    apb_if.write_ok(ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK);

    // -------------------------------------------------------------------------
    // (f) Corner Case 5: RX_fifo Push & Pop đồng thời tại biên rỗng (count = 0)
    //     Kỳ vọng: rd_en=0 (PRDATA=0, rd_ptr giữ 0), wr_en=1 (lưu 0x77, count 0->1)
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_0077);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0055);

    bi03_wait_master_point(5'd7, 1'b1, 16'd3, "RX_SIMUL_EMPTY");
    pre_wr = u_dut.u_apb_interface.u_rx_fifo.wr_ptr;
    pre_rd = u_dut.u_apb_interface.u_rx_fifo.rd_ptr;
    check_bit("RX_SIMUL_EMPTY_PRE [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);

    hit_simul = 1'b0;
    begin : blk_rx_simul_empty
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.w_rx_push && !u_dut.u_apb_interface.w_rx_full &&
                        u_dut.u_apb_interface.w_rx_pop && u_dut.u_apb_interface.w_rx_empty) begin
                        hit_simul = 1'b1;
                    end
                end
            end
            begin
                apb_if.read(ADDR32_SPI_RXDATA, rd_val, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit ("RX_SIMUL_EMPTY [trung chu ky push&pop khi rong]", hit_simul, 1'b1);
    check_bit ("RX_SIMUL_EMPTY [PSLVERR=0]",                      err,       1'b0);
    check_eq32("RX_SIMUL_EMPTY [PRDATA=0]",                       rd_val,    32'h0000_0000);
    check_bit ("RX_SIMUL_EMPTY [rx_empty ha 1->0]",               u_dut.u_apb_interface.w_rx_empty, 1'b0);
    check_cond("RX_SIMUL_EMPTY [wr+1, rd giu nguyen]",
               (u_dut.u_apb_interface.u_rx_fifo.wr_ptr === (pre_wr + 5'd1)) &&
               (u_dut.u_apb_interface.u_rx_fifo.rd_ptr === pre_rd));

    // Đọc tiếp ngay sau đó phải lấy đúng từ 0x77 vừa được đẩy vào
    apb_if.read_check("RX_SIMUL_EMPTY_NEXT_RD", ADDR32_SPI_RXDATA, 32'h0000_0077, 1'b0);
    check_bit("RX_SIMUL_EMPTY_FINAL [rx_empty=1]", u_dut.u_apb_interface.w_rx_empty, 1'b1);
endtask

//==============================================================================
// BI03 - 2.1: RX_OVERRUN Detection, Data Preservation & HW/SW W1C Collision
//==============================================================================
task automatic task_bi03_rx_overrun_prio();
    int          i;
    logic        err;
    bit          hit_collision;
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI03-2.1: RX_OVERRUN Detection, Data Preservation & HW/SW Collision");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Normal Case: Lấp đầy 16 word -> nhận word 17 -> RX_OVERRUN=1,
    //     16 word cũ bảo toàn nguyên vẹn -> W1C xóa cờ về 0
    // -------------------------------------------------------------------------
    bi03_fill_rx_fifo_16(32'h0000_0010, 32'h0000_00D0);
    apb_if.read_check("OVR_PRE [RX_FULL=1, OVR=0]", ADDR32_SPI_STATUS, 32'h0000_0009, 1'b0);

    // Gửi word thứ 17 (0xFA) khi RX_FULL = 1
    spi_s_bfm.push_tx(32'h0000_00FA);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0099);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    apb_if.read_check("OVR_SET [RX_OVERRUN=1]", ADDR32_SPI_STATUS, 32'h0000_0029, 1'b0);

    // -------------------------------------------------------------------------
    // (b) Corner Case: Xung đột trong cùng 1 chu kỳ PCLK giữa
    //     Hardware Set (rx_full && rx_push) và Software W1C (ghi 0x20 vào 0x04)
    //     Kỳ vọng: Hardware Set thắng -> RX_OVERRUN vẫn giữ mức 1!
    // -------------------------------------------------------------------------
    spi_s_bfm.push_tx(32'h0000_00FB);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_009A);
    bi03_wait_master_point(5'd7, 1'b1, 16'd3, "OVR_HW_SW_COL");

    hit_collision = 1'b0;
    begin : blk_ovr_collision
        fork
            begin
                forever begin
                    @(negedge PCLK);
                    if (u_dut.u_apb_interface.w_rx_full && u_dut.w_rx_push &&
                        u_dut.u_apb_interface.w_reg_wr_en &&
                        (apb_if.PADDR[7:0] === `ADDR_SPI_STATUS) &&
                        apb_if.PWDATA[`STAT_RX_OVR_BIT]) begin
                        hit_collision = 1'b1;
                    end
                end
            end
            begin
                apb_if.write(ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK, err, 1'b0, 1'b1);
            end
        join_any
        disable fork;
    end

    check_bit("OVR_COL [trung dung 1 chu ky HW Set & SW W1C]", hit_collision, 1'b1);
    check_bit("OVR_COL [PSLVERR=0]",                           err,           1'b0);
    check_bit("OVR_COL [HW uu tien thang -> RX_OVERRUN=1]",
              u_dut.u_apb_interface.u_register_bank.rx_overrun_reg, 1'b1);
    apb_if.read_check("OVR_COL_STATUS [van la 0x29]", ADDR32_SPI_STATUS, 32'h0000_0029, 1'b0);

    // Xóa W1C hợp lệ khi không còn tràn mới -> RX_OVERRUN về 0
    apb_if.write_check("OVR_W1C_CLEAR",  ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK, 1'b0);
    apb_if.read_check ("OVR_AFTER_CLR",  ADDR32_SPI_STATUS, 32'h0000_0009,       1'b0);

    // Đọc đủ 16 word từ RX_fifo -> xác minh toàn bộ 16 word gốc (0xD0..0xDF) không bị ghi đè bởi 0xFA/0xFB
    saved_verbose = g_verbose;
    g_verbose     = 1'b0;
    for (i = 0; i < 16; i++) begin
        apb_if.read_check($sformatf("OVR_KEEP_16_%02d", i), ADDR32_SPI_RXDATA, 32'h0000_00D0 + i, 1'b0);
    end
    g_verbose = saved_verbose;
    apb_if.read_check("OVR_POST_DRAIN [STATUS=0x05]", ADDR32_SPI_STATUS, 32'h0000_0005, 1'b0);
    log_info("Xac minh bao toan 16 words cu va uu tien HW > SW W1C cho RX_OVERRUN");
endtask

//==============================================================================
// BI03 - 3.1: Individual IRQ Sources, Masking & Level-Sensitive OR
//==============================================================================
task automatic task_bi03_irq_sources();
    int          i;
    logic [31:0] rd_val;
    bit          to_flag;
    bit          saved_verbose;

    log_section("BI03-3.1: Individual IRQ Sources, Masking & Level-Sensitive OR");
    apply_system_reset();

    // -------------------------------------------------------------------------
    // (a) Nguồn ngắt 1: TX_INT_EN = 1 & TX_EMPTY = 1 (dùng ROLE=0 Slave, CS_in=1
    //     để dữ liệu nạp vào TX_fifo không tự phát mất)
    // -------------------------------------------------------------------------
    spi_m_bfm.set_idle(1'b0);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1); // SPI_EN=1, masks=0
    check_bit("IRQ_TX_MASKED [TX_INT_EN=0 -> irq=0]", spi_irq, 1'b0);

    cfg_dut_ctrl(5'd7, 1'b1, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1); // Bật TX_INT_EN=1
    check_bit("IRQ_TX_ASSERT [TX_EMPTY=1  -> irq=1]", spi_irq, 1'b1);

    // Tắt mask -> irq hạ 0; bật lại mask -> irq lên 1
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_TX_RE_MASK [TX_INT_EN=0 -> irq=0]", spi_irq, 1'b0);
    cfg_dut_ctrl(5'd7, 1'b1, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_TX_RE_EN   [TX_INT_EN=1 -> irq=1]", spi_irq, 1'b1);

    // Xóa nguyên nhân bằng cách nạp 1 word vào TX_fifo (TX_EMPTY -> 0) -> irq hạ 0
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00AA);
    check_bit("IRQ_TX_CLEAR_BY_PUSH [TX_EMPTY=0 -> irq=0]", spi_irq, 1'b0);

    // -------------------------------------------------------------------------
    // (b) Nguồn ngắt 2: RX_INT_EN = 1 & RX_EMPTY = 0
    // -------------------------------------------------------------------------
    apply_system_reset();
    spi_s_bfm.configure(1'b0, 1'b0, 5'd7, 1'b1, 2'b00, 32'h0000_0000);
    spi_s_bfm.push_tx(32'h0000_005B);
    cfg_dut_baud(16'd4);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // Master, masks=0
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00A5);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    check_bit("IRQ_RX_MASKED [RX_INT_EN=0 -> irq=0]", spi_irq, 1'b0);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1); // Bật RX_INT_EN=1
    check_bit("IRQ_RX_ASSERT [RX_EMPTY=0  -> irq=1]", spi_irq, 1'b1);

    // Tắt mask -> irq hạ 0; bật lại -> irq lên 1; đọc RXDATA làm rỗng -> irq hạ 0
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    check_bit("IRQ_RX_RE_MASK [RX_INT_EN=0 -> irq=0]", spi_irq, 1'b0);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1);
    check_bit("IRQ_RX_RE_EN   [RX_INT_EN=1 -> irq=1]", spi_irq, 1'b1);

    apb_if.read_check("IRQ_RX_DRAIN", ADDR32_SPI_RXDATA, 32'h0000_005B, 1'b0);
    check_bit("IRQ_RX_CLEAR_BY_POP [RX_EMPTY=1 -> irq=0]", spi_irq, 1'b0);

    // -------------------------------------------------------------------------
    // (c) Nguồn ngắt 3: RX_OVERRUN = 1 (không bị che bởi TX_INT_EN/RX_INT_EN)
    // -------------------------------------------------------------------------
    apply_system_reset();
    bi03_fill_rx_fifo_16(32'h0000_0010, 32'h0000_00E0);
    check_bit("IRQ_OVR_PRE [RX_FULL=1, OVR=0 -> irq=0]", spi_irq, 1'b0);

    spi_s_bfm.push_tx(32'h0000_00FF);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0099);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);
    check_bit("IRQ_OVR_ASSERT [OVR=1, masks=0 -> irq=1]", spi_irq, 1'b1);

    apb_if.write_ok(ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK);
    check_bit("IRQ_OVR_CLEAR [W1C -> irq=0]", spi_irq, 1'b0);

    // -------------------------------------------------------------------------
    // (d) Corner Case: Kích đồng thời cả 3 nguồn ngắt (TX_EMPTY + RX_READY + RX_OVERRUN)
    //     rồi xóa tuần tự từng nguồn -> spi_irq giữ mức cao cho đến nguồn cuối cùng
    // -------------------------------------------------------------------------
    // Đang có 16 word trong RX_fifo; kích lại RX_OVERRUN=1 bằng word thứ 17
    spi_s_bfm.push_tx(32'h0000_00FE);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_009A);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    // Chuyển sang ROLE=0 (Slave, CS_in=1) và bật cả TX_INT_EN=1, RX_INT_EN=1
    spi_m_bfm.set_idle(1'b0);
    cfg_dut_ctrl(5'd7, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_MULTI_3SRC [3/3 nguon -> irq=1]", spi_irq, 1'b1);

    // Xóa nguồn 1 (TX_EMPTY) bằng ghi TXDATA -> còn 2 nguồn (RX_READY + OVR) -> irq = 1
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_00CC);
    check_bit("IRQ_MULTI_2SRC [xoa TX, con RX+OVR -> irq=1]", spi_irq, 1'b1);

    // Xóa nguồn 2 (RX_OVERRUN) bằng W1C -> còn 1 nguồn (RX_READY) -> irq = 1
    apb_if.write_ok(ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK);
    check_bit("IRQ_MULTI_1SRC [xoa OVR, con RX -> irq=1]", spi_irq, 1'b1);

    // Rút 15 word đầu khỏi RX_fifo (vẫn còn 1 word -> RX_EMPTY=0) -> irq vẫn giữ mức 1
    saved_verbose = g_verbose;
    g_verbose     = 1'b0;
    for (i = 0; i < 15; i++) begin
        apb_if.read_ok(ADDR32_SPI_RXDATA, rd_val);
        check_bit($sformatf("IRQ_MULTI_DRAIN_%02d [con data -> irq=1]", i), spi_irq, 1'b1);
    end
    g_verbose = saved_verbose;
    check_bit("IRQ_MULTI_LAST_WORD [con 1 word -> irq=1]", spi_irq, 1'b1);

    // Rút word thứ 16 (cuối cùng) -> RX_EMPTY=1 -> toàn bộ nguồn ngắt giải phóng -> irq = 0
    apb_if.read_ok(ADDR32_SPI_RXDATA, rd_val);
    check_bit("IRQ_MULTI_0SRC [giai phong nguon cuoi -> irq=0]", spi_irq, 1'b0);
endtask

//==============================================================================
// BI03 - 3.2: Master Interrupt Gating by SPI_EN
//==============================================================================
task automatic task_bi03_irq_spi_en_gate();
    logic [31:0] st;
    bit          to_flag;

    log_section("BI03-3.2: Master Interrupt Gating by SPI_EN");
    apply_system_reset();

    // Tạo đồng thời cả 3 nguồn ngắt nội bộ: RX_OVERRUN=1, RX_EMPTY=0, TX_EMPTY=1
    bi03_fill_rx_fifo_16(32'h0000_0010, 32'h0000_00F0);
    spi_s_bfm.push_tx(32'h0000_0099);
    apb_if.write_ok(ADDR32_SPI_TXDATA, 32'h0000_0088);
    wait_master_idle(DEFAULT_TIMEOUT_CYC, to_flag);

    // Bật đủ cả TX_INT_EN=1, RX_INT_EN=1, SPI_EN=1 (ROLE=0 để giữ nguyên trạng thái)
    spi_m_bfm.set_idle(1'b0);
    cfg_dut_ctrl(5'd7, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_GATE_PRE [SPI_EN=1, 3 nguon -> irq=1]", spi_irq, 1'b1);

    // Tắt SPI_EN = 0 -> spi_irq lập tức bị khóa về 0 trong khi cờ trạng thái vẫn còn
    cfg_dut_ctrl(5'd7, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    check_bit("IRQ_GATE_DIS [SPI_EN=0 -> irq=0]", spi_irq, 1'b0);
    apb_if.read_status(st);
    check_bit("IRQ_GATE_DIS [RX_OVERRUN van doc=1]", st[`STAT_RX_OVR_BIT],   1'b1);
    check_bit("IRQ_GATE_DIS [TX_EMPTY van doc=1]",   st[`STAT_TX_EMPTY_BIT], 1'b1);
    check_bit("IRQ_GATE_DIS [RX_EMPTY van doc=0]",   st[`STAT_RX_EMPTY_BIT], 1'b0);

    // Bật lại SPI_EN = 1 -> spi_irq tự động bật lại mức 1
    cfg_dut_ctrl(5'd7, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_GATE_REEN [SPI_EN=1 -> irq=1]", spi_irq, 1'b1);

    // Kiểm tra khóa SPI_EN riêng cho nguồn lỗi RX_OVERRUN (TX_INT_EN=0, RX_INT_EN=0)
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_GATE_OVR_EN1 [SPI_EN=1 -> irq=1]", spi_irq, 1'b1);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0);
    check_bit("IRQ_GATE_OVR_EN0 [SPI_EN=0 -> irq=0]", spi_irq, 1'b0);
    cfg_dut_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1);
    check_bit("IRQ_GATE_OVR_RE1 [SPI_EN=1 -> irq=1]", spi_irq, 1'b1);

    // Xóa W1C -> spi_irq hạ về 0
    apb_if.write_ok(ADDR32_SPI_STATUS, W1C_RX_OVERRUN_MASK);
    check_bit("IRQ_GATE_OVR_CLR [W1C -> irq=0]", spi_irq, 1'b0);
endtask

//==============================================================================
// Entry Point cho Big Item 03 (được gọi bởi tb_top.sv khi +TEST=BI03 hoặc ALL)
//==============================================================================
task automatic run_bi03();
    log_banner("BI03: TX/RX FIFO & INTERRUPT (IRQ)");
    task_bi03_fifo_fill_drain();
    task_bi03_fifo_ovf_udf_simul();
    task_bi03_rx_overrun_prio();
    task_bi03_irq_sources();
    task_bi03_irq_spi_en_gate();
endtask