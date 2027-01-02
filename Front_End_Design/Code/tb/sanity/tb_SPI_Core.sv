//==============================================================================
// File        : tb_SPI_Core.sv
// Location    : Code/tb/sanity/
// Project     : APB-SPI Hardware IP
// Description : Directed self-checking sanity testbench for SPI_Core
//               (input_conditioner, baud_gen, slave_select, shift_reg, spi_fsm)
// Version     : 02/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_SPI_Core;

    //--------------------------------------------------------------------------
    // gated_clk = 50 MHz (T = 20 ns)
    // nửa chu kỳ SCLK_in từ Master ngoài trong testcase Slave (12 chu kỳ = 2.08 MHz)
    //--------------------------------------------------------------------------
    localparam CLK_HALF_PERIOD = 10;
    localparam SLAVE_SCLK_HALF = 12;

    reg                        gated_clk;
    reg                        rstn_sync;
    reg                        SPI_EN;
    reg                        CPOL;
    reg                        CPHA;
    reg  [4:0]                 DATA_LEN;
    reg                        ROLE;
    reg  [`BAUD_DIV_WIDTH-1:0] DIVISOR;
    reg  [1:0]                 CS_SEL;
    wire                       SPI_BUSY;

    wire [`FIFO_DATA_WIDTH-1:0] tx_data;
    wire                        tx_empty;
    wire                        tx_pop;
    wire [`FIFO_DATA_WIDTH-1:0] rx_data;
    wire                        rx_push;

    // Giao diện vật lý SPI Master (nối loopback MISO_in = MOSI_out)
    wire                       SCLK_out;
    wire [3:0]                 CS_out;
    wire                       MOSI_out;
    wire                       MISO_in;

    // Giao diện vật lý SPI Slave (lái bởi mô hình Master ngoài trong testbench)
    reg                        SCLK_in;
    reg                        CS_in;
    reg                        MOSI_in;
    wire                       MISO_out;

    // Nối vòng cho các kịch bản Master Loopback
    assign MISO_in = MOSI_out;

    //--------------------------------------------------------------------------
    // Mô hình hàng đợi TX_fifo và RX_fifo phía APB_Interface
    //--------------------------------------------------------------------------
    reg                        tb_fifo_clr;
    reg                        tb_tx_push;
    reg  [`FIFO_DATA_WIDTH-1:0] tb_tx_wdata;

    reg  [`FIFO_DATA_WIDTH-1:0] tx_mem [0:`FIFO_DEPTH-1];
    reg  [`FIFO_PTR_WIDTH-1:0]  tx_wr_ptr;
    reg  [`FIFO_PTR_WIDTH-1:0]  tx_rd_ptr;

    reg  [`FIFO_DATA_WIDTH-1:0] rx_mem [0:`FIFO_DEPTH-1];
    reg  [`FIFO_PTR_WIDTH-1:0]  rx_wr_ptr;

    wire [`FIFO_PTR_WIDTH-1:0]  tx_count;
    wire [`FIFO_PTR_WIDTH-1:0]  rx_count;

    assign tx_count = tx_wr_ptr - tx_rd_ptr;
    assign rx_count = rx_wr_ptr;
    assign tx_empty = (tx_wr_ptr == tx_rd_ptr);
    assign tx_data  = tx_empty ? 32'h0000_0000 : tx_mem[tx_rd_ptr[3:0]];

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            tx_wr_ptr <= 5'd0;
            tx_rd_ptr <= 5'd0;
            rx_wr_ptr <= 5'd0;
        end else if (tb_fifo_clr) begin
            tx_wr_ptr <= 5'd0;
            tx_rd_ptr <= 5'd0;
            rx_wr_ptr <= 5'd0;
        end else begin
            if (tb_tx_push && (tx_count < `FIFO_DEPTH)) begin
                tx_mem[tx_wr_ptr[3:0]] <= tb_tx_wdata;
                tx_wr_ptr              <= tx_wr_ptr + 5'd1;
            end
            if (tx_pop && (!tx_empty)) begin
                tx_rd_ptr <= tx_rd_ptr + 5'd1;
            end
            if (rx_push && (rx_wr_ptr < `FIFO_DEPTH)) begin
                rx_mem[rx_wr_ptr[3:0]] <= rx_data;
                rx_wr_ptr              <= rx_wr_ptr + 5'd1;
            end
        end
    end

    //--------------------------------------------------------------------------
    // Mạch theo dõi CS_out và độ rộng xung SCLK_out trong quá trình mô phỏng
    //--------------------------------------------------------------------------
    reg        mon_clr;
    reg  [3:0] mon_cs_captured;     // Ghi nhận mẫu CS_out khi tích cực (!= 4'b1111)
    reg        mon_cs_was_low;      // Đánh dấu CS_out đã từng kéo thấp trong giao dịch
    integer    mon_cs_rehigh_cnt;   // Đếm số lần CS_out nhả lên 4'b1111
    integer    mon_sclk_high_cnt;   // Đếm số chu kỳ gated_clk mà SCLK_out == 1

    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            mon_cs_captured   <= `CS_OUT_IDLE;
            mon_cs_was_low    <= 1'b0;
            mon_cs_rehigh_cnt <= 0;
            mon_sclk_high_cnt <= 0;
        end else if (mon_clr) begin
            mon_cs_captured   <= `CS_OUT_IDLE;
            mon_cs_was_low    <= 1'b0;
            mon_cs_rehigh_cnt <= 0;
            mon_sclk_high_cnt <= 0;
        end else begin
            if (CS_out != `CS_OUT_IDLE) begin
                mon_cs_captured <= CS_out;
                mon_cs_was_low  <= 1'b1;
            end else if (mon_cs_was_low) begin
                mon_cs_was_low    <= 1'b0;
                mon_cs_rehigh_cnt <= mon_cs_rehigh_cnt + 1;
            end

            if (SCLK_out == 1'b1) begin
                mon_sclk_high_cnt <= mon_sclk_high_cnt + 1;
            end
        end
    end

    //--------------------------------------------------------------------------
    // Biến thống kê PASS/FAIL và biến phụ trợ 
    //--------------------------------------------------------------------------
    integer     pass_cnt;
    integer     fail_cnt;
    reg [15:0]  ext_rx_word0;
    reg [15:0]  ext_rx_word1;

    //--------------------------------------------------------------------------
    // Khởi tạo DUT 
    //--------------------------------------------------------------------------
    SPI_Core dut (
        .gated_clk (gated_clk),
        .rstn_sync (rstn_sync),
        .SPI_EN    (SPI_EN),
        .CPOL      (CPOL),
        .CPHA      (CPHA),
        .DATA_LEN  (DATA_LEN),
        .ROLE      (ROLE),
        .DIVISOR   (DIVISOR),
        .CS_SEL    (CS_SEL),
        .SPI_BUSY  (SPI_BUSY),
        .tx_data   (tx_data),
        .tx_empty  (tx_empty),
        .tx_pop    (tx_pop),
        .rx_data   (rx_data),
        .rx_push   (rx_push),
        .SCLK_out  (SCLK_out),
        .CS_out    (CS_out),
        .MOSI_out  (MOSI_out),
        .MISO_in   (MISO_in),
        .SCLK_in   (SCLK_in),
        .CS_in     (CS_in),
        .MOSI_in   (MOSI_in),
        .MISO_out  (MISO_out)
    );

    //--------------------------------------------------------------------------
    // Tạo gated_clk = 50 MHz
    //--------------------------------------------------------------------------
    initial begin
        gated_clk = 1'b0;
        forever #CLK_HALF_PERIOD gated_clk = ~gated_clk;
    end

    //--------------------------------------------------------------------------
    // Self-Checking Tasks in PASS / FAIL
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

    task check_int;
        input [8*56-1:0] test_name;
        input integer    actual;
        input integer    expected;
        begin
            if (actual === expected) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s | actual = %0d", test_name, actual);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s | actual = %0d, expected = %0d (t=%0t ns)",
                         test_name, actual, expected, $time);
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Các task điều khiển hàng đợi TB và mạch theo dõi
    //--------------------------------------------------------------------------
    task clear_tb_queues_and_mon;
        begin
            @(posedge gated_clk); #1;
            tb_fifo_clr = 1'b1;
            mon_clr     = 1'b1;
            @(posedge gated_clk); #1;
            tb_fifo_clr = 1'b0;
            mon_clr     = 1'b0;
        end
    endtask

    task push_tx_word;
        input [31:0] word_in;
        begin
            @(posedge gated_clk); #1;
            tb_tx_wdata = word_in;
            tb_tx_push  = 1'b1;
            @(posedge gated_clk); #1;
            tb_tx_push  = 1'b0;
        end
    endtask

    task wait_master_done;
        input integer max_cycles;
        integer cyc;
        begin
            cyc = 0;
            // Chờ ít nhất 2 chu kỳ để Master bắt đầu chuyển trạng thái
            repeat (2) @(posedge gated_clk);
            #1;
            while ((SPI_BUSY === 1'b1) && (cyc < max_cycles)) begin
                @(posedge gated_clk);
                #1;
                cyc = cyc + 1;
            end
            if (cyc >= max_cycles) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TIMEOUT cho Master hoan tat giao dich (t=%0t ns)", $time);
            end
            // Chờ thêm 2 chu kỳ để CS_out chốt hoàn toàn về 4'b1111
            repeat (2) @(posedge gated_clk);
            #1;
        end
    endtask

    //--------------------------------------------------------------------------
    // Các task Master ngoài giao tiếp với DUT ở chế độ Slave (16-bit)
    //--------------------------------------------------------------------------
    // Mode 0 (CPOL = 0, CPHA = 0): lấy mẫu sườn lên, dịch sườn xuống
    task ext_master_xfer16_mode0;
        input  [15:0] m_tx;
        output [15:0] m_rx;
        integer b;
        begin
            m_rx = 16'h0000;
            for (b = 15; b >= 0; b = b - 1) begin
                MOSI_in = m_tx[b];
                repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
                m_rx[b] = MISO_out;
                SCLK_in = 1'b1;                 // Sườn lên (leading edge)
                repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
                SCLK_in = 1'b0;                 // Sườn xuống (trailing edge)
            end
        end
    endtask

    // Mode 3 (CPOL = 1, CPHA = 1): dịch sườn xuống, lấy mẫu sườn lên
    task ext_master_xfer16_mode3;
        input  [15:0] m_tx;
        output [15:0] m_rx;
        integer b;
        begin
            m_rx = 16'h0000;
            for (b = 15; b >= 0; b = b - 1) begin
                SCLK_in = 1'b0;                 // Sườn xuống (leading edge)
                MOSI_in = m_tx[b];
                repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
                m_rx[b] = MISO_out;
                SCLK_in = 1'b1;                 // Sườn lên (trailing edge)
                repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Test Scenario
    //--------------------------------------------------------------------------
    initial begin
        // Khởi tạo giá trị ban đầu
        pass_cnt    = 0;
        fail_cnt    = 0;
        rstn_sync   = 1'b0;
        SPI_EN      = 1'b0;
        CPOL        = 1'b0;
        CPHA        = 1'b0;
        DATA_LEN    = `RST_DATA_LEN;
        ROLE        = `RST_ROLE;
        DIVISOR     = `RST_DIVISOR;
        CS_SEL      = `RST_CS_SEL;
        SCLK_in     = 1'b0;
        CS_in       = 1'b1;
        MOSI_in     = 1'b0;
        tb_fifo_clr = 1'b0;
        tb_tx_push  = 1'b0;
        tb_tx_wdata = 32'h0000_0000;
        mon_clr     = 1'b0;

        $display("======================================================================");
        $display("                         Let's get started                            ");
        $display("======================================================================");

        // Giữ Reset trong 3 chu kỳ rồi nhả Reset
        repeat (3) @(posedge gated_clk); #1;
        rstn_sync = 1'b1;
        @(posedge gated_clk); #1;

        //======================================================================
        // TC1: Trạng thái mặc định sau Reset & đồng bộ cực tính SCLK_out (CPOL)
        //======================================================================
        $display("\n--- TC1: Trang thai sau Reset & dong bo CPOL khi ranh ---");
        check_bit("TC1: SPI_BUSY = 0 sau Reset",     SPI_BUSY, 1'b0);
        check_4  ("TC1: CS_out = 4'b1111 sau Reset", CS_out,   `CS_OUT_IDLE);
        check_bit("TC1: SCLK_out = 0 khi CPOL=0",    SCLK_out, 1'b0);
        check_bit("TC1: MOSI_out = 0 khi SPI_EN=0",  MOSI_out, 1'b0);
        check_bit("TC1: MISO_out = 0 khi SPI_EN=0",  MISO_out, 1'b0);
        check_bit("TC1: tx_pop = 0 sau Reset",       tx_pop,   1'b0);
        check_bit("TC1: rx_push = 0 sau Reset",      rx_push,  1'b0);

        // Kiểm tra SCLK_out tự đồng bộ theo CPOL = 1 khi ở trạng thái nghỉ
        CPOL = 1'b1;
        repeat (2) @(posedge gated_clk); #1;
        check_bit("TC1: SCLK_out = 1 khi CPOL=1",    SCLK_out, 1'b1);
        CPOL = 1'b0;
        repeat (2) @(posedge gated_clk); #1;
        check_bit("TC1: SCLK_out = 0 khi CPOL=0",    SCLK_out, 1'b0);

        //======================================================================
        // TC2: Master Loopback cả 4 SPI Mode (0..3), 4 kênh CS_SEL & đa độ dài
        //======================================================================
        $display("\n--- TC2: Master Loopback 4 SPI Modes (8/16/24/32-bit) & CS_SEL ---");
        ROLE = 1'b1;

        // Mode 0: CPOL=0, CPHA=0, 8-bit (DATA_LEN=7), CS_SEL=0, DIVISOR=4
        // Kiểm tra cắt đúng 8 bit thấp (các bit cao 31:8 của rx_data phải = 0)
        clear_tb_queues_and_mon();
        CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd7; CS_SEL = 2'b00; DIVISOR = 16'd4;
        SPI_EN = 1'b1;
        push_tx_word(32'hFFFF_FF5A);
        wait_master_done(500);
        check_int("TC2: Mode 0 rx_count = 1",        rx_count,        1);
        check_32 ("TC2: Mode 0 8-bit RX = 0x5A",     rx_mem[0],       32'h0000_005A);
        check_4  ("TC2: Mode 0 CS_out = 4'b1110",    mon_cs_captured, `CS_OUT_SLAVE0);

        // Mode 1: CPOL=0, CPHA=1, 16-bit (DATA_LEN=15), CS_SEL=1, DIVISOR=6
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        CPOL = 1'b0; CPHA = 1'b1; DATA_LEN = 5'd15; CS_SEL = 2'b01; DIVISOR = 16'd6;
        SPI_EN = 1'b1;
        push_tx_word(32'hDEAD_A5C3);
        wait_master_done(1000);
        check_int("TC2: Mode 1 rx_count = 1",        rx_count,        1);
        check_32 ("TC2: Mode 1 16-bit RX = 0xA5C3",  rx_mem[0],       32'h0000_A5C3);
        check_4  ("TC2: Mode 1 CS_out = 4'b1101",    mon_cs_captured, `CS_OUT_SLAVE1);

        // Mode 2: CPOL=1, CPHA=0, 24-bit (DATA_LEN=23), CS_SEL=2, DIVISOR=8
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        CPOL = 1'b1; CPHA = 1'b0; DATA_LEN = 5'd23; CS_SEL = 2'b10; DIVISOR = 16'd8;
        repeat (2) @(posedge gated_clk); #1;
        SPI_EN = 1'b1;
        push_tx_word(32'hFF12_3456);
        wait_master_done(1500);
        check_int("TC2: Mode 2 rx_count = 1",        rx_count,        1);
        check_32 ("TC2: Mode 2 24-bit RX = 0x123456",rx_mem[0],       32'h0012_3456);
        check_4  ("TC2: Mode 2 CS_out = 4'b1011",    mon_cs_captured, `CS_OUT_SLAVE2);

        // Mode 3: CPOL=1, CPHA=1, 32-bit (DATA_LEN=31), CS_SEL=3, DIVISOR=4
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        CPOL = 1'b1; CPHA = 1'b1; DATA_LEN = 5'd31; CS_SEL = 2'b11; DIVISOR = 16'd4;
        repeat (2) @(posedge gated_clk); #1;
        SPI_EN = 1'b1;
        push_tx_word(32'h89AB_CDEF);
        wait_master_done(1500);
        check_int("TC2: Mode 3 rx_count = 1",        rx_count,        1);
        check_32 ("TC2: Mode 3 32-bit RX=0x89ABCDEF",rx_mem[0],       32'h89AB_CDEF);
        check_4  ("TC2: Mode 3 CS_out = 4'b0111",    mon_cs_captured, `CS_OUT_SLAVE3);

        //======================================================================
        // TC3: Master 1-bit + Kẹp DIVISOR (1 -> 4) & Burst 3 words (CPHA=0, 1)
        //======================================================================
        $display("\n--- TC3: Master 1-bit + Kep DIVISOR & Burst 3 words ---");
        // TC3a: Khung cực tiểu 1-bit với DIVISOR = 1 (phải bị kẹp về 4 chu kỳ)
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd0; CS_SEL = 2'b00; DIVISOR = 16'd1;
        repeat (2) @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        SPI_EN = 1'b1;
        push_tx_word(32'h0000_0001);
        wait_master_done(200);
        check_32 ("TC3a: 1-bit RX = 0x00000001",     rx_mem[0],         32'h0000_0001);
        check_int("TC3a: Kep DIVISOR=1 -> T_half=4", mon_sclk_high_cnt, 4);

        // TC3b: Burst 3 words liên tục ở Mode 0 (CPHA = 0), 16-bit
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd15; CS_SEL = 2'b00; DIVISOR = 16'd4;
        // Nạp sẵn 3 words trước khi bật SPI_EN để chạy Burst không ngắt quãng
        push_tx_word(32'h0000_1111);
        push_tx_word(32'h0000_2222);
        push_tx_word(32'h0000_3333);
        SPI_EN = 1'b1;
        wait_master_done(2000);
        check_int("TC3b: Burst CPHA=0 rx_count = 3",  rx_count,          3);
        check_32 ("TC3b: Burst CPHA=0 word 0",        rx_mem[0],         32'h0000_1111);
        check_32 ("TC3b: Burst CPHA=0 word 1",        rx_mem[1],         32'h0000_2222);
        check_32 ("TC3b: Burst CPHA=0 word 2",        rx_mem[2],         32'h0000_3333);
        check_int("TC3b: CS_out giu lien tuc (1 lan)",mon_cs_rehigh_cnt, 1);

        // TC3c: Burst 3 words liên tục ở Mode 1 (CPHA = 1), 16-bit
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        CPOL = 1'b0; CPHA = 1'b1; DATA_LEN = 5'd15; CS_SEL = 2'b00; DIVISOR = 16'd4;
        push_tx_word(32'h0000_AAAA);
        push_tx_word(32'h0000_5555);
        push_tx_word(32'h0000_F00F);
        SPI_EN = 1'b1;
        wait_master_done(2000);
        check_int("TC3c: Burst CPHA=1 rx_count = 3",  rx_count,          3);
        check_32 ("TC3c: Burst CPHA=1 word 0",        rx_mem[0],         32'h0000_AAAA);
        check_32 ("TC3c: Burst CPHA=1 word 1",        rx_mem[1],         32'h0000_5555);
        check_32 ("TC3c: Burst CPHA=1 word 2",        rx_mem[2],         32'h0000_F00F);
        check_int("TC3c: CS_out giu lien tuc (1 lan)",mon_cs_rehigh_cnt, 1);

        //======================================================================
        // TC4: Slave Mode Full-Duplex (Mode 0 & Mode 3), Lọc Glitch & tx_loaded
        //======================================================================
        $display("\n--- TC4: Slave Mode Full-Duplex, Loc Glitch & Bao toan tx_loaded ---");
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();

        // TC4a: Slave Mode 0 (CPOL=0, CPHA=0), 16-bit
        ROLE = 1'b0; CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd15;
        CS_in = 1'b1; SCLK_in = 1'b0; MOSI_in = 1'b0;
        // Nạp sẵn 2 words: Master chỉ đọc 1 word -> word 2 phải còn nguyên trong TX queue
        push_tx_word(32'h0000_A55A);
        push_tx_word(32'h0000_1234);
        repeat (10) @(posedge gated_clk); #1;
        SPI_EN = 1'b1;
        repeat (2) @(posedge gated_clk); #1;

        // Bơm nhiễu 1 chu kỳ trên CS_in khi đang rảnh -> phải bị bộ lọc 3/4 loại bỏ
        CS_in = 1'b0;
        @(posedge gated_clk); #1;
        CS_in = 1'b1;
        repeat (10) @(posedge gated_clk); #1;
        check_bit("TC4a: Loc glitch CS_in -> BUSY=0", SPI_BUSY, 1'b0);
        check_int("TC4a: Loc glitch CS_in -> tx=2",   tx_count, 2);

        // Master ngoài kéo thấp CS_in hợp lệ
        CS_in = 1'b0;
        repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;

        // Bơm nhiễu 1 chu kỳ trên SCLK_in trước khung -> không được phát s_lead giả
        SCLK_in = 1'b1;
        @(posedge gated_clk); #1;
        SCLK_in = 1'b0;
        repeat (10) @(posedge gated_clk); #1;
        check_int("TC4a: Loc glitch SCLK_in -> tx=2", tx_count, 2);

        // Truyền 1 khung 16-bit Full-Duplex ở Mode 0
        ext_master_xfer16_mode0(16'h3C96, ext_rx_word0);
        repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
        CS_in = 1'b1;
        repeat (12) @(posedge gated_clk); #1;

        check_bit("TC4a: Slave xong -> SPI_BUSY=0",   SPI_BUSY,              1'b0);
        check_int("TC4a: Slave rx_count = 1",         rx_count,              1);
        check_32 ("TC4a: Slave RX = 0x3C96",          rx_mem[0],             32'h0000_3C96);
        check_32 ("TC4a: Master RX (MISO) = 0xA55A",  {16'd0, ext_rx_word0}, 32'h0000_A55A);
        // Xác nhận cơ chế nạp dự phòng tx_loaded không làm mất từ thứ 2 (0x1234)
        check_int("TC4a: tx_loaded bao toan word 2",  tx_count,              1);

        // TC4b: Slave Mode 3 (CPOL=1, CPHA=1), Burst 2 words dùng tiếp word 0x1234 + 0x5678
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        CPOL = 1'b1; CPHA = 1'b1; SCLK_in = 1'b1; MOSI_in = 1'b0;
        push_tx_word(32'h0000_5678);                  // TX queue hiện có: [0x1234, 0x5678]
        repeat (12) @(posedge gated_clk); #1;         // Để bộ lọc SCLK_in ổn định ở mức 1
        SPI_EN = 1'b1;
        repeat (2) @(posedge gated_clk); #1;

        CS_in = 1'b0;
        repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
        ext_master_xfer16_mode3(16'hCAFE, ext_rx_word0);
        ext_master_xfer16_mode3(16'hBABE, ext_rx_word1);
        CS_in = 1'b1;
        repeat (12) @(posedge gated_clk); #1;

        check_bit("TC4b: Slave Burst xong -> BUSY=0", SPI_BUSY,              1'b0);
        check_int("TC4b: Slave rx_count = 3 (tong)",  rx_count,              3);
        check_32 ("TC4b: Slave RX Burst word 0",      rx_mem[1],             32'h0000_CAFE);
        check_32 ("TC4b: Slave RX Burst word 1",      rx_mem[2],             32'h0000_BABE);
        check_32 ("TC4b: Master RX word 0 = 0x1234",  {16'd0, ext_rx_word0}, 32'h0000_1234);
        check_32 ("TC4b: Master RX word 1 = 0x5678",  {16'd0, ext_rx_word1}, 32'h0000_5678);
        check_int("TC4b: TX queue da rut het (0)",    tx_count,              0);

        //======================================================================
        // TC5: Hủy khung Slave đột ngột giữa chừng & Khóa hoạt động khi SPI_EN=0
        //======================================================================
        $display("\n--- TC5: Huy khung Slave giua chung & Khoa khi SPI_EN=0 ---");
        // TC5a: Hủy khung Slave sau 5 bit (nhả CS_in sớm) -> không đẩy rác vào RX
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        ROLE = 1'b0; CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd15;
        CS_in = 1'b1; SCLK_in = 1'b0; MOSI_in = 1'b1;
        push_tx_word(32'h0000_AAAA);
        repeat (12) @(posedge gated_clk); #1;
        SPI_EN = 1'b1;
        repeat (2) @(posedge gated_clk); #1;

        CS_in = 1'b0;
        repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
        repeat (5) begin
            SCLK_in = 1'b1;
            repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
            SCLK_in = 1'b0;
            repeat (SLAVE_SCLK_HALF) @(posedge gated_clk); #1;
        end
        CS_in = 1'b1;                                 // Nhả CS_in giữa khung 16-bit
        repeat (12) @(posedge gated_clk); #1;
        check_bit("TC5a: Huy khung -> SPI_BUSY=0",    SPI_BUSY, 1'b0);
        check_int("TC5a: Huy khung -> rx_count=0",    rx_count, 0);

        // TC5b: Khóa cứng Master khi SPI_EN = 0 dù TX queue có dữ liệu
        SPI_EN = 1'b0; @(posedge gated_clk); #1;
        clear_tb_queues_and_mon();
        ROLE = 1'b1; CPOL = 1'b0; CPHA = 1'b0; DATA_LEN = 5'd15;
        push_tx_word(32'h0000_BEEF);
        repeat (15) @(posedge gated_clk); #1;
        check_bit("TC5b: SPI_EN=0 -> SPI_BUSY=0",     SPI_BUSY, 1'b0);
        check_4  ("TC5b: SPI_EN=0 -> CS_out=4'b1111", CS_out,   `CS_OUT_IDLE);
        check_bit("TC5b: SPI_EN=0 -> MOSI_out=0",     MOSI_out, 1'b0);
        check_int("TC5b: SPI_EN=0 -> khong pop TX",   tx_count, 1);

        //======================================================================
        // Tổng kết kết quả mô phỏng
        //======================================================================
        @(posedge gated_clk);
        $display("\n======================================================================");
        $display("                            To me, my SPI_Core                          ");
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