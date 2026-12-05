//==============================================================================
// File        : tb_defs.svh
// Location    : Code/tb/env/
// Project     : APB-SPI Hardware IP
// Description : Shared verification package (tb_pkg) providing timing/address
//               constants, 9-point DATA_LEN sweep table, coverage event enums,
//               helper functions, and global PASS/FAIL/SVA checking utilities
// Version     : 04/12/26
//==============================================================================

`ifndef TB_DEFS_SVH
`define TB_DEFS_SVH

`include "apb_spi_defs.vh"

package tb_pkg;

    //--------------------------------------------------------------------------
    // 1. Tham số thời gian, xung nhịp và ngưỡng giới hạn mô phỏng
    //--------------------------------------------------------------------------
    localparam int          CLK_HALF_PERIOD     = 10;       // PCLK = 50 MHz (T = 20 ns)
    localparam int          CLK_PERIOD          = 20;
    localparam int          SLAVE_SCLK_HALF_DEF = 12;       // Nửa chu kỳ SCLK_in mặc định (~2.08 MHz)
    localparam int          DEFAULT_TIMEOUT_CYC = 5000;
    localparam int          GAP_SAT_CYCLES      = 65600;    // Vượt 65.536 chu kỳ để bão hòa m_gap_cnt

    //--------------------------------------------------------------------------
    // 2. Địa chỉ 32-bit, giá trị Reset mặc định đồng bộ với RTL
    //--------------------------------------------------------------------------
    localparam logic [31:0] ADDR32_SPI_CTRL     = {24'd0, `ADDR_SPI_CTRL};     // 0x00
    localparam logic [31:0] ADDR32_SPI_STATUS   = {24'd0, `ADDR_SPI_STATUS};   // 0x04
    localparam logic [31:0] ADDR32_SPI_BAUD     = {24'd0, `ADDR_SPI_BAUD};     // 0x08
    localparam logic [31:0] ADDR32_SPI_TXDATA   = {24'd0, `ADDR_SPI_TXDATA};   // 0x0C
    localparam logic [31:0] ADDR32_SPI_RXDATA   = {24'd0, `ADDR_SPI_RXDATA};   // 0x10

    localparam logic [31:0] RST_SPI_STATUS_VAL  = 32'h0000_0005;               // RX_EMPTY=1, TX_EMPTY=1
    localparam logic [31:0] RST_SPI_BAUD_VAL    = {16'd0, `RST_DIVISOR};       // 0x0000_0004
    localparam logic [31:0] W1C_RX_OVERRUN_MASK = (32'h1 << `STAT_RX_OVR_BIT); // 0x0000_0020

    //--------------------------------------------------------------------------
    // 3. Bảng 9 độ dài khung đại diện (mã hóa N-1) khớp 72 bin cx_role_mode_len
    //    Gồm: 1, 5, 8, 13, 16, 19, 24, 31, 32-bit
    //--------------------------------------------------------------------------
    localparam int NUM_DATA_LEN_BINS = 9;
    localparam logic [4:0] DATA_LEN_SWEEP [0:NUM_DATA_LEN_BINS-1] = '{
        5'd0,   // 1-bit
        5'd4,   // 5-bit  (bin 2..7)
        5'd7,   // 8-bit
        5'd12,  // 13-bit (bin 9..15)
        5'd15,  // 16-bit
        5'd18,  // 19-bit (bin 17..23)
        5'd23,  // 24-bit
        5'd30,  // 31-bit (bin 25..31)
        5'd31   // 32-bit
    };

    //--------------------------------------------------------------------------
    // 4. Kiểu liệt kê sự kiện gửi sang khối Functional Coverage (apb_spi_cov)
    //--------------------------------------------------------------------------
    typedef enum logic [2:0] {
        COV_RST_POR_IDLE   = 3'd0,
        COV_RST_MID_MASTER = 3'd1,
        COV_RST_MID_SLAVE  = 3'd2,
        COV_RST_MID_APB    = 3'd3
    } cov_rst_ctx_e;

    typedef enum logic [2:0] {
        COV_ICG_IDLE_OFF     = 3'd0,
        COV_ICG_OVERRIDE     = 3'd1,
        COV_ICG_SHUTDOWN_D1  = 3'd2,
        COV_ICG_WAKEUP_GATE0 = 3'd3
    } cov_icg_mode_e;

    typedef enum logic [2:0] {
        COV_MST_DYN_DIV_REDUCE = 3'd0,
        COV_MST_DIV_HIGHBIT    = 3'd1,
        COV_MST_BURST_C0       = 3'd2,
        COV_MST_BURST_C1       = 3'd3,
        COV_MST_GAP_SAT        = 3'd4
    } cov_mst_evt_e;

    typedef enum logic [3:0] {
        COV_SLV_GLITCH_CS_1C    = 4'd0,
        COV_SLV_GLITCH_CS_2C    = 4'd1,
        COV_SLV_GLITCH_SCLK_1C  = 4'd2,
        COV_SLV_GLITCH_SCLK_2C  = 4'd3,
        COV_SLV_GLITCH_MOSI_1C  = 4'd4,
        COV_SLV_GLITCH_MOSI_2C  = 4'd5,
        COV_SLV_BURST_TXLOAD_C0 = 4'd6,
        COV_SLV_BURST_TXLOAD_C1 = 4'd7,
        COV_SLV_TCSH0_CPHA0     = 4'd8,
        COV_SLV_TCSH0_CPHA1     = 4'd9,
        COV_SLV_PREMATURE_CS    = 4'd10,
        COV_SLV_TX_EMPTY_XFER   = 4'd11
    } cov_slave_evt_e;

    typedef enum logic [2:0] {
        COV_SYS_STREAM_M = 3'd0,
        COV_SYS_STREAM_S = 3'd1,
        COV_SYS_ROLE_M2S = 3'd2,
        COV_SYS_ROLE_S2M = 3'd3,
        COV_SYS_ABORT_M  = 3'd4,
        COV_SYS_ABORT_S  = 3'd5
    } cov_sys_evt_e;

    //--------------------------------------------------------------------------
    // 5. Biến đếm thống kê toàn cục (chia sẻ giữa Test Cases, BFM và SVA)
    //--------------------------------------------------------------------------
    int g_pass_cnt     = 0;
    int g_fail_cnt     = 0;
    int g_sva_fail_cnt = 0;
    bit g_verbose      = 1'b1;      // 1 = in mọi dòng PASS; 0 = chỉ in FAIL & Section

    //--------------------------------------------------------------------------
    // 6. Các hàm cấu hình thanh ghi và xử lý dữ liệu theo DATA_LEN
    //--------------------------------------------------------------------------
    // Ghép giá trị 32-bit ghi vào thanh ghi SPI_CTRL (Offset 0x00)
    function automatic logic [31:0] build_ctrl (
        input logic [4:0] f_data_len,
        input logic       f_tx_int,
        input logic       f_rx_int,
        input logic       f_clk_gate,
        input logic       f_cpha,
        input logic       f_cpol,
        input logic       f_role,
        input logic [1:0] f_cs_sel,
        input logic       f_spi_en
    );
        return {18'd0,
                f_data_len,
                f_tx_int,
                f_rx_int,
                f_clk_gate,
                f_cpha,
                f_cpol,
                f_role,
                f_cs_sel,
                f_spi_en};
    endfunction

    // Giữ (data_len + 1) bit thấp, xóa sạch các bit cao về 0
    function automatic logic [31:0] mask_by_len (
        input logic [31:0] raw_data,
        input logic [4:0]  data_len
    );
        logic [31:0] bit_mask;
        bit_mask = 32'hFFFF_FFFF >> (5'd31 - data_len);
        return (raw_data & bit_mask);
    endfunction

    // Tra cứu mẫu CS_out 1-cold kỳ vọng theo kênh CS_SEL[1:0]
    function automatic logic [3:0] expected_cs_out (
        input logic [1:0] cs_sel
    );
        case (cs_sel)
            2'b00:   return `CS_OUT_SLAVE0;
            2'b01:   return `CS_OUT_SLAVE1;
            2'b10:   return `CS_OUT_SLAVE2;
            2'b11:   return `CS_OUT_SLAVE3;
            default: return `CS_OUT_IDLE;
        endcase
    endfunction

    //--------------------------------------------------------------------------
    // 7. Các tác vụ ghi Log & Self-Checking
    //--------------------------------------------------------------------------
    task automatic reset_test_counters();
        g_pass_cnt     = 0;
        g_fail_cnt     = 0;
        g_sva_fail_cnt = 0;
    endtask

    task automatic log_banner(input string title);
        $display("\n======================================================================");
        $display("  %s", title);
        $display("======================================================================");
    endtask

    task automatic log_section(input string title);
        $display("\n--- %s (t=%0t ns) ---", title, $time);
    endtask

    task automatic log_info(input string msg);
        $display("[INFO] %s (t=%0t ns)", msg, $time);
    endtask

    task automatic log_fail(input string msg);
        g_fail_cnt++;
        $display("[FAIL] %s (t=%0t ns)", msg, $time);
    endtask

    // Được gọi trực tiếp từ nhánh else của các SVA checker trong apb_spi_sva.sv
    task automatic report_sva_error(input string sva_name, input string detail);
        g_sva_fail_cnt++;
        $display("[SVA_FAIL] %s | %s (t=%0t ns)", sva_name, detail, $time);
    endtask

    task automatic check_eq32 (
        input string       name,
        input logic [31:0] actual,
        input logic [31:0] expected
    );
        if (actual === expected) begin
            g_pass_cnt++;
            if (g_verbose)
                $display("[PASS] %s | actual = 0x%08h", name, actual);
        end else begin
            g_fail_cnt++;
            $display("[FAIL] %s | actual = 0x%08h, expected = 0x%08h (t=%0t ns)",
                     name, actual, expected, $time);
        end
    endtask

    task automatic check_eq16 (
        input string       name,
        input logic [15:0] actual,
        input logic [15:0] expected
    );
        if (actual === expected) begin
            g_pass_cnt++;
            if (g_verbose)
                $display("[PASS] %s | actual = 0x%04h", name, actual);
        end else begin
            g_fail_cnt++;
            $display("[FAIL] %s | actual = 0x%04h, expected = 0x%04h (t=%0t ns)",
                     name, actual, expected, $time);
        end
    endtask

    task automatic check_eq4 (
        input string      name,
        input logic [3:0] actual,
        input logic [3:0] expected
    );
        if (actual === expected) begin
            g_pass_cnt++;
            if (g_verbose)
                $display("[PASS] %s | actual = 4'b%04b", name, actual);
        end else begin
            g_fail_cnt++;
            $display("[FAIL] %s | actual = 4'b%04b, expected = 4'b%04b (t=%0t ns)",
                     name, actual, expected, $time);
        end
    endtask

    task automatic check_bit (
        input string name,
        input logic  actual,
        input logic  expected
    );
        if (actual === expected) begin
            g_pass_cnt++;
            if (g_verbose)
                $display("[PASS] %s | actual = %b", name, actual);
        end else begin
            g_fail_cnt++;
            $display("[FAIL] %s | actual = %b, expected = %b (t=%0t ns)",
                     name, actual, expected, $time);
        end
    endtask

    task automatic check_int (
        input string name,
        input int    actual,
        input int    expected
    );
        if (actual === expected) begin
            g_pass_cnt++;
            if (g_verbose)
                $display("[PASS] %s | actual = %0d", name, actual);
        end else begin
            g_fail_cnt++;
            $display("[FAIL] %s | actual = %0d, expected = %0d (t=%0t ns)",
                     name, actual, expected, $time);
        end
    endtask

    task automatic check_cond (
        input string name,
        input bit    cond,
        input string detail = ""
    );
        if (cond === 1'b1) begin
            g_pass_cnt++;
            if (g_verbose) begin
                if (detail != "")
                    $display("[PASS] %s | %s", name, detail);
                else
                    $display("[PASS] %s", name);
            end
        end else begin
            g_fail_cnt++;
            if (detail != "")
                $display("[FAIL] %s | %s (t=%0t ns)", name, detail, $time);
            else
                $display("[FAIL] %s (t=%0t ns)", name, $time);
        end
    endtask

    task automatic print_final_summary(input string test_name);
        $display("\n======================================================================");
        $display("  KET QUA KIEM THU HE THONG : %s", test_name);
        $display("    TONG SO PASS            : %0d", g_pass_cnt);
        $display("    TONG SO FAIL (DIRECTED) : %0d", g_fail_cnt);
        $display("    TONG SO FAIL (SVA)      : %0d", g_sva_fail_cnt);
        if ((g_fail_cnt == 0) && (g_sva_fail_cnt == 0)) begin
            $display("    TRANG THAI              : >>> ALL TESTS PASSED <<<");
        end else begin
            $display("    TRANG THAI              : >>> TEST FAILED <<<");
        end
        $display("======================================================================\n");
    endtask

endpackage : tb_pkg

`endif // TB_DEFS_SVH