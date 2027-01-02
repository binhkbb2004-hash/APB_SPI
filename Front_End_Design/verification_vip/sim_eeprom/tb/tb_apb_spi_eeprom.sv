//==============================================================================
// File        : tb_apb_spi_eeprom.sv
// Location    : Front_End_Design/verification_vip/sim_eeprom/tb/
// Project     : APB-SPI Hardware IP - Vendor EEPROM Interoperability Verification
// Description : Self-checking SystemVerilog testbench connecting APB_SPI_top
//               (SPI Master via AMBA 3 APB BFM + 18 SVA checkers) directly to
//               Microchip official commercial SPI EEPROM model M25LC256
//               (25LC256.v) with full datasheet specify timing checks.
//
// Plusargs    : +TEST_MODE=MODE0  (default: TC01..TC07 full suite, 0 timing errs)
//               +TEST_MODE=MODE3  (TC08: Mode 3 functional + tCSH observation)
//               +VERBOSE=1|0      (default: 1)
//               +GUI              (pause with $stop at end for waveform viewing)
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_apb_spi_eeprom;

    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. paremeter tập lệnh chuẩn Microchip 25LC256
    //--------------------------------------------------------------------------
    localparam logic [7:0] CMD_WRSR  = 8'h01; // Write Status Register
    localparam logic [7:0] CMD_WRITE = 8'h02; // Write Data to Memory Array
    localparam logic [7:0] CMD_READ  = 8'h03; // Read Data from Memory Array
    localparam logic [7:0] CMD_WRDI  = 8'h04; // Reset Write Enable Latch
    localparam logic [7:0] CMD_RDSR  = 8'h05; // Read Status Register
    localparam logic [7:0] CMD_WREN  = 8'h06; // Set Write Enable Latch

    // Vị trí các bit trong thanh ghi STATUS của 25LC256
    localparam int SR_WIP_BIT  = 0;           // Write-In-Process (RO)
    localparam int SR_WEL_BIT  = 1;           // Write Enable Latch (RO)
    localparam int SR_BP0_BIT  = 2;           // Block Protect 0 (R/W)
    localparam int SR_BP1_BIT  = 3;           // Block Protect 1 (R/W)
    localparam int SR_WPEN_BIT = 7;           // Write Protect Enable (R/W)

    //--------------------------------------------------------------------------
    // 2. Clock 50 MHz (T = 20 ns), Reset và tín hiệu kết nối DUT <-> EEPROM
    //--------------------------------------------------------------------------
    logic       PCLK;
    logic       PRESETn;
    logic       spi_irq;

    // Chân vật lý SPI Master từ DUT
    wire        dut_sclk_out;
    wire [3:0]  dut_cs_out;
    wire        dut_mosi_out;
    wire        dut_miso_out;

    // Đường MISO nối từ SO của 25LC256
    wire        eeprom_so;
    pullup (eeprom_so);

    // Chân điều khiển phần cứng phụ trợ của 25LC256
    logic       eeprom_wp_n;
    logic       eeprom_hold_n;

    // Biến theo dõi số lần CS_out[0] hạ mức thấp trong mỗi giao dịch burst
    int         cs_fall_cnt;
    always @(negedge dut_cs_out[0]) begin
        cs_fall_cnt++;
    end

    // Tạo PCLK = 50 MHz (nửa chu kỳ = 10 ns)
    initial begin
        PCLK = 1'b0;
        forever #(CLK_HALF_PERIOD) PCLK = ~PCLK;
    end

    // Khởi tạo trạng thái ban đầu các tín hiệu điều khiển
    initial begin
        PRESETn       = 1'b0;
        eeprom_wp_n   = 1'b1;
        eeprom_hold_n = 1'b1;
        cs_fall_cnt   = 0;
    end

    //--------------------------------------------------------------------------
    // 3. Khởi tạo APB Master BFM, DUT APB_SPI_top và EEPROM Microchip M25LC256
    //--------------------------------------------------------------------------
    apb_master_bfm apb_if (
        .PCLK    (PCLK),
        .PRESETn (PRESETn)
    );

    APB_SPI_top u_dut (
        // Hệ thống
        .PCLK     (PCLK),
        .PRESETn  (PRESETn),

        // Bus AMBA 3 APB
        .PSEL     (apb_if.PSEL),
        .PENABLE  (apb_if.PENABLE),
        .PWRITE   (apb_if.PWRITE),
        .PADDR    (apb_if.PADDR),
        .PWDATA   (apb_if.PWDATA),
        .PRDATA   (apb_if.PRDATA),
        .PREADY   (apb_if.PREADY),
        .PSLVERR  (apb_if.PSLVERR),
        .spi_irq  (spi_irq),

        // Giao diện SPI Master <-> Microchip M25LC256 (Slave kênh 0)
        .SCLK_out (dut_sclk_out),
        .CS_out   (dut_cs_out),
        .MOSI_out (dut_mosi_out),
        .MISO_in  (eeprom_so),

        // Giao diện SPI Slave (không dùng trong bài test Master -> EEPROM)
        .SCLK_in  (1'b0),
        .CS_in    (1'b1),
        .MOSI_in  (1'b0),
        .MISO_out (dut_miso_out)
    );

    // Mô hình EEPROM Microchip 25LC256 (RESET tích cực cao)
    M25LC256 u_eeprom (
        .SI     (dut_mosi_out),
        .SO     (eeprom_so),
        .SCK    (dut_sclk_out),
        .CS_N   (dut_cs_out[0]),
        .WP_N   (eeprom_wp_n),
        .HOLD_N (eeprom_hold_n),
        .RESET  (~PRESETn)
    );

    //--------------------------------------------------------------------------
    // 4. Binding 18 SVA Checkers vào DUT (giám sát đồng thời APB, FIFO, SPI)
    //--------------------------------------------------------------------------
    bind APB_SPI_top apb_spi_sva u_sva (
        .PCLK            (PCLK),
        .PRESETn         (PRESETn),
        .rstn_sync       (w_rstn_sync),
        .gated_clk       (w_gated_clk),

        .PSEL            (PSEL),
        .PENABLE         (PENABLE),
        .PWRITE          (PWRITE),
        .PADDR           (PADDR),
        .PWDATA          (PWDATA),
        .PRDATA          (PRDATA),
        .PREADY          (PREADY),
        .PSLVERR         (PSLVERR),

        .CLK_GATE_EN     (w_clk_gate_en),
        .en_latched      (u_clk_gating.en_latched),
        .clk_gate_en_reg (u_apb_interface.u_register_bank.clk_gate_en_reg),
        .spi_en_d1       (u_apb_interface.u_register_bank.spi_en_d1),
        .SPI_EN          (w_spi_en),
        .CPOL            (w_cpol),
        .CPHA            (w_cpha),
        .ROLE            (w_role),
        .DIVISOR         (w_divisor),
        .tx_int_en_reg   (u_apb_interface.u_register_bank.tx_int_en_reg),
        .rx_int_en_reg   (u_apb_interface.u_register_bank.rx_int_en_reg),
        .rx_overrun_reg  (u_apb_interface.u_register_bank.rx_overrun_reg),
        .spi_irq         (spi_irq),

        .tx_full         (u_apb_interface.w_tx_full),
        .tx_empty        (w_tx_empty),
        .tx_pop          (w_tx_pop),
        .rx_full         (u_apb_interface.w_rx_full),
        .rx_empty        (u_apb_interface.w_rx_empty),
        .rx_push         (w_rx_push),

        .SPI_BUSY        (w_spi_busy),
        .baud_en         (u_spi_core.w_baud_en),
        .eff_divisor     (u_spi_core.w_eff_divisor),
        .SCLK_out        (SCLK_out),
        .CS_out          (CS_out),
        .MOSI_out        (MOSI_out),
        .MISO_out        (MISO_out),
        .sclk_in_rise    (u_spi_core.w_sclk_in_rise),
        .sclk_in_fall    (u_spi_core.w_sclk_in_fall)
    );

    //--------------------------------------------------------------------------
    // 5. Các Task điều khiển DUT & giao tiếp mức lệnh với Microchip M25LC256
    //--------------------------------------------------------------------------
    task automatic apply_reset();
        PRESETn       = 1'b0;
        eeprom_wp_n   = 1'b1;
        eeprom_hold_n = 1'b1;
        apb_if.reset_bus();

        repeat (4) @(posedge PCLK);
        #3;
        PRESETn = 1'b1;

        repeat (5) @(posedge PCLK);
        #1;
    endtask

    // Chờ SPI Master hoàn tất truyền và CS_out quay về 4'b1111
    task automatic wait_master_idle(input int max_cycles = 50000);
        int cyc;
        cyc = 0;
        repeat (2) @(posedge PCLK); #1;
        while (((u_dut.w_spi_busy !== 1'b0) || (dut_cs_out !== `CS_OUT_IDLE)) &&
               (cyc < max_cycles)) begin
            @(posedge PCLK); #1;
            cyc++;
        end
        if ((u_dut.w_spi_busy !== 1'b0) || (dut_cs_out !== `CS_OUT_IDLE)) begin
            log_fail($sformatf("TIMEOUT cho Master IDLE (BUSY=%b, CS_out=4'b%04b)",
                               u_dut.w_spi_busy, dut_cs_out));
        end
    endtask

    // Cấu hình an toàn APB_SPI_top ở chế độ Master (tắt SPI_EN -> đổi cấu hình -> bật lại)
    task automatic configure_spi_master (
        input logic [4:0]  data_len,
        input logic [15:0] divisor,
        input logic        cpol,
        input logic        cpha
    );
        wait_master_idle();

        // Bước 1: Ghi cấu hình khi SPI_EN = 0 để SCLK_out ổn định mức CPOL lúc CS_out = 4'b1111
        apb_if.write_ok(ADDR32_SPI_CTRL,
                        build_ctrl(data_len, 1'b0, 1'b0, 1'b1, cpha, cpol, 1'b1, 2'b00, 1'b0));
        apb_if.write_ok(ADDR32_SPI_BAUD, {16'd0, divisor});
        repeat (4) @(posedge PCLK); #1;

        // Bước 2: Bật SPI_EN = 1 (CS_SEL = 2'b00 chọn EEPROM trên CS_out[0])
        apb_if.write_ok(ADDR32_SPI_CTRL,
                        build_ctrl(data_len, 1'b0, 1'b0, 1'b1, cpha, cpol, 1'b1, 2'b00, 1'b1));
        repeat (2) @(posedge PCLK); #1;
    endtask

    // Gửi/nhận 1 giao dịch Burst liên tục độ dài bất kỳ (khung 8-bit, hỗ trợ > 16 byte)
    // Tự động nạp TX_fifo và rút RX_fifo song song để giữ CS_out[0] = 0 liên tục
    task automatic spi_burst_bytes (
        input  logic [7:0] tx_buf[],
        output logic [7:0] rx_buf[],
        input  string      op_label = "SPI_BURST"
    );
        int          total_len;
        int          tx_idx;
        int          rx_idx;
        int          guard_cnt;
        logic [31:0] st;
        logic [31:0] rd_word;

        total_len   = tx_buf.size();
        rx_buf      = new[total_len];
        tx_idx      = 0;
        rx_idx      = 0;
        guard_cnt   = 0;
        cs_fall_cnt = 0;

        while (((tx_idx < total_len) || (rx_idx < total_len)) && (guard_cnt < 100000)) begin
            apb_if.read_status(st);

            // Kiểm tra không xảy ra tràn RX_fifo trong quá trình streaming
            if (st[`STAT_RX_OVR_BIT] === 1'b1) begin
                log_fail($sformatf("%s: Phat hien RX_OVERRUN trong burst %0d byte!", op_label, total_len));
            end

            // Ưu tiên nạp TX để TX_fifo không bao giờ cạn giữa chừng
            if ((tx_idx < total_len) && (!st[`STAT_TX_FULL_BIT])) begin
                apb_if.write_ok(ADDR32_SPI_TXDATA, {24'd0, tx_buf[tx_idx]});
                tx_idx++;
            end

            // Rút RX ngay khi có dữ liệu
            if ((rx_idx < total_len) && (!st[`STAT_RX_EMPTY_BIT])) begin
                apb_if.read_ok(ADDR32_SPI_RXDATA, rd_word);
                rx_buf[rx_idx] = rd_word[7:0];
                rx_idx++;
            end

            guard_cnt++;
        end

        if ((tx_idx != total_len) || (rx_idx != total_len)) begin
            log_fail($sformatf("%s: TIMEOUT streaming (tx=%0d/%0d, rx=%0d/%0d)",
                               op_label, tx_idx, total_len, rx_idx, total_len));
        end

        wait_master_idle();

        // Xác nhận toàn bộ giao dịch diễn ra trong đúng 1 xung CS_out[0] = 0 liên tục
        check_int({op_label, " [CS_N single continuous pulse]"}, cs_fall_cnt, 1);
    endtask

    // Lệnh WREN (0x06): Bật chốt cho phép ghi WEL = 1
    task automatic eeprom_wren();
        logic [7:0] tx[];
        logic [7:0] rx[];
        tx    = new[1];
        tx[0] = CMD_WREN;
        spi_burst_bytes(tx, rx, "EEPROM_WREN");
    endtask

    // Lệnh WRDI (0x04): Xóa chốt cho phép ghi WEL = 0
    task automatic eeprom_wrdi();
        logic [7:0] tx[];
        logic [7:0] rx[];
        tx    = new[1];
        tx[0] = CMD_WRDI;
        spi_burst_bytes(tx, rx, "EEPROM_WRDI");
    endtask

    // Lệnh RDSR (0x05): Đọc thanh ghi trạng thái 8-bit của 25LC256
    task automatic eeprom_rdsr(output logic [7:0] status_byte, input bit quiet = 1'b0);
        logic [7:0] tx[];
        logic [7:0] rx[];
        bit         saved_verbose;

        tx    = new[2];
        tx[0] = CMD_RDSR;
        tx[1] = 8'hFF;
        saved_verbose = g_verbose;
        if (quiet) g_verbose = 1'b0;
        spi_burst_bytes(tx, rx, "EEPROM_RDSR");
        g_verbose   = saved_verbose;
        status_byte = rx[1];
    endtask

    // Lệnh WRSR (0x01): Ghi thanh ghi trạng thái (WPEN, BP1, BP0)
    task automatic eeprom_wrsr(input logic [7:0] sr_val);
        logic [7:0] tx[];
        logic [7:0] rx[];
        tx    = new[2];
        tx[0] = CMD_WRSR;
        tx[1] = sr_val;
        spi_burst_bytes(tx, rx, "EEPROM_WRSR");
    endtask

    // Lệnh WRITE (0x02): Ghi mảng dữ liệu (1..64 byte) trong 1 xung CS_N duy nhất
    task automatic eeprom_write_bytes (
        input logic [15:0] start_addr,
        input logic [7:0]  data_in[],
        input string       label = "EEPROM_WRITE"
    );
        int         n;
        logic [7:0] tx[];
        logic [7:0] rx[];

        n     = data_in.size();
        tx    = new[3 + n];
        tx[0] = CMD_WRITE;
        tx[1] = start_addr[15:8];
        tx[2] = start_addr[7:0];
        for (int i = 0; i < n; i++) begin
            tx[3 + i] = data_in[i];
        end
        spi_burst_bytes(tx, rx, label);
    endtask

    // Lệnh READ (0x03): Đọc mảng dữ liệu (1..N byte) trong 1 xung CS_N duy nhất
    task automatic eeprom_read_bytes (
        input  logic [15:0] start_addr,
        input  int          num_bytes,
        output logic [7:0]  data_out[],
        input  string       label = "EEPROM_READ"
    );
        logic [7:0] tx[];
        logic [7:0] rx[];

        tx       = new[3 + num_bytes];
        data_out = new[num_bytes];
        tx[0]    = CMD_READ;
        tx[1]    = start_addr[15:8];
        tx[2]    = start_addr[7:0];
        for (int i = 0; i < num_bytes; i++) begin
            tx[3 + i] = 8'hFF;
        end

        spi_burst_bytes(tx, rx, label);

        for (int i = 0; i < num_bytes; i++) begin
            data_out[i] = rx[3 + i];
        end
    endtask

    // Polling WIP = 1 -> 0 qua lệnh RDSR thực trong suốt chu kỳ ghi nội bộ tWC = 5 ms
    task automatic eeprom_wait_write_complete (
        input  string      label,
        input  bit         expect_wip_high = 1'b1,
        output logic [7:0] final_sr
    );
        logic [7:0] sr;
        int         poll_idx;
        time        t_start;
        time        t_elapsed_us;

        t_start = $time;
        #1000; // Chờ 1 us sau sườn lên CS_N rồi đọc RDSR lần đầu
        eeprom_rdsr(sr, 1'b1);

        if (expect_wip_high) begin
            check_bit({label, " [RDSR WIP=1 sau WRITE/WRSR]"}, sr[SR_WIP_BIT], 1'b1);
        end

        poll_idx = 1;
        while ((sr[SR_WIP_BIT] === 1'b1) && (poll_idx <= 20)) begin
            #500_000; // Đợi 0.5 ms mỗi lần poll (~10 lần cho tWC = 5 ms)
            eeprom_rdsr(sr, 1'b1);
            poll_idx++;
        end

        t_elapsed_us = ($time - t_start) / 1000;
        final_sr     = sr;

        check_bit({label, " [RDSR WIP=0 hoan tat tWC]"}, sr[SR_WIP_BIT], 1'b0);
        check_bit({label, " [RDSR WEL=0 tu xoa sau ghi]"}, sr[SR_WEL_BIT], 1'b0);

        if (expect_wip_high) begin
            check_cond({label, " [Thoi gian tWC hop le ~5 ms]"},
                       (t_elapsed_us >= 4900) && (t_elapsed_us <= 6000),
                       $sformatf("elapsed = %0d us (%0d lan poll RDSR), final_SR = 0x%02h",
                                 t_elapsed_us, poll_idx, final_sr));
        end
    endtask

    //--------------------------------------------------------------------------
    // 6. Kịch bản kiểm thử (MODE0: TC01..TC07 | MODE3: TC08)
    //--------------------------------------------------------------------------
    task automatic run_mode0_suite();
        logic [7:0]  sr;
        logic [7:0]  wr1[];
        logic [7:0]  rd1[];
        logic [7:0]  wr12[];
        logic [7:0]  rd12[];
        logic [7:0]  wr32[];
        logic [7:0]  rd32[];
        logic [31:0] w32_tx0, w32_tx1, w32_rx0, w32_rx1;
        int          mismatch;

        wr1  = new[1];
        wr12 = new[12];
        wr32 = new[32];

        log_banner("BUOC 1: KIEM THU APB_SPI_TOP <-> MICROCHIP M25LC256 (SPI MODE 0)");

        // Cấu hình khởi đầu: Mode 0 (CPOL=0, CPHA=0), 8-bit, DIVISOR=8 (3.125 MHz)
        // t_half = 160 ns (> tV=50ns + 2-FF sync=40ns), tCSH = 180 ns (> 100 ns)
        apply_reset();
        configure_spi_master(5'd7, 16'd8, 1'b0, 1'b0);

        //----------------------------------------------------------------------
        // TC01: Kiểm tra Reset, WREN (0x06), RDSR (0x05) và WRDI (0x04)
        //----------------------------------------------------------------------
        log_section("TC01: Reset, WREN (0x06), RDSR (0x05) & WRDI (0x04) [Mode 0, DIV=8]");
        eeprom_rdsr(sr);
        check_eq32("TC01: Initial RDSR = 0x00", {24'd0, sr}, 32'h0000_0000);

        eeprom_wren();
        eeprom_rdsr(sr);
        check_eq32("TC01: RDSR sau WREN (WEL=1)", {24'd0, sr}, 32'h0000_0002);

        eeprom_wrdi();
        eeprom_rdsr(sr);
        check_eq32("TC01: RDSR sau WRDI (WEL=0)", {24'd0, sr}, 32'h0000_0000);

        //----------------------------------------------------------------------
        // TC02: Ghi 1 byte (WRITE 0x02), Polling WIP qua tWC = 5 ms, Đọc lại (READ 0x03)
        //----------------------------------------------------------------------
        log_section("TC02: Single-Byte WRITE, Real tWC (5 ms) WIP Polling & READ [Mode 0, DIV=8]");
        eeprom_wren();
        wr1[0] = 8'hA5;
        eeprom_write_bytes(16'h0010, wr1, "TC02_WRITE_1B");
        eeprom_wait_write_complete("TC02", 1'b1, sr);

        eeprom_read_bytes(16'h0010, 1, rd1, "TC02_READ_1B");
        check_eq32("TC02: READ[0x0010] == 0xA5", {24'd0, rd1[0]}, 32'h0000_00A5);

        //----------------------------------------------------------------------
        // TC03: Xác minh bảo vệ ghi khi WEL = 0 (không gọi WREN trước WRITE)
        //----------------------------------------------------------------------
        log_section("TC03: Write Rejection khi WEL = 0 [Mode 0, DIV=8]");
        wr1[0] = 8'h33;
        eeprom_write_bytes(16'h0010, wr1, "TC03_WRITE_NO_WREN");
        #1000;
        eeprom_rdsr(sr);
        check_bit("TC03: WIP van bang 0 (lenh ghi bi tu choi)", sr[SR_WIP_BIT], 1'b0);

        eeprom_read_bytes(16'h0010, 1, rd1, "TC03_READ_VERIFY");
        check_eq32("TC03: Du lieu tai 0x0010 giu nguyen 0xA5", {24'd0, rd1[0]}, 32'h0000_00A5);

        //----------------------------------------------------------------------
        // TC04: Ghi & đọc cụm 12 byte liên tục trong 1 khung TX_fifo (15 byte <= 16)
        //----------------------------------------------------------------------
        log_section("TC04: 12-Byte Continuous Page Burst WRITE & READ [Mode 0, DIV=8]");
        for (int i = 0; i < 12; i++) begin
            wr12[i] = 8'hB0 + i[7:0];
        end
        eeprom_wren();
        eeprom_write_bytes(16'h0040, wr12, "TC04_WRITE_12B");
        eeprom_wait_write_complete("TC04", 1'b1, sr);

        eeprom_read_bytes(16'h0040, 12, rd12, "TC04_READ_12B");
        mismatch = 0;
        for (int i = 0; i < 12; i++) begin
            if (rd12[i] !== wr12[i]) begin
                mismatch++;
                log_fail($sformatf("TC04: Sai lech byte[%0d] @0x%04h: act=0x%02h exp=0x%02h",
                                   i, 16'h0040 + i, rd12[i], wr12[i]));
            end
        end
        check_int("TC04: So khop toan bo 12 byte (0 mismatch)", mismatch, 0);

        //----------------------------------------------------------------------
        // TC05: Chế độ khung đóng gói 32-bit (DATA_LEN = 31) trên APB_SPI_top
        //----------------------------------------------------------------------
        log_section("TC05: 32-Bit Packed Frame WRITE & READ (DATA_LEN=31) [Mode 0, DIV=8]");
        // Bật WEL bằng 1 lệnh 8-bit trước
        eeprom_wren();

        // Chuyển sang khung 32-bit: 1 từ APB ghi trọn lệnh WRITE(0x02)+ADDR(0x0120)+DATA(0x5E)
        configure_spi_master(5'd31, 16'd8, 1'b0, 1'b0);
        cs_fall_cnt = 0;
        w32_tx0 = {CMD_WRITE, 16'h0120, 8'h5E};
        apb_if.write_ok(ADDR32_SPI_TXDATA, w32_tx0);
        wait_master_idle();
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx0);
        check_int("TC05a: 32-bit single-word WRITE [CS_N=1 pulse]", cs_fall_cnt, 1);

        // Quay lại 8-bit để poll WIP cho sạch chuẩn
        configure_spi_master(5'd7, 16'd8, 1'b0, 1'b0);
        eeprom_wait_write_complete("TC05a", 1'b1, sr);

        // Đọc lại bằng đúng 1 từ 32-bit: READ(0x03)+ADDR(0x0120)+DUMMY(0xFF) -> byte [7:0]
        configure_spi_master(5'd31, 16'd8, 1'b0, 1'b0);
        cs_fall_cnt = 0;
        apb_if.write_ok(ADDR32_SPI_TXDATA, {CMD_READ, 16'h0120, 8'hFF});
        wait_master_idle();
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx0);
        check_int("TC05a: 32-bit single-word READ [CS_N=1 pulse]", cs_fall_cnt, 1);
        check_eq32("TC05a: 32-bit READ[0x0120] byte[7:0] == 0x5E", {24'd0, w32_rx0[7:0]}, 32'h0000_005E);

        // Burst 2 từ 32-bit (= 8 byte: 3 header + 5 payload: 0x11, 0x22, 0x33, 0x44, 0x55)
        configure_spi_master(5'd7, 16'd8, 1'b0, 1'b0);
        eeprom_wren();

        configure_spi_master(5'd31, 16'd8, 1'b0, 1'b0);
        cs_fall_cnt = 0;
        w32_tx0 = {CMD_WRITE, 16'h0140, 8'h11};
        w32_tx1 = {8'h22, 8'h33, 8'h44, 8'h55};
        apb_if.write_ok(ADDR32_SPI_TXDATA, w32_tx0);
        apb_if.write_ok(ADDR32_SPI_TXDATA, w32_tx1);
        wait_master_idle();
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx0);
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx1);
        check_int("TC05b: 32-bit 2-word burst WRITE [CS_N=1 pulse]", cs_fall_cnt, 1);

        configure_spi_master(5'd7, 16'd8, 1'b0, 1'b0);
        eeprom_wait_write_complete("TC05b", 1'b1, sr);

        configure_spi_master(5'd31, 16'd8, 1'b0, 1'b0);
        cs_fall_cnt = 0;
        apb_if.write_ok(ADDR32_SPI_TXDATA, {CMD_READ, 16'h0140, 8'hFF});
        apb_if.write_ok(ADDR32_SPI_TXDATA, 32'hFFFF_FFFF);
        wait_master_idle();
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx0);
        apb_if.read_ok(ADDR32_SPI_RXDATA, w32_rx1);
        check_int("TC05b: 32-bit 2-word burst READ [CS_N=1 pulse]", cs_fall_cnt, 1);
        check_eq32("TC05b: Byte 0 (@0x0140) == 0x11", {24'd0, w32_rx0[7:0]}, 32'h0000_0011);
        check_eq32("TC05b: Bytes 1..4 (@0x0141..0x0144) == 0x22334455", w32_rx1, 32'h2233_4455);

        // Quay lại cấu hình 8-bit
        configure_spi_master(5'd7, 16'd8, 1'b0, 1'b0);

        //----------------------------------------------------------------------
        // TC06: WRSR (0x01), Khóa vùng nhớ Block Protect (BP=01) & chân WP_N
        //----------------------------------------------------------------------
        log_section("TC06: WRSR (0x01), Block Protect (0x6000..0x7FFF) & WP_N [Mode 0, DIV=8]");
        // Ghi trước dữ liệu mốc tại 0x6000 (vùng trên) và 0x0200 (vùng dưới)
        eeprom_wren();
        wr1[0] = 8'h5A;
        eeprom_write_bytes(16'h6000, wr1, "TC06_SEED_6000");
        eeprom_wait_write_complete("TC06_SEED_6000", 1'b1, sr);

        eeprom_wren();
        wr1[0] = 8'hC3;
        eeprom_write_bytes(16'h0200, wr1, "TC06_SEED_0200");
        eeprom_wait_write_complete("TC06_SEED_0200", 1'b1, sr);

        // Bật WPEN=1, BP1=0, BP0=1 (0x84) -> bảo vệ 1/4 trên (0x6000..0x7FFF)
        eeprom_wren();
        eeprom_wrsr(8'h84);
        eeprom_wait_write_complete("TC06_WRSR_LOCK", 1'b1, sr);
        check_eq32("TC06: RDSR sau WRSR(0x84)", {24'd0, sr}, 32'h0000_0084);

        // Thử ghi đè vào vùng bảo vệ 0x6000 -> phải bị chặn
        eeprom_wren();
        wr1[0] = 8'hEE;
        eeprom_write_bytes(16'h6000, wr1, "TC06_WRITE_PROTECTED");
        #1000;
        eeprom_rdsr(sr);
        check_bit("TC06: Ghi vung bao ve 0x6000 bi chan (WIP=0)", sr[SR_WIP_BIT], 1'b0);
        eeprom_read_bytes(16'h6000, 1, rd1, "TC06_READ_6000");
        check_eq32("TC06: Du lieu tai 0x6000 van giu 0x5A", {24'd0, rd1[0]}, 32'h0000_005A);

        // Thử ghi vào vùng không bảo vệ 0x0200 -> phải thành công
        eeprom_wren();
        wr1[0] = 8'h3C;
        eeprom_write_bytes(16'h0200, wr1, "TC06_WRITE_UNPROTECTED");
        eeprom_wait_write_complete("TC06_WRITE_0200", 1'b1, sr);
        eeprom_read_bytes(16'h0200, 1, rd1, "TC06_READ_0200");
        check_eq32("TC06: Du lieu tai 0x0200 cap nhat 0x3C", {24'd0, rd1[0]}, 32'h0000_003C);

        // Kéo chân phần cứng WP_N = 0 (WPEN=1) -> khóa không cho sửa thanh ghi STATUS
        eeprom_wp_n = 1'b0;
        #200;
        eeprom_wren();
        eeprom_wrsr(8'h00);
        #1000;
        eeprom_rdsr(sr);
        check_eq32("TC06: WP_N=0 khoa WRSR, RDSR giu nguyen 0x84", {24'd0, sr}, 32'h0000_0084);

        // Nhả WP_N = 1 -> cho phép mở khóa WRSR(0x00)
        eeprom_wp_n = 1'b1;
        #200;
        eeprom_wren();
        eeprom_wrsr(8'h00);
        eeprom_wait_write_complete("TC06_WRSR_UNLOCK", 1'b1, sr);
        check_eq32("TC06: RDSR sau mo khoa == 0x00", {24'd0, sr}, 32'h0000_0000);

        //----------------------------------------------------------------------
        // TC07: High-Speed 32-Byte Streaming Burst tại DIVISOR = 6 (4.167 MHz)
        //       Vượt độ sâu FIFO 16 phần tử (35 byte liên tục trong 1 xung CS_N)
        //       t_half = 120 ns (> tV=50ns + 2-FF sync=40ns), tCSH = 140 ns (> 100 ns)
        //----------------------------------------------------------------------
        log_section("TC07: High-Speed 32-Byte Streaming Page Burst [Mode 0, DIV=6, 4.167 MHz]");
        configure_spi_master(5'd7, 16'd6, 1'b0, 1'b0);

        for (int i = 0; i < 32; i++) begin
            wr32[i] = (8'hD0 ^ i[7:0]) + i[7:0];
        end
        eeprom_wren();
        eeprom_write_bytes(16'h0300, wr32, "TC07_WRITE_32B_DIV6");
        eeprom_wait_write_complete("TC07", 1'b1, sr);

        eeprom_read_bytes(16'h0300, 32, rd32, "TC07_READ_32B_DIV6");
        mismatch = 0;
        for (int i = 0; i < 32; i++) begin
            if (rd32[i] !== wr32[i]) begin
                mismatch++;
                log_fail($sformatf("TC07: Sai lech byte[%0d] @0x%04h: act=0x%02h exp=0x%02h",
                                   i, 16'h0300 + i, rd32[i], wr32[i]));
            end
        end
        check_int("TC07: So khop toan bo 32 byte streaming (0 mismatch)", mismatch, 0);

        print_final_summary("APB_SPI_TOP <-> MICROCHIP M25LC256 (MODE 0 FULL SUITE)");
    endtask

    //--------------------------------------------------------------------------
    // 7. Kịch bản tùy chọn cho Mode 3 (CPOL=1, CPHA=1): quan sát chức năng & tCSH
    //--------------------------------------------------------------------------
    task automatic run_mode3_suite();
        logic [7:0] sr;
        logic [7:0] wr8[];
        logic [7:0] rd8[];
        int         mismatch;

        wr8 = new[8];

        log_banner("BUOC 1 (BO SUNG): KIEM THU APB_SPI_TOP <-> M25LC256 (SPI MODE 3)");

        apply_reset();
        configure_spi_master(5'd7, 16'd8, 1'b1, 1'b1);

        log_section("TC08: Mode 3 WREN, 8-Byte Burst WRITE, tWC Polling & READ [DIV=8]");
        eeprom_wren();
        eeprom_rdsr(sr);
        check_eq32("TC08: Mode 3 RDSR sau WREN (WEL=1)", {24'd0, sr}, 32'h0000_0002);

        for (int i = 0; i < 8; i++) begin
            wr8[i] = 8'h70 + i[7:0];
        end
        eeprom_write_bytes(16'h0400, wr8, "TC08_MODE3_WRITE_8B");
        eeprom_wait_write_complete("TC08", 1'b1, sr);

        eeprom_read_bytes(16'h0400, 8, rd8, "TC08_MODE3_READ_8B");
        mismatch = 0;
        for (int i = 0; i < 8; i++) begin
            if (rd8[i] !== wr8[i]) begin
                mismatch++;
                log_fail($sformatf("TC08: Mode 3 sai lech byte[%0d]: act=0x%02h exp=0x%02h",
                                   i, rd8[i], wr8[i]));
            end
        end
        check_int("TC08: Mode 3 so khop toan bo 8 byte (0 mismatch)", mismatch, 0);

        print_final_summary("APB_SPI_TOP <-> MICROCHIP M25LC256 (MODE 3 OBSERVATION)");
    endtask

    //--------------------------------------------------------------------------
    // 8. Khối điều phối chính
    //--------------------------------------------------------------------------
    initial begin
        string test_mode;
        int    v_arg;

        reset_test_counters();

        if ($value$plusargs("VERBOSE=%d", v_arg)) begin
            g_verbose = (v_arg != 0);
        end else begin
            g_verbose = 1'b1;
        end

        if (!$value$plusargs("TEST_MODE=%s", test_mode)) begin
            test_mode = "MODE0";
        end

        if (test_mode == "MODE3") begin
            run_mode3_suite();
        end else begin
            run_mode0_suite();
        end

        if ($test$plusargs("GUI")) begin
            $stop;
        end else begin
            $finish;
        end
    end

endmodule : tb_apb_spi_eeprom
