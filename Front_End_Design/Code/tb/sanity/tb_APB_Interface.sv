//==============================================================================
// File        : tb_APB_Interface.sv
// Location    : Code/tb/sanity/
// Project     : APB-SPI Hardware IP
// Description : Direc test self-checking sanity testbench for APB_Interface
//               (APB_decoder, register_bank, TX_fifo, RX_fifo)
// Version     : 27/11/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_APB_Interface;
    localparam CLK_HALF_PERIOD = 10;

    reg                        PCLK;
    reg                        rstn_sync;

    reg                        PSEL;
    reg                        PENABLE;
    reg                        PWRITE;
    reg  [31:0]                PADDR;
    reg  [31:0]                PWDATA;
    wire [31:0]                PRDATA;
    wire                       PREADY;
    wire                       PSLVERR;
    wire                       spi_irq;

    wire                       CLK_GATE_EN;
    wire                       SPI_EN;
    wire                       CPOL;
    wire                       CPHA;
    wire [4:0]                 DATA_LEN;
    wire                       ROLE;
    wire [15:0]                DIVISOR;
    wire [1:0]                 CS_SEL;

    reg                        SPI_BUSY;
    wire [`FIFO_DATA_WIDTH-1:0] tx_data;
    wire                       tx_empty;
    reg                        tx_pop;
    reg  [`FIFO_DATA_WIDTH-1:0] rx_data;
    reg                        rx_push;

    // Biến phụ
    integer     pass_cnt;
    integer     fail_cnt;
    integer     i;
    reg [31:0]  rdata_buf;
    reg [31:0]  popped_buf;
    reg         slverr_buf;

    //--------------------------------------------------------------------------
    // DUT Instance
    //--------------------------------------------------------------------------
    APB_Interface dut (
        .PCLK        (PCLK),
        .rstn_sync   (rstn_sync),
        .PSEL        (PSEL),
        .PENABLE     (PENABLE),
        .PWRITE      (PWRITE),
        .PADDR       (PADDR),
        .PWDATA      (PWDATA),
        .PRDATA      (PRDATA),
        .PREADY      (PREADY),
        .PSLVERR     (PSLVERR),
        .spi_irq     (spi_irq),
        .CLK_GATE_EN (CLK_GATE_EN),
        .SPI_EN      (SPI_EN),
        .CPOL        (CPOL),
        .CPHA        (CPHA),
        .DATA_LEN    (DATA_LEN),
        .ROLE        (ROLE),
        .DIVISOR     (DIVISOR),
        .CS_SEL      (CS_SEL),
        .SPI_BUSY    (SPI_BUSY),
        .tx_data     (tx_data),
        .tx_empty    (tx_empty),
        .tx_pop      (tx_pop),
        .rx_data     (rx_data),
        .rx_push     (rx_push)
    );

    //--------------------------------------------------------------------------
    // Tạo clock PCLK = 50 MHz
    //--------------------------------------------------------------------------
    initial begin
        PCLK = 1'b0;
        forever #CLK_HALF_PERIOD PCLK = ~PCLK;
    end

    //--------------------------------------------------------------------------
    // Self-Checking Tasks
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
                $display("[FAIL] %0s | actual = 0x%08h, expected = 0x%08h", test_name, actual, expected);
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
                $display("[FAIL] %0s | actual = %b, expected = %b",test_name, actual, expected);
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Tasks ghi đọc từ APB Master (SETUP -> ACCESS -> IDLE)
    //--------------------------------------------------------------------------
    task apb_write;
        input  [31:0] addr;
        input  [31:0] wdata;
        output        slverr_out;
        begin
            // Pha SETUP
            @(posedge PCLK);
            #1;
            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b1;
            PADDR   = addr;
            PWDATA  = wdata;

            // Pha ACCESS
            @(posedge PCLK);
            #1;
            PENABLE = 1'b1;
            #1;
            slverr_out = PSLVERR;
            if (PREADY !== 1'b1) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] APB Write PREADY != 1 tai addr=0x%02h", addr[7:0]);
            end

            // Kết thúc ACCESS -> về IDLE
            @(posedge PCLK);
            #1;
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
        end
    endtask

    task apb_read;
        input  [31:0] addr;
        output [31:0] rdata_out;
        output        slverr_out;
        begin
            // Pha SETUP
            @(posedge PCLK);
            #1;
            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = addr;

            // Pha ACCESS
            @(posedge PCLK);
            #1;
            PENABLE = 1'b1;
            #1;
            rdata_out  = PRDATA;
            slverr_out = PSLVERR;
            if (PREADY !== 1'b1) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] APB Read PREADY != 1 tai addr=0x%02h", addr[7:0]);
            end

            // Kết thúc ACCESS -> về IDLE
            @(posedge PCLK);
            #1;
            PSEL    = 1'b0;
            PENABLE = 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Tasks SPI_Core rút TX_fifo và đẩy RX_fifo
    //--------------------------------------------------------------------------
    task spi_pop_tx;
        output [31:0] data_out;
        begin
            @(posedge PCLK);
            #1;
            data_out = tx_data;
            tx_pop   = 1'b1;
            @(posedge PCLK);
            #1;
            tx_pop   = 1'b0;
        end
    endtask

    task spi_push_rx;
        input [31:0] data_in;
        begin
            @(posedge PCLK);
            #1;
            rx_data = data_in;
            rx_push = 1'b1;
            @(posedge PCLK);
            #1;
            rx_push = 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Test Scenario
    //--------------------------------------------------------------------------
    initial begin
        // Khởi tạo
        pass_cnt  = 0;
        fail_cnt  = 0;
        rstn_sync = 1'b0;
        PSEL      = 1'b0;
        PENABLE   = 1'b0;
        PWRITE    = 1'b0;
        PADDR     = 32'h0000_0000;
        PWDATA    = 32'h0000_0000;
        SPI_BUSY  = 1'b0;
        tx_pop    = 1'b0;
        rx_data   = 32'h0000_0000;
        rx_push   = 1'b0;

        $display("======================================================================");
        $display("                         Let's get started                            ");
        $display("======================================================================");

        repeat (2) @(posedge PCLK);
        #1;
        rstn_sync = 1'b1;
        repeat (2) @(posedge PCLK);
        #1;

        //======================================================================
        // TC1: Kiểm tra trạng thái mặc định sau Reset
        //======================================================================
        $display("\n--- TC1: Kiem tra gia tri mac dinh sau Reset ---");
        check_bit("TC1: PREADY = 1",                   PREADY,      1'b1);
        check_bit("TC1: CLK_GATE_EN = 1",              CLK_GATE_EN, 1'b1);
        check_bit("TC1: SPI_EN = 0",                   SPI_EN,      1'b0);
        check_bit("TC1: ROLE = 1 (Master)",            ROLE,        1'b1);
        check_bit("TC1: tx_empty = 1",                 tx_empty,    1'b1);
        check_bit("TC1: spi_irq = 0",                  spi_irq,     1'b0);
        check_32 ("TC1: tx_data = 0 khi rong",         tx_data,     32'h0000_0000);
        check_32 ("TC1: DATA_LEN = 5'h0F (16-bit)",    {27'd0, DATA_LEN}, 32'h0000_000F);
        check_32 ("TC1: DIVISOR = 16'h0004",           {16'd0, DIVISOR},  32'h0000_0004);

        apb_read({24'd0, `ADDR_SPI_CTRL},   rdata_buf, slverr_buf);
        check_bit("TC1: Read SPI_CTRL PSLVERR=0",      slverr_buf,  1'b0);
        check_32 ("TC1: Read SPI_CTRL = 0x00001E48",   rdata_buf,   `RST_SPI_CTRL_VAL);

        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC1: Read SPI_STATUS PSLVERR=0",    slverr_buf,  1'b0);
        check_32 ("TC1: Read SPI_STATUS = 0x00000005", rdata_buf,   32'h0000_0005);

        apb_read({24'd0, `ADDR_SPI_BAUD},   rdata_buf, slverr_buf);
        check_bit("TC1: Read SPI_BAUD PSLVERR=0",      slverr_buf,  1'b0);
        check_32 ("TC1: Read SPI_BAUD = 0x00000004",   rdata_buf,   32'h0000_0004);

        //======================================================================
        // TC2: Đọc/Ghi thanh ghi cấu hình
        //======================================================================
        $display("\n--- TC2: Doc/Ghi SPI_CTRL, SPI_BAUD ---");
        apb_write({24'd0, `ADDR_SPI_CTRL}, 32'hFFFF_FFFF, slverr_buf);
        check_bit("TC2: Write SPI_CTRL PSLVERR=0",     slverr_buf,  1'b0);

        apb_read ({24'd0, `ADDR_SPI_CTRL}, rdata_buf, slverr_buf);
        check_32 ("TC2: SPI_CTRL mask RESERVED[31:14]", rdata_buf,  32'h0000_3FFF);
        check_32 ("TC2: DATA_LEN = 5'h1F (32-bit)",    {27'd0, DATA_LEN}, 32'h0000_001F);
        check_32 ("TC2: CS_SEL = 2'b11",               {30'd0, CS_SEL},   32'h0000_0003);
        check_bit("TC2: CPOL = 1",                     CPOL,        1'b1);
        check_bit("TC2: CPHA = 1",                     CPHA,        1'b1);

        apb_write({24'd0, `ADDR_SPI_BAUD}, 32'hABCD_0010, slverr_buf);
        check_bit("TC2: Write SPI_BAUD PSLVERR=0",     slverr_buf,  1'b0);

        apb_read ({24'd0, `ADDR_SPI_BAUD}, rdata_buf, slverr_buf);
        check_32 ("TC2: SPI_BAUD mask RESERVED[31:16]", rdata_buf,  32'h0000_0010);
        check_32 ("TC2: DIVISOR output = 0x0010",      {16'd0, DIVISOR}, 32'h0000_0010);

        // Cấu hình lại SPI_CTRL chuẩn cho các TC tiếp theo:
        // SPI_EN=1, ROLE=1, CLK_GATE_EN=1, DATA_LEN=16-bit, tắt TX/RX IRQ -> 0x0000_1E49
        apb_write({24'd0, `ADDR_SPI_CTRL}, 32'h0000_1E49, slverr_buf);

        //======================================================================
        // TC3: Phát hiện lỗi giao dịch APB (PSLVERR) & Bảo vệ dữ liệu
        //======================================================================
        $display("\n--- TC3: Kiem tra bao loi PSLVERR (WO / RO / Invalid Addr) ---");
        // Đọc thanh ghi WO (SPI_TXDATA = 0x0C)
        apb_read ({24'd0, `ADDR_SPI_TXDATA}, rdata_buf, slverr_buf);
        check_bit("TC3: Read WO (0x0C) -> PSLVERR=1",  slverr_buf,  1'b1);
        check_32 ("TC3: Read WO (0x0C) -> PRDATA=0",   rdata_buf,   32'h0000_0000);

        // Ghi thanh ghi RO (SPI_RXDATA = 0x10)
        apb_write({24'd0, `ADDR_SPI_RXDATA}, 32'h1234_5678, slverr_buf);
        check_bit("TC3: Write RO (0x10) -> PSLVERR=1", slverr_buf,  1'b1);

        // Truy cập địa chỉ ngoài Register Map (0x14)
        apb_write(32'h0000_0014, 32'hDEAD_BEEF, slverr_buf);
        check_bit("TC3: Write Invalid (0x14) PSLVERR=1", slverr_buf, 1'b1);

        apb_read (32'h0000_0014, rdata_buf, slverr_buf);
        check_bit("TC3: Read Invalid (0x14) PSLVERR=1", slverr_buf, 1'b1);
        check_32 ("TC3: Read Invalid (0x14) PRDATA=0",  rdata_buf,  32'h0000_0000);

        //======================================================================
        // TC4: Kiểm tra TX_fifo 
        //======================================================================
        $display("\n--- TC4: Kiem tra TX_fifo  ---");
        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            apb_write({24'd0, `ADDR_SPI_TXDATA}, 32'hA000_0000 + i, slverr_buf);
            if (slverr_buf !== 1'b0) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC4: Push TX word %0d bi PSLVERR=1", i);
            end

            if (i == 0) begin
                check_bit("TC4: TX_fifo FWFT tx_empty=0", tx_empty, 1'b0);
                check_32 ("TC4: TX_fifo FWFT word 0",     tx_data,  32'hA000_0000);
            end
        end

        // Kiểm tra cờ TX_FULL = 1, TX_EMPTY = 0 trong SPI_STATUS
        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC4: TX_FULL = 1 sau 16 push",  rdata_buf[`STAT_TX_FULL_BIT],  1'b1);
        check_bit("TC4: TX_EMPTY = 0 sau 16 push", rdata_buf[`STAT_TX_EMPTY_BIT], 1'b0);

        // Thử ghi từ thứ 17 khi TX_fifo đầy
        apb_write({24'd0, `ADDR_SPI_TXDATA}, 32'hBAD0_0017, slverr_buf);
        check_bit("TC4: Push khi TX_FULL -> PSLVERR=0", slverr_buf, 1'b0);

        // Giả lập SPI_Core rút đủ 16 words và kiểm tra thứ tự FIFO
        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            spi_pop_tx(popped_buf);
            if (popped_buf !== (32'hA000_0000 + i)) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC4: Pop TX word %0d sai | actual=0x%08h, exp=0x%08h", i, popped_buf, 32'hA000_0000 + i);
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
        $display("[INFO] TC4: Da kiem tra xong 16 words pop tu TX_fifo");

        check_bit("TC4: tx_empty = 1 sau 16 pop", tx_empty, 1'b1);
        check_32 ("TC4: tx_data = 0 sau khi rong", tx_data, 32'h0000_0000);

        //======================================================================
        // TC5: Kiểm tra RX_fifo, lỗi tràn RX_OVERRUN & ưu tiên Hardware Set > W1C
        //======================================================================
        $display("\n--- TC5: Kiem tra RX_fifo, RX_OVERRUN & uu tien W1C ---");
        // Đẩy đủ 16 words từ phía SPI_Core vào RX_fifo
        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            spi_push_rx(32'hB000_0000 + i);
        end

        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: RX_FULL = 1 sau 16 push",    rdata_buf[`STAT_RX_FULL_BIT],  1'b1);
        check_bit("TC5: RX_EMPTY = 0 sau 16 push",   rdata_buf[`STAT_RX_EMPTY_BIT], 1'b0);
        check_bit("TC5: RX_OVERRUN = 0 chua tran",   rdata_buf[`STAT_RX_OVR_BIT],   1'b0);

        // Đẩy từ thứ 17 khi RX_fifo đầy -> bật RX_OVERRUN = 1 và kích hoạt spi_irq = 1
        spi_push_rx(32'hDEAD_0017);
        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: RX_OVERRUN = 1 khi tran",    rdata_buf[`STAT_RX_OVR_BIT], 1'b1);
        check_bit("TC5: spi_irq = 1 do RX_OVERRUN",  spi_irq,                     1'b1);

        // Ghi 0 vào bit 5 tại SPI_STATUS -> RX_OVERRUN phải giữ nguyên 1
        apb_write({24'd0, `ADDR_SPI_STATUS}, 32'h0000_0000, slverr_buf);
        apb_read ({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: Ghi 0 khong xoa RX_OVERRUN", rdata_buf[`STAT_RX_OVR_BIT], 1'b1);

        // Kiểm tra ưu tiên đồng thời: Hardware Set (rx_full & rx_push) + Software W1C
        // Thực hiện trên cùng 1 sườn lên PCLK kết thúc pha ACCESS
        @(posedge PCLK); 
        #1;
        PSEL    = 1'b1;
        PENABLE = 1'b0;
        PWRITE  = 1'b1;
        PADDR   = {24'd0, `ADDR_SPI_STATUS};
        PWDATA  = 32'h0000_0020; // Bit 5 = 1 (W1C)

        @(posedge PCLK); 
        #1;
        PENABLE = 1'b1;
        rx_data = 32'hDEAD_0018;
        rx_push = 1'b1;                         

        @(posedge PCLK); 
        #1;
        PSEL    = 1'b0;
        PENABLE = 1'b0;
        PWRITE  = 1'b0;
        rx_push = 1'b0;

        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: Hardware Set > Software W1C", rdata_buf[`STAT_RX_OVR_BIT], 1'b1);

        // Xóa cờ RX_OVERRUN hợp lệ bằng W1C 
        apb_write({24'd0, `ADDR_SPI_STATUS}, 32'h0000_0020, slverr_buf);
        apb_read ({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC5: Xoa W1C -> RX_OVERRUN = 0",   rdata_buf[`STAT_RX_OVR_BIT], 1'b0);
        check_bit("TC5: spi_irq = 0 sau khi xoa OVR", spi_irq,                     1'b0);

        // Đọc đủ 16 words từ RX_fifo qua SPI_RXDATA (xác nhận 16 words cũ bảo toàn)
        for (i = 0; i < `FIFO_DEPTH; i = i + 1) begin
            apb_read({24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
            if ((slverr_buf !== 1'b0) || (rdata_buf !== (32'hB000_0000 + i))) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] TC5: Read RX word %0d sai | actual=0x%08h, exp=0x%08h, err=%b",
                         i, rdata_buf, 32'hB000_0000 + i, slverr_buf);
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
        $display("[INFO] TC5: Da kiem tra xong 16 words doc tu RX_fifo");

        // Kiểm tra đọc khi RX_fifo rỗng -> trả về 0, PSLVERR = 0
        apb_read({24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_bit("TC5: Read khi RX_EMPTY PSLVERR=0", slverr_buf, 1'b0);
        check_32 ("TC5: Read khi RX_EMPTY PRDATA=0",  rdata_buf,  32'h0000_0000);

        //======================================================================
        // TC6: Kiểm tra ngắt TX/RX, Gate ngắt bởi SPI_EN và cờ SPI_BUSY
        //======================================================================
        $display("\n--- TC6: Kiem tra spi_irq (TX/RX + SPI_EN gate) & SPI_BUSY ---");
        // Bật TX_INT_EN=1, SPI_EN=1 (0x0000_1F49) khi TX_fifo đang rỗng -> spi_irq=1
        apb_write({24'd0, `ADDR_SPI_CTRL}, 32'h0000_1F49, slverr_buf);
        check_bit("TC6: TX_INT_EN=1, SPI_EN=1 -> IRQ=1", spi_irq, 1'b1);

        // Tắt SPI_EN=0 (0x0000_1F48) dù TX_INT_EN=1 -> spi_irq phải bị khóa về 0
        apb_write({24'd0, `ADDR_SPI_CTRL}, 32'h0000_1F48, slverr_buf);
        check_bit("TC6: SPI_EN=0 khoa spi_irq -> IRQ=0", spi_irq, 1'b0);

        // Đẩy 1 word vào RX_fifo, bật RX_INT_EN=1, TX_INT_EN=0, SPI_EN=1 (0x0000_1EC9)
        spi_push_rx(32'h55AA_55AA);
        apb_write({24'd0, `ADDR_SPI_CTRL}, 32'h0000_1EC9, slverr_buf);
        check_bit("TC6: RX_INT_EN=1, RX co data -> IRQ=1", spi_irq, 1'b1);

        // Đọc hết 1 word từ RX_fifo -> spi_irq tự động hạ về 0
        apb_read({24'd0, `ADDR_SPI_RXDATA}, rdata_buf, slverr_buf);
        check_32 ("TC6: Read 1 word RX = 0x55AA55AA", rdata_buf, 32'h55AA_55AA);
        check_bit("TC6: RX rong -> spi_irq ha ve 0",  spi_irq,   1'b0);

        // Kiểm tra cờ SPI_BUSY tại SPI_STATUS[4]
        @(posedge PCLK); #1;
        SPI_BUSY = 1'b1;
        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: SPI_BUSY=1 -> SPI_STATUS[4]=1", rdata_buf[`STAT_SPI_BUSY_BIT], 1'b1);

        @(posedge PCLK); #1;
        SPI_BUSY = 1'b0;
        apb_read({24'd0, `ADDR_SPI_STATUS}, rdata_buf, slverr_buf);
        check_bit("TC6: SPI_BUSY=0 -> SPI_STATUS[4]=0", rdata_buf[`STAT_SPI_BUSY_BIT], 1'b0);

        //======================================================================
        // Tổng kết
        //======================================================================
        @(posedge PCLK);
        $display("\n======================================================================");
        $display("                        To me, my APB_Interface                         ");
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