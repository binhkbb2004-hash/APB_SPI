//==============================================================================
// File        : apb_master_bfm.sv
// Location    : Code/tb/env/
// Project     : APB-SPI Hardware IP
// Description : AMBA 3 APB Master Bus Functional Model (SystemVerilog interface)
//               supporting single, back-to-back, cycle-aligned transfers,
//               phase-level control (SETUP/ACCESS), and status polling helpers
// Version     : 04/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

interface apb_master_bfm (
    input logic PCLK,
    input logic PRESETn
);
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Tín hiệu bus AMBA 3 APB kết nối trực tiếp tới DUT APB_SPI_top
    //--------------------------------------------------------------------------
    logic        PSEL;
    logic        PENABLE;
    logic        PWRITE;
    logic [31:0] PADDR;
    logic [31:0] PWDATA;

    logic [31:0] PRDATA;
    logic        PREADY;
    logic        PSLVERR;

    //--------------------------------------------------------------------------
    // 2. Trạng thái nội bộ BFM và bộ đếm thống kê giao dịch
    //--------------------------------------------------------------------------
    bit          in_b2b;                // 1 = đang nối tiếp back-to-back từ phiên trước
    logic        last_setup_slverr;     // Mẫu PSLVERR thu được tại pha SETUP gần nhất
    logic        last_access_slverr;    // Mẫu PSLVERR thu được tại pha ACCESS gần nhất
    logic [31:0] last_rdata;            // Dữ liệu đọc PRDATA thu được tại pha ACCESS gần nhất

    int          wr_cnt;
    int          rd_cnt;
    int          err_cnt;

    localparam int MAX_WAIT_CYCLES = 16;

    // Khởi tạo trạng thái ban đầu
    initial begin
        PSEL               = 1'b0;
        PENABLE            = 1'b0;
        PWRITE             = 1'b0;
        PADDR              = 32'h0000_0000;
        PWDATA             = 32'h0000_0000;
        in_b2b             = 1'b0;
        last_setup_slverr  = 1'b0;
        last_access_slverr = 1'b0;
        last_rdata         = 32'h0000_0000;
        wr_cnt             = 0;
        rd_cnt             = 0;
        err_cnt            = 0;
    end

    //--------------------------------------------------------------------------
    // 3. Task đưa bus về trạng thái nghỉ (IDLE) và điều khiển
    //--------------------------------------------------------------------------
    // Dùng sau reset bất đồng bộ hoặc sau khi ngắt fork giữa chừng (BI01-1.2)
    task automatic reset_bus();
        PSEL    = 1'b0;
        PENABLE = 1'b0;
        PWRITE  = 1'b0;
        PADDR   = 32'h0000_0000;
        PWDATA  = 32'h0000_0000;
        in_b2b  = 1'b0;
    endtask

    // Kết thúc chuỗi giao tiếp back-to-back nếu giao dịch cuối cùng để keep_b2b = 1
    task automatic end_b2b_to_idle();
        if (in_b2b) begin
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            in_b2b  = 1'b0;
        end
    endtask

    // Drive riêng pha SETUP (dùng cho BI01-1.2 reset giữa SETUP & BI02-1.2 kiểm tra PSLVERR)
    task automatic drive_setup (
        input logic [31:0] addr,
        input logic        is_write,
        input logic [31:0] wdata = 32'h0000_0000,
        input bit          no_lead_wait = 1'b0
    );
        if (!in_b2b && !no_lead_wait) begin
            @(posedge PCLK); #1;
        end
        PSEL    = 1'b1;
        PENABLE = 1'b0;
        PWRITE  = is_write;
        PADDR   = addr;
        PWDATA  = wdata;

        @(negedge PCLK);
        last_setup_slverr = PSLVERR;
    endtask

    // Hoàn tất pha ACCESS sau khi đã gọi drive_setup()
    task automatic drive_access (
        output logic [31:0] rdata,
        output logic        slverr,
        input  bit          keep_b2b = 1'b0
    );
        int wait_cyc;

        @(posedge PCLK); #1;
        PENABLE = 1'b1;

        // Lấy mẫu tại giữa pha ACCESS (negedge PCLK) tránh tranh chấp delta-cycle
        wait_cyc = 0;
        @(negedge PCLK);
        while ((PREADY !== 1'b1) && (wait_cyc < MAX_WAIT_CYCLES)) begin
            log_fail($sformatf("APB ACCESS PREADY != 1 (PWRITE=%b, PADDR=0x%08h, wait=%0d)",
                               PWRITE, PADDR, wait_cyc));
            wait_cyc++;
            @(posedge PCLK);
            @(negedge PCLK);
        end

        rdata              = PRDATA;
        slverr             = PSLVERR;
        last_rdata         = rdata;
        last_access_slverr = slverr;

        if (PWRITE) wr_cnt++;
        else        rd_cnt++;
        if (slverr === 1'b1) err_cnt++;

        // Chờ sườn lên PCLK kết thúc pha ACCESS (thời điểm DUT chốt ghi hoặc pop RX)
        @(posedge PCLK); #1;
        if (keep_b2b) begin
            in_b2b = 1'b1;
        end else begin
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            in_b2b  = 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // 4. Tác vụ giao dịch AMBA 3 APB chuẩn (Write / Read)
    //    - keep_b2b = 1    : giữ PSEL ở cuối ACCESS để phiên tiếp nối ngay SETUP
    //    - no_lead_wait = 1: bỏ qua sườn chờ đầu
    //--------------------------------------------------------------------------
    task automatic write (
        input  logic [31:0] addr,
        input  logic [31:0] wdata,
        output logic        slverr,
        input  bit          keep_b2b     = 1'b0,
        input  bit          no_lead_wait = 1'b0
    );
        logic [31:0] dummy_rdata;
        drive_setup(addr, 1'b1, wdata, no_lead_wait);
        drive_access(dummy_rdata, slverr, keep_b2b);
    endtask

    task automatic read (
        input  logic [31:0] addr,
        output logic [31:0] rdata,
        output logic        slverr,
        input  bit          keep_b2b     = 1'b0,
        input  bit          no_lead_wait = 1'b0
    );
        drive_setup(addr, 1'b0, 32'h0000_0000, no_lead_wait);
        drive_access(rdata, slverr, keep_b2b);
    endtask

    // Phiên bản ghi nhanh khi kịch bản không cần lưu biến slverr ngoài (mặc định tự báo FAIL nếu xuất hiện PSLVERR = 1)
    task automatic write_ok (
        input logic [31:0] addr,
        input logic [31:0] wdata,
        input bit          keep_b2b     = 1'b0,
        input bit          no_lead_wait = 1'b0
    );
        logic err;
        write(addr, wdata, err, keep_b2b, no_lead_wait);
        if (err !== 1'b0) begin
            log_fail($sformatf("APB write_ok gap PSLVERR=1 (addr=0x%08h, wdata=0x%08h)",
                               addr, wdata));
        end
    endtask

    // Phiên bản đọc nhanh (mặc định tự báo FAIL nếu bất ngờ xuất hiện PSLVERR = 1)
    task automatic read_ok (
        input  logic [31:0] addr,
        output logic [31:0] rdata,
        input  bit          keep_b2b     = 1'b0,
        input  bit          no_lead_wait = 1'b0
    );
        logic err;
        read(addr, rdata, err, keep_b2b, no_lead_wait);
        if (err !== 1'b0) begin
            log_fail($sformatf("APB read_ok gap PSLVERR=1 (addr=0x%08h)", addr));
        end
    endtask

    //--------------------------------------------------------------------------
    // 5. Task tự kiểm tra (Self-Checking Write / Read) & Polling trạng thái
    //--------------------------------------------------------------------------
    task automatic write_check (
        input string       name,
        input logic [31:0] addr,
        input logic [31:0] wdata,
        input logic        exp_slverr = 1'b0,
        input bit          keep_b2b   = 1'b0
    );
        logic err;
        write(addr, wdata, err, keep_b2b);
        check_bit({name, " [PSLVERR]"}, err, exp_slverr);
    endtask

    task automatic read_check (
        input string       name,
        input logic [31:0] addr,
        input logic [31:0] exp_rdata,
        input logic        exp_slverr = 1'b0,
        input bit          keep_b2b   = 1'b0
    );
        logic [31:0] rd;
        logic        err;
        read(addr, rd, err, keep_b2b);
        check_bit ({name, " [PSLVERR]"}, err, exp_slverr);
        check_eq32({name, " [PRDATA]"},  rd,  exp_rdata);
    endtask

    // Đọc nhanh thanh ghi SPI_STATUS (0x04)
    task automatic read_status (
        output logic [31:0] status_val
    );
        read_ok(ADDR32_SPI_STATUS, status_val);
    endtask

    // Chờ bit bất kỳ của SPI_STATUS đạt giá trị mong muốn qua bus APB
    task automatic poll_status_bit (
        input  int   bit_idx,
        input  logic exp_val,
        input  int   max_polls,
        output bit   timed_out
    );
        logic [31:0] st;
        int          cnt;

        timed_out = 1'b0;
        cnt       = 0;
        read_status(st);
        while ((st[bit_idx] !== exp_val) && (cnt < max_polls)) begin
            cnt++;
            read_status(st);
        end

        if (st[bit_idx] !== exp_val) begin
            timed_out = 1'b1;
            log_fail($sformatf("TIMEOUT poll SPI_STATUS[%0d] == %b sau %0d lan doc (actual=%b)",
                               bit_idx, exp_val, max_polls, st[bit_idx]));
        end
    endtask

    // Chờ SPI_BUSY (SPI_STATUS[4]) về 0
    task automatic poll_not_busy (
        input  int max_polls = 1000,
        output bit timed_out
    );
        poll_status_bit(`STAT_SPI_BUSY_BIT, 1'b0, max_polls, timed_out);
    endtask

endinterface : apb_master_bfm