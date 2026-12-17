//==============================================================================
// File        : tb_top.sv
// Location    : Code/tb/
// Project     : APB-SPI Hardware IP
// Description : Top-level SystemVerilog verification environment integrating
//               APB_SPI_top (DUT), 3 BFMs (APB Master, Ext SPI Slave/Master),
//               bound SVA checkers (apb_spi_sva), Functional Coverage collector
//               (apb_spi_cov)
// Version     : 06/12/26
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_top;
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Clock hệ thống PCLK = 50 MHz (T = 20 ns) & Reset PRESETn
    //--------------------------------------------------------------------------
    logic PCLK;
    logic PRESETn;
    logic spi_irq;

    initial begin
        PCLK = 1'b0;
        forever #CLK_HALF_PERIOD PCLK = ~PCLK;
    end

    //--------------------------------------------------------------------------
    // 2. Khởi tạo 3 BFM AMBA 3 APB, External SPI Slave & Master
    //--------------------------------------------------------------------------
    apb_master_bfm     apb_if    (.PCLK(PCLK), .PRESETn(PRESETn));
    spi_ext_slave_bfm  spi_s_bfm (.PCLK(PCLK), .PRESETn(PRESETn));
    spi_ext_master_bfm spi_m_bfm (.PCLK(PCLK), .PRESETn(PRESETn));

    //--------------------------------------------------------------------------
    // 3. Khởi tạo DUT: APB_SPI_top
    //--------------------------------------------------------------------------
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

        // Bus SPI Master <-> External SPI Slave BFM
        .SCLK_out (spi_s_bfm.SCLK_out),
        .CS_out   (spi_s_bfm.CS_out),
        .MOSI_out (spi_s_bfm.MOSI_out),
        .MISO_in  (spi_s_bfm.MISO_in),

        // Bus SPI Slave <-> External SPI Master BFM
        .SCLK_in  (spi_m_bfm.SCLK_in),
        .CS_in    (spi_m_bfm.CS_in),
        .MOSI_in  (spi_m_bfm.MOSI_in),
        .MISO_out (spi_m_bfm.MISO_out)
    );

    //--------------------------------------------------------------------------
    // 4. Binding 18 SVA Checkers vào DUT
    //--------------------------------------------------------------------------
    bind APB_SPI_top apb_spi_sva u_sva (
        // Clock & Reset
        .PCLK            (PCLK),
        .PRESETn         (PRESETn),
        .rstn_sync       (w_rstn_sync),
        .gated_clk       (w_gated_clk),

        // AMBA 3 APB
        .PSEL            (PSEL),
        .PENABLE         (PENABLE),
        .PWRITE          (PWRITE),
        .PADDR           (PADDR),
        .PWDATA          (PWDATA),
        .PRDATA          (PRDATA),
        .PREADY          (PREADY),
        .PSLVERR         (PSLVERR),

        // clk_gating & register_bank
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

        // TX_fifo & RX_fifo
        .tx_full         (u_apb_interface.w_tx_full),
        .tx_empty        (w_tx_empty),
        .tx_pop          (w_tx_pop),
        .rx_full         (u_apb_interface.w_rx_full),
        .rx_empty        (u_apb_interface.w_rx_empty),
        .rx_push         (w_rx_push),

        // SPI_Core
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
    // 5. Khởi tạo Functional Coverage
    //--------------------------------------------------------------------------
    apb_spi_cov u_cov (
        .PCLK            (PCLK),
        .PRESETn         (PRESETn),
        .rstn_sync       (u_dut.w_rstn_sync),
        .gated_clk       (u_dut.w_gated_clk),

        .PSEL            (apb_if.PSEL),
        .PENABLE         (apb_if.PENABLE),
        .PWRITE          (apb_if.PWRITE),
        .PADDR           (apb_if.PADDR),
        .PWDATA          (apb_if.PWDATA),
        .PSLVERR         (apb_if.PSLVERR),

        .SPI_EN          (u_dut.w_spi_en),
        .ROLE            (u_dut.w_role),
        .CPOL            (u_dut.w_cpol),
        .CPHA            (u_dut.w_cpha),
        .DATA_LEN        (u_dut.w_data_len),
        .CS_SEL          (u_dut.w_cs_sel),
        .DIVISOR         (u_dut.w_divisor),
        .tx_int_en_reg   (u_dut.u_apb_interface.u_register_bank.tx_int_en_reg),
        .rx_int_en_reg   (u_dut.u_apb_interface.u_register_bank.rx_int_en_reg),
        .rx_overrun_reg  (u_dut.u_apb_interface.u_register_bank.rx_overrun_reg),
        .spi_irq         (spi_irq),

        .tx_full         (u_dut.u_apb_interface.w_tx_full),
        .tx_empty        (u_dut.w_tx_empty),
        .tx_wr_en        (u_dut.u_apb_interface.w_tx_push),
        .tx_pop          (u_dut.w_tx_pop),
        .tx_wr_ptr       (u_dut.u_apb_interface.u_tx_fifo.wr_ptr),
        .rx_full         (u_dut.u_apb_interface.w_rx_full),
        .rx_empty        (u_dut.u_apb_interface.w_rx_empty),
        .rx_push         (u_dut.w_rx_push),
        .rx_rd_en        (u_dut.u_apb_interface.w_rx_pop),
        .rx_wr_ptr       (u_dut.u_apb_interface.u_rx_fifo.wr_ptr),

        .m_gap_cnt       (u_dut.u_spi_core.u_spi_fsm.u_master_fsm.m_gap_cnt)
    );

    //--------------------------------------------------------------------------
    // 6. Các Task dùng chung cho cả 6 file Big Item
    //--------------------------------------------------------------------------
    task automatic wait_pclk_cycles(input int n);
        if (n > 0) begin
            repeat (n) @(posedge PCLK);
            #1;
        end
    endtask

    // Reset toàn hệ thống và dọn sạch 3 BFM
    task automatic apply_system_reset (
        input int hold_cycles       = 3,
        input int release_offset_ns = 3,
        input int post_cycles       = 4
    );
        PRESETn = 1'b0;
        apb_if.reset_bus();
        spi_s_bfm.reset_bfm(1'b1);
        spi_m_bfm.reset_bus(1'b0);

        repeat (hold_cycles) @(posedge PCLK);
        #(release_offset_ns);
        PRESETn = 1'b1;

        repeat (post_cycles) @(posedge PCLK);
        #1;
    endtask

    // Ghi nhanh thanh ghi SPI_CTRL & SPI_BAUD qua APB Master BFM
    task automatic cfg_dut_ctrl (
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
        apb_if.write_ok(
            ADDR32_SPI_CTRL,
            build_ctrl(f_data_len, f_tx_int, f_rx_int, f_clk_gate,
                       f_cpha, f_cpol, f_role, f_cs_sel, f_spi_en)
        );
    endtask

    task automatic cfg_dut_baud(input logic [15:0] div_val);
        apb_if.write_ok(ADDR32_SPI_BAUD, {16'd0, div_val});
    endtask

    // Chờ Master DUT hoàn tất hoàn toàn giao dịch (SPI_BUSY=0 & CS_out=4'b1111)
    task automatic wait_master_idle (
        input  int max_cycles = DEFAULT_TIMEOUT_CYC,
        output bit timed_out
    );
        int cyc;
        timed_out = 1'b0;
        cyc       = 0;
        repeat (2) @(posedge PCLK); #1;
        while (((u_dut.w_spi_busy !== 1'b0) || (u_dut.CS_out !== `CS_OUT_IDLE)) &&
               (cyc < max_cycles)) begin
            @(posedge PCLK); #1;
            cyc++;
        end
        if ((u_dut.w_spi_busy !== 1'b0) || (u_dut.CS_out !== `CS_OUT_IDLE)) begin
            timed_out = 1'b1;
            log_fail($sformatf("TIMEOUT cho Master IDLE (BUSY=%b, CS_out=4'b%04b)",
                               u_dut.w_spi_busy, u_dut.CS_out));
        end
    endtask

    // Chờ Slave DUT trở về trạng thái rảnh (SPI_BUSY = 0)
    task automatic wait_slave_idle (
        input  int max_cycles = DEFAULT_TIMEOUT_CYC,
        output bit timed_out
    );
        int cyc;
        timed_out = 1'b0;
        cyc       = 0;
        while ((u_dut.w_spi_busy !== 1'b0) && (cyc < max_cycles)) begin
            @(posedge PCLK); #1;
            cyc++;
        end
        if (u_dut.w_spi_busy !== 1'b0) begin
            timed_out = 1'b1;
            log_fail("TIMEOUT cho Slave IDLE (SPI_BUSY != 0)");
        end
    endtask

    //--------------------------------------------------------------------------
    // 7. Nạp 6 file Big Item Testcases
    //--------------------------------------------------------------------------
    `include "tc_bi01_reset_clk.sv"
    `include "tc_bi02_apb_reg.sv"
    `include "tc_bi03_fifo_irq.sv"
    `include "tc_bi04_spi_master.sv"
    `include "tc_bi05_spi_slave.sv"
    `include "tc_bi06_sys_stress.sv"


    //--------------------------------------------------------------------------
    // 8. Điều phối chạy test theo tham số +TEST=BI01..BI06|ALL
    //--------------------------------------------------------------------------
    initial begin
        string test_name;
        string test_upper;
        int    verb_arg;

        reset_test_counters();
        PRESETn = 1'b0;

        if (!$value$plusargs("TEST=%s", test_name)) begin
            test_name = "ALL";
        end
        if ($value$plusargs("VERBOSE=%d", verb_arg)) begin
            g_verbose = (verb_arg != 0);
        end
        test_upper = test_name.toupper();

        log_banner($sformatf("BAT DAU SYSTEM-LEVEL VERIFICATION — TEST = %s", test_upper));

        case (test_upper)
            "BI01": begin
                run_bi01();
            end
            "BI02": begin
                apply_system_reset();
                run_bi02();
            end
            "BI03": begin
                apply_system_reset();
                run_bi03();
            end
            "BI04": begin
                apply_system_reset();
                run_bi04();
            end
            "BI05": begin
                apply_system_reset();
                run_bi05();
            end
            "BI06": begin
                apply_system_reset();
                run_bi06();
            end
            "ALL": begin
                run_bi01();
                apply_system_reset();
                run_bi02();
                apply_system_reset();
                run_bi03();
                apply_system_reset();
                run_bi04();
                apply_system_reset();
                run_bi05();
                apply_system_reset();
                run_bi06();
            end
            default: begin
                log_fail($sformatf("Khong nhan dien duoc tham so +TEST=%s (hop le: BI01..BI06, ALL)",
                                   test_name));
            end
        endcase

        @(posedge PCLK);
        u_cov.print_cov_summary();
        print_final_summary(test_upper);

        if ($test$plusargs("GUI")) begin
            $stop;
        end else begin
            $finish;
        end
    end

endmodule : tb_top