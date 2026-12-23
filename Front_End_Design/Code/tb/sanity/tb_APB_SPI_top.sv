//==============================================================================
// File        : tb_APB_SPI_top.sv
// Location    : Code/tb/sanity/
// Project     : APB-SPI Hardware IP
// Description : Directed self-checking system-level sanity testbench for
//               APB_SPI_top (Dual-DUT Master <-> Slave + Loopback,
//               reset_sync, safe clk_gating spi_en_d1, Burst, Overrun & IRQ)
// Version     : 03/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_APB_SPI_top;

    //--------------------------------------------------------------------------
    // paremeter chu kỳ PCLK = 50 MHz (T_half = 10 ns) và 2 DUT
    //--------------------------------------------------------------------------
    localparam CLK_HALF_PERIOD = 10;
    localparam TARGET_MASTER   = 1'b0;
    localparam TARGET_SLAVE    = 1'b1;

    // Hệ số chia cho truyền Dual-DUT Master <-> Slave:
    // Chọn DIVISOR = 12 (~2.08 MHz) đảm bảo biên độ thời gian an toàn
    localparam [15:0] DUAL_DUT_DIVISOR = 16'd12;

    //--------------------------------------------------------------------------
    // Tín hiệu chung hệ thống & Bus AMBA 3 APB (chia sẻ bus, tách PSEL)
    //--------------------------------------------------------------------------
    reg         PCLK;
    reg         PRESETn;

    reg         PENABLE;
    reg         PWRITE;
    reg  [31:0] PADDR;
    reg  [31:0] PWDATA;

    // Kênh APB riêng của DUT Master
    reg         m_PSEL;
    wire [31:0] m_PRDATA;
    wire        m_PREADY;
    wire        m_PSLVERR;
    wire        m_spi_irq;

    // Kênh APB riêng của DUT Slave
    reg         s_PSEL;
    wire [31:0] s_PRDATA;
    wire        s_PREADY;
    wire        s_PSLVERR;
    wire        s_spi_irq;

    //--------------------------------------------------------------------------
    // Kết nối vật lý SPI giữa Master DUT và Slave DUT
    //--------------------------------------------------------------------------
    reg         tb_loopback_en;     // 1 = Master tự loopback; 0 = Master <-> Slave

    wire        m_SCLK_out;
    wire [3:0]  m_CS_out;
    wire        m_MOSI_out;
    wire        m_MISO_in;
    wire        m_MISO_out_unused;

    wire        s_SCLK_out_unused;
    wire [3:0]  s_CS_out_unused;
    wire        s_MOSI_out_unused;
    wire        s_MISO_out;

    assign m_MISO_in = tb_loopback_en ? m_MOSI_out : s_MISO_out;

    //--------------------------------------------------------------------------
    // Khởi tạo 2 DUT (APB_SPI_top)
    //--------------------------------------------------------------------------
    APB_SPI_top u_dut_master (
        .PCLK     (PCLK),
        .PRESETn  (PRESETn),
        .PSEL     (m_PSEL),
        .PENABLE  (PENABLE),
        .PWRITE   (PWRITE),
        .PADDR    (PADDR),
        .PWDATA   (PWDATA),
        .PRDATA   (m_PRDATA),
        .PREADY   (m_PREADY),
        .PSLVERR  (m_PSLVERR),
        .spi_irq  (m_spi_irq),
        .SCLK_out (m_SCLK_out),
        .CS_out   (m_CS_out),
        .MOSI_out (m_MOSI_out),
        .MISO_in  (m_MISO_in),
        .SCLK_in  (1'b0),
        .CS_in    (1'b1),
        .MOSI_in  (1'b0),
        .MISO_out (m_MISO_out_unused)
    );

    APB_SPI_top u_dut_slave (
        .PCLK     (PCLK),
        .PRESETn  (PRESETn),
        .PSEL     (s_PSEL),
        .PENABLE  (PENABLE),
        .PWRITE   (PWRITE),
        .PADDR    (PADDR),
        .PWDATA   (PWDATA),
        .PRDATA   (s_PRDATA),
        .PREADY   (s_PREADY),
        .PSLVERR  (s_PSLVERR),
        .spi_irq  (s_spi_irq),
        .SCLK_out (s_SCLK_out_unused),
        .CS_out   (s_CS_out_unused),
        .MOSI_out (s_MOSI_out_unused),
        .MISO_in  (1'b0),
        .SCLK_in  (m_SCLK_out),
        .CS_in    (m_CS_out[0]),
        .MOSI_in  (m_MOSI_out),
        .MISO_out (s_MISO_out)
    );

    //--------------------------------------------------------------------------
    // Biến thống kê PASS/FAIL và biến phụ trợ
    //--------------------------------------------------------------------------
    integer     pass_cnt;
    integer     fail_cnt;
    integer     i;
    reg [31:0]  rdata_buf;
    reg         slverr_buf;

    //--------------------------------------------------------------------------
    // Clock PCLK = 50 MHz
    //--------------------------------------------------------------------------
    initial begin
        PCLK = 1'b0;
        forever #CLK_HALF_PERIOD PCLK = ~PCLK;
    end

    //--------------------------------------------------------------------------
    // Hàm ghép cấu hình thanh ghi SPI_CTRL (Offset 0x00)
    //--------------------------------------------------------------------------
    function [31:0] build_ctrl;
        input [4:0] f_data_len;
        input       f_tx_int;
        input       f_rx_int;
        input       f_clk_gate;
        input       f_cpha;
        input       f_cpol;
        input       f_role;
        input [1:0] f_cs_sel;
        input       f_spi_en;
        begin
            build_ctrl = {18'd0, f_data_len, f_tx_int, f_rx_int, f_clk_gate,
                          f_cpha, f_cpol, f_role, f_cs_sel, f_spi_en};
        end
    endfunction

    //--------------------------------------------------------------------------
    // Các task tự kiểm tra (Self-Checking Tasks) in log PASS / FAIL
    //--------------------------------------------------------------------------
    task check_32;
        input [8*56-1:0] test_name;
        input [31:0]     actual;
        input [31:0]     expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s | actual = 0x%08h", test_name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | actual = 0x%08h, expected = 0x%08h (t=%0t ns)",
                         test_name, actual, expected, $time);
            end
        end
    endtask

    task check_4;
        input [8*56-1:0] test_name;
        input [3:0]      actual;
        input [3:0]      expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s | actual = 4'b%04b", test_name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | actual = 4'b%04b, expected = 4'b%04b (t=%0t ns)",
                         test_name, actual, expected, $time);
            end
        end
    endtask

    task check_bit;
        input [8*56-1:0] test_name;
        input            actual;
        input            expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s | actual = %b", test_name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | actual = %b, expected = %b (t=%0t ns)",
                         test_name, actual, expected, $time);
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Tác vụ giao tiếp AMBA 3 APB (SETUP -> ACCESS -> IDLE) tới Master / Slave
    //--------------------------------------------------------------------------
    task apb_write;
        input        target;
        input [31:0] addr;
        input [31:0] wdata;
        output       slverr_out;
        begin
            // SETUP
            @(posedge PCLK); #1;
            m_PSEL  = (target == TARGET_MASTER);
            s_PSEL  = (target == TARGET_SLAVE);
            PENABLE = 1'b0;
            PWRITE  = 1'b1;
            PADDR   = addr;
            PWDATA  = wdata;

            // ACCESS
            @(posedge PCLK); #1;
            PENABLE = 1'b1;
            #1;
            slverr_out = (target == TARGET_MASTER) ? m_PSLVERR : s_PSLVERR;
            if (((target == TARGET_MASTER) ? m_PREADY : s_PREADY) !== 1'b1) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] APB Write PREADY != 1 (target=%b, addr=0x%02h)",
                         target, addr[7:0]);
            end

            // IDLE
            @(posedge PCLK); #1;
            m_PSEL  = 1'b0;
            s_PSEL  = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
        end
    endtask

    task apb_read;
        input         target;
        input  [31:0] addr;
        output [31:0] rdata_out;
        output        slverr_out;
        begin
            // SETUP
            @(posedge PCLK); #1;
            m_PSEL  = (target == TARGET_MASTER);
            s_PSEL  = (target == TARGET_SLAVE);
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = addr;

            // ACCESS
            @(posedge PCLK); #1;
            PENABLE = 1'b1;
            #1;
            rdata_out  = (target == TARGET_MASTER) ? m_PRDATA  : s_PRDATA;
            slverr_out = (target == TARGET_MASTER) ? m_PSLVERR : s_PSLVERR;
            if (((target == TARGET_MASTER) ? m_PREADY : s_PREADY) !== 1'b1) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] APB Read PREADY != 1 (target=%b, addr=0x%02h)",
                         target, addr[7:0]);
            end

            // IDLE
            @(posedge PCLK); #1;
            m_PSEL  = 1'b0;
            s_PSEL  = 1'b0;
            PENABLE = 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Task polling cờ SPI_BUSY qua bus APB cho tới khi hoàn tất giao dịch
    //--------------------------------------------------------------------------
    task wait_not_busy;
        input         target;
        input integer max_polls;
        integer       cnt;
        reg [31:0]    st;
        reg           err;
        begin
            cnt = 0;
            st  = 32'h0000_0010;
            while ((st[`STAT_SPI_BUSY_BIT] === 1'b1) && (cnt < max_polls)) begin
                apb_read(target, {24'd0, `ADDR_SPI_STATUS}, st, err);
                cnt = cnt + 1;
            end
            if (cnt >= max_polls) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TIMEOUT cho SPI_BUSY = 0 (target=%b, t=%0t ns)",
                         target, $time);
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Task chạy kiểm tra song công 16-bit giữa Master DUT <-> Slave DUT
    //--------------------------------------------------------------------------
    task run_dual_dut_mode;
        input [1:0]  mode_id;
        input        cfg_cpol;
        input        cfg_cpha;
        input [15:0] master_word;
        input [15:0] slave_word;
        reg [31:0]   rx_m;
        reg [31:0]   rx_s;
        reg [31:0]   st_s;
        reg          err;
        begin
            $display("  -> Chay Dual-DUT SPI Mode %0d (CPOL=%b, CPHA=%b)...",
                     mode_id, cfg_cpol, cfg_cpha);

            // 1. Tắt SPI_EN và cấu hình đồng bộ CPOL/CPHA trên cả 2 DUT
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                      build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cfg_cpha, cfg_cpol, 1'b1, 2'b00, 1'b0), err);
            apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                      build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cfg_cpha, cfg_cpol, 1'b0, 2'b00, 1'b0), err);
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD}, {16'd0, DUAL_DUT_DIVISOR}, err);

            // Chờ SCLK_out ổn định theo CPOL mới và đi qua pipeline 6 chu kỳ của Slave
            repeat (12) @(posedge PCLK); #1;

            // 2. Nạp dữ liệu vào TX_fifo Slave rồi kích hoạt Slave trước
            apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_TXDATA}, {16'd0, slave_word}, err);
            apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                      build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cfg_cpha, cfg_cpol, 1'b0, 2'b00, 1'b1), err);

            // 3. Nạp dữ liệu vào TX_fifo Master và kích hoạt Master tự phát xung
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, {16'd0, master_word}, err);
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                      build_ctrl(5'd15, 1'b0, 1'b0, 1'b1, cfg_cpha, cfg_cpol, 1'b1, 2'b00, 1'b1), err);

            // 4. Chờ Master xong và thêm 15 chu kỳ để pipeline Slave đẩy xong RX_fifo
            wait_not_busy(TARGET_MASTER, 1000);
            repeat (15) @(posedge PCLK); #1;

            apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_STATUS}, st_s, err);
            apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rx_m, err);
            apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_RXDATA}, rx_s, err);

            check_bit("TC3: Slave SPI_BUSY = 0 sau khung",   st_s[`STAT_SPI_BUSY_BIT], 1'b0);
            check_32 ("TC3: Master RX khop Slave TX",        rx_m, {16'd0, slave_word});
            check_32 ("TC3: Slave RX khop Master TX",        rx_s, {16'd0, master_word});
        end
    endtask

    //--------------------------------------------------------------------------
    // Test Scenario
    //--------------------------------------------------------------------------
    initial begin
        // Khởi tạo giá trị ban đầu
        pass_cnt       = 0;
        fail_cnt       = 0;
        PRESETn        = 1'b0;
        m_PSEL         = 1'b0;
        s_PSEL         = 1'b0;
        PENABLE        = 1'b0;
        PWRITE         = 1'b0;
        PADDR          = 32'h0000_0000;
        PWDATA         = 32'h0000_0000;
        tb_loopback_en = 1'b1;

        $display("======================================================================");
        $display("                          Let's get started                           ");
        $display("======================================================================");

        // Giữ PRESETn = 0 trong 3 chu kỳ, nhả bất đồng bộ lệch sườn, chờ reset_sync (2 chu kỳ)
        repeat (3) @(posedge PCLK);
        #3;
        PRESETn = 1'b1;
        repeat (4) @(posedge PCLK);
        #1;

        //======================================================================
        // TC1: Kiểm tra các giá trị sau Reset và cờ lỗi truy cập PSLVERR
        //======================================================================
        $display("\n--- TC1: Reset & PSLVERR  ---");
        check_4  ("TC1: Master CS_out = 4'b1111",      m_CS_out,   `CS_OUT_IDLE);
        check_bit("TC1: Master SCLK_out = 0",          m_SCLK_out, 1'b0);
        check_bit("TC1: Master MOSI_out = 0",          m_MOSI_out, 1'b0);
        check_bit("TC1: Master spi_irq = 0",           m_spi_irq,  1'b0);
        check_bit("TC1: Slave spi_irq = 0",            s_spi_irq,  1'b0);

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},   rdata_buf, slverr_buf);
        check_32("TC1: Master SPI_CTRL = 0x00001E48",  rdata_buf, `RST_SPI_CTRL_VAL);

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_32("TC1: Master SPI_STATUS = 0x00000005",rdata_buf, 32'h0000_0005);

        apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_BAUD},   rdata_buf, slverr_buf);
        check_32("TC1: Slave SPI_BAUD = 0x00000004",   rdata_buf, 32'h0000_0004);

        // Kiểm tra cờ báo lỗi truy cập không hợp lệ PSLVERR
        apb_read (TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, rdata_buf, slverr_buf);
        check_bit("TC1: Read WO (0x0C) -> PSLVERR=1",  slverr_buf, 1'b1);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, 32'h1234_5678, slverr_buf);
        check_bit("TC1: Write RO (0x10) -> PSLVERR=1", slverr_buf, 1'b1);

        //======================================================================
        // TC2: Master Self-Loopback tốc độ tối đa 6.25 MHz (DIVISOR = 4) & IRQ
        //======================================================================
        $display("\n--- TC2: Master Loopback 6.25 MHz (DIVISOR=4, 32-bit/8-bit) & IRQ ---");
        tb_loopback_en = 1'b1;

        // TC2a: Mode 0, 32-bit, DIVISOR=4, bật RX_INT_EN=1
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD}, 32'h0000_0004, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd31, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);
        check_bit("TC2a: Truoc truyen spi_irq = 0",    m_spi_irq, 1'b0);

        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'hA5C3_96F0, slverr_buf);
        wait_not_busy(TARGET_MASTER, 500);
        check_bit("TC2a: RX co du lieu -> spi_irq=1",  m_spi_irq, 1'b1);

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32 ("TC2a: 32-bit Mode 0 RX=0xA5C396F0", rdata_buf, 32'hA5C3_96F0);
        check_bit("TC2a: Doc het RX -> spi_irq=0",     m_spi_irq, 1'b0);

        // TC2b: Mode 3, 8-bit, CS_SEL=2, DIVISOR=4 (kiểm tra bit cao sạch về 0)
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 2'b10, 1'b0), slverr_buf);
        repeat (2) @(posedge PCLK); #1;
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'hFFFF_FF3D, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 2'b10, 1'b1), slverr_buf);
        wait_not_busy(TARGET_MASTER, 500);
        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32 ("TC2b: 8-bit Mode 3 RX=0x0000003D",  rdata_buf, 32'h0000_003D);

        //======================================================================
        // TC3: Dual-DUT Master <-> Slave Full-Duplex cả 4 SPI Mode (0..3)
        //======================================================================
        $display("\n--- TC3: Dual-DUT Master <-> Slave Full-Duplex (4 SPI Modes) ---");
        tb_loopback_en = 1'b0;

        run_dual_dut_mode(2'd0, 1'b0, 1'b0, 16'h1234, 16'hABCD);
        run_dual_dut_mode(2'd1, 1'b0, 1'b1, 16'h55AA, 16'h3C96);
        run_dual_dut_mode(2'd2, 1'b1, 1'b0, 16'hCAFE, 16'hBEEF);
        run_dual_dut_mode(2'd3, 1'b1, 1'b1, 16'hF00D, 16'h7654);

        //======================================================================
        // TC4: Dual-DUT Burst 24-bit (Mode 0 & Mode 1)
        //======================================================================
        $display("\n--- TC4: Dual-DUT Burst 24-bit (Mode 0 & 1) ---");
        tb_loopback_en = 1'b0;

        // TC4a: Burst 4 words ở Mode 0 (Slave nạp 5 words -> word 5 phải còn nguyên)
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0), slverr_buf);
        apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b0), slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD}, {16'd0, DUAL_DUT_DIVISOR}, slverr_buf);
        repeat (12) @(posedge PCLK); #1;

        // Nạp sẵn 5 words cho Slave và 4 words cho Master
        for (i = 0; i < 5; i = i + 1) begin
            apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_TXDATA}, 32'h0050_0010 + i, slverr_buf);
        end
        for (i = 0; i < 4; i = i + 1) begin
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h00A0_0020 + i, slverr_buf);
        end

        // Bật Slave trước rồi bật Master để chạy Burst liên tục 4 words
        apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 2'b00, 1'b1), slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);

        wait_not_busy(TARGET_MASTER, 3000);
        repeat (15) @(posedge PCLK); #1;

        for (i = 0; i < 4; i = i + 1) begin
            apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
            if (rdata_buf !== (32'h0050_0010 + i)) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC4a: Master RX Burst word %0d sai (actual=0x%08h)", i, rdata_buf);
            end else begin
                pass_cnt = pass_cnt + 1;
            end

            apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
            if (rdata_buf !== (32'h00A0_0020 + i)) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC4a: Slave RX Burst word %0d sai (actual=0x%08h)", i, rdata_buf);
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
        $display("[INFO] TC4a: Da kiem tra xong 4 words song cong Mode 0 Burst");

        // Xác nhận từ thứ 5 (0x0050_0014) vẫn còn nguyên trong TX_fifo của Slave
        apb_read(TARGET_SLAVE, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC4a: Slave tx_loaded giu word 5", rdata_buf[`STAT_TX_EMPTY_BIT], 1'b0);

        // TC4b: Burst 2 words ở Mode 1 (CPHA=1) dùng tiếp word 5 (0x0050_0014) + word mới
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b0), slverr_buf);
        apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b0), slverr_buf);
        repeat (12) @(posedge PCLK); #1;

        apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_TXDATA}, 32'h0050_0015, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h00A0_0030, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h00A0_0031, slverr_buf);

        apb_write(TARGET_SLAVE,  {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b0, 2'b00, 1'b1), slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd23, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);

        wait_not_busy(TARGET_MASTER, 2000);
        repeat (15) @(posedge PCLK); #1;

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32("TC4b: Mode 1 Burst M_RX0 = word 5",  rdata_buf, 32'h0050_0014);
        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32("TC4b: Mode 1 Burst M_RX1 = word 6",  rdata_buf, 32'h0050_0015);
        apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32("TC4b: Mode 1 Burst S_RX0",           rdata_buf, 32'h00A0_0030);
        apb_read(TARGET_SLAVE,  {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32("TC4b: Mode 1 Burst S_RX1",           rdata_buf, 32'h00A0_0031);

        //======================================================================
        // TC5: Bảo vệ Clock Gating (spi_en_d1) khi tắt đột ngột giữa khung & Wake-up
        //======================================================================
        $display("\n--- TC5: Safe Clock Gating (spi_en_d1) giua khung & Wake-up ---");
        tb_loopback_en = 1'b1;

        // Khởi chạy khung 32-bit tốc độ chậm (DIVISOR = 16 -> ~1024 chu kỳ)
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0), slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD}, 32'h0000_0010, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'hFFFF_FFFF, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd31, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);

        // Chờ 25 chu kỳ để chắc chắn Master đang ở giữa pha M_TRANSFER
        repeat (25) @(posedge PCLK); #1;
        check_4  ("TC5: Giua khung CS_out = 4'b1110",  m_CS_out, `CS_OUT_SLAVE0);
        apb_read (TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: Giua khung SPI_BUSY = 1",      rdata_buf[`STAT_SPI_BUSY_BIT], 1'b1);

        // Tắt ĐỒNG THỜI SPI_EN = 0 và CLK_GATE_EN = 0 trong 1 lệnh ghi duy nhất
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd31, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0), slverr_buf);
        repeat (4) @(posedge PCLK); #1;

        // Xác nhận nhờ spi_en_d1, SPI_Core đã tự dọn sạch trước khi gated_clk dừng hẳn
        check_4  ("TC5: Tat dong thoi -> CS_out=1111", m_CS_out,   `CS_OUT_IDLE);
        check_bit("TC5: Tat dong thoi -> SCLK_out=0",  m_SCLK_out, 1'b0);
        check_bit("TC5: Tat dong thoi -> MOSI_out=0",  m_MOSI_out, 1'b0);
        apb_read (TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: Tat dong thoi -> SPI_BUSY=0",  rdata_buf[`STAT_SPI_BUSY_BIT],  1'b0);
        check_bit("TC5: Tat dong thoi -> RX_EMPTY=1",  rdata_buf[`STAT_RX_EMPTY_BIT],  1'b1);

        // Đánh thức lại với SPI_EN = 1 dù vẫn giữ bit CLK_GATE_EN = 0
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD},   32'h0000_0004, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h0000_5A3C, slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd15, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);

        wait_not_busy(TARGET_MASTER, 500);
        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32("TC5: Wake-up (GATE=0, EN=1) RX",     rdata_buf, 32'h0000_5A3C);

        //======================================================================
        // TC6: End-to-End RX_fifo Overrun (17 words), W1C & Ngắt spi_irq
        //======================================================================
        $display("\n--- TC6: End-to-End RX_OVERRUN (17 words), W1C & spi_irq ---");
        tb_loopback_en = 1'b1;

        // Tắt SPI_EN để nạp đầy 16 words vào TX_fifo (8-bit, DIVISOR=4, Mode 0)
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b0), slverr_buf);
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_BAUD}, 32'h0000_0004, slverr_buf);

        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h0000_0010 + i, slverr_buf);
        end

        // Bật SPI_EN chạy Burst 16 words lấp đầy RX_fifo (chưa tràn)
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_CTRL},
                  build_ctrl(5'd7, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1, 2'b00, 1'b1), slverr_buf);
        wait_not_busy(TARGET_MASTER, 2000);

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: Sau 16 words -> RX_FULL=1",    rdata_buf[`STAT_RX_FULL_BIT], 1'b1);
        check_bit("TC6: Sau 16 words -> RX_OVR=0",     rdata_buf[`STAT_RX_OVR_BIT],  1'b0);
        check_bit("TC6: Chua tran -> spi_irq=0",       m_spi_irq,                    1'b0);

        // Truyền thêm từ thứ 17 khi RX_fifo đầy -> bật RX_OVERRUN & spi_irq
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_TXDATA}, 32'h0000_00EE, slverr_buf);
        wait_not_busy(TARGET_MASTER, 500);

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: Tu thu 17 -> RX_OVERRUN=1",    rdata_buf[`STAT_RX_OVR_BIT],  1'b1);
        check_bit("TC6: Tran RX -> spi_irq=1",         m_spi_irq,                    1'b1);

        // Xóa cờ RX_OVERRUN bằng W1C
        apb_write(TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, 32'h0000_0020, slverr_buf);
        apb_read (TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: Xoa W1C -> RX_OVERRUN=0",      rdata_buf[`STAT_RX_OVR_BIT],  1'b0);
        check_bit("TC6: Xoa OVR -> spi_irq=0",         m_spi_irq,                    1'b0);

        // Đọc kiểm tra toàn bộ 16 words cũ vẫn được bảo toàn nguyên vẹn
        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
            if (rdata_buf !== (32'h0000_0010 + i)) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC6: RX word %0d bi hong (actual=0x%08h, exp=0x%08h)",
                         i, rdata_buf, 32'h0000_0010 + i);
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
        $display("[INFO] TC6: Da xac nhan bao toan du 16 words trong RX_fifo");

        apb_read(TARGET_MASTER, {24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: Doc het 16 words -> RX_EMP=1", rdata_buf[`STAT_RX_EMPTY_BIT], 1'b1);

        //======================================================================
        // Tổng kết kết quả mô phỏng toàn hệ thống
        //======================================================================
        @(posedge PCLK);
        $display("\n======================================================================");
        $display("    To me, my APB_SPI_top");
        $display("    TONG SO PASS : %0d", pass_cnt);
        $display("    TONG SO FAIL : %0d", fail_cnt);
        if (fail_cnt == 0) begin
            $display("    TRANG THAI   : >>> ALL TESTS PASSED <<<");
        end else begin
            $display("    TRANG THAI   : >>> TEST FAILED <<<");
        end
        $display("======================================================================");
        $stop;
    end

endmodule