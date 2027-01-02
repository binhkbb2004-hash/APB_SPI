//==============================================================================
// File        : tb_top_gls.sv
// Location    : Back_End_Design/gate_level_sim/tb/
// Project     : APB-SPI Hardware IP
// Description : Gate-Level Simulation (GLS) Top-Level Testbench for APB_SPI_top
//               Supports Zero-Delay GLS, Pre-Layout Synthesis SDF GLS, and
//               Post-Route Timing SDF GLS (SS 1.62V/125C & FF 1.98V/0C) across
//               all 6 directed verification suites (BI01 .. BI06).
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

// Lightweight no-op stub replacing RTL functional coverage hooks in tc_bi01..06
module apb_spi_cov_stub;
    import tb_pkg::*;

    task automatic sample_reset_ctx(input cov_rst_ctx_e ctx);   endtask
    task automatic sample_icg_mode(input cov_icg_mode_e mode);  endtask
    task automatic sample_master_evt(input cov_mst_evt_e evt);  endtask
    task automatic sample_slave_evt(input cov_slave_evt_e evt); endtask
    task automatic sample_sys_evt(input cov_sys_evt_e evt);     endtask
    task automatic print_cov_summary();                         endtask
endmodule : apb_spi_cov_stub

module tb_top;
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Clock he thong PCLK = 50 MHz (T = 20 ns) & Reset PRESETn
    //--------------------------------------------------------------------------
    logic PCLK;
    logic PRESETn;
    logic spi_irq;

    initial begin
        PCLK = 1'b0;
        forever #CLK_HALF_PERIOD PCLK = ~PCLK;
    end

    //--------------------------------------------------------------------------
    // 2. Khoi tao 3 BFM: AMBA 3 APB Master, External SPI Slave & Master
    //--------------------------------------------------------------------------
    apb_master_bfm     apb_if    (.PCLK(PCLK), .PRESETn(PRESETn));
    spi_ext_slave_bfm  spi_s_bfm (.PCLK(PCLK), .PRESETn(PRESETn));
    spi_ext_master_bfm spi_m_bfm (.PCLK(PCLK), .PRESETn(PRESETn));

    // Stub coverage giu nguyen cac loi goi u_cov.sample_* trong BI01..BI06
    apb_spi_cov_stub   u_cov ();

    //--------------------------------------------------------------------------
    // 3. Khoi tao DUT muc cong (Gate-Level Netlist: APB_SPI_top)
    //--------------------------------------------------------------------------
    APB_SPI_top u_dut (
        // He thong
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
    // 4. Cac Helper & Task dung chung cho ca 6 file Big Item (bien do tre #4 cho SDF)
    //--------------------------------------------------------------------------
    // Tinh doc lap cuc tinh (tranh anh huong boundary phase inversion sau tong hop)
    function automatic logic gls_tx_full();
        return (u_dut.u_apb_interface.u_tx_fifo.wr_ptr[4] !== u_dut.u_apb_interface.u_tx_fifo.rd_ptr[4]) &&
               (u_dut.u_apb_interface.u_tx_fifo.wr_ptr[3:0] === u_dut.u_apb_interface.u_tx_fifo.rd_ptr[3:0]);
    endfunction

    function automatic logic gls_s_frame_end();
        return (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_trail === 1'b1) &&
               (u_dut.u_spi_core.u_spi_fsm.u_slave_fsm.s_bit_cnt === u_dut.w_data_len);
    endfunction

    task automatic wait_pclk_cycles(input int n);
        if (n > 0) begin
            repeat (n) @(posedge PCLK);
            #4;
        end
    endtask

    // Reset toan he thong va don sach 3 BFM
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
        #4;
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

    // Cho Master DUT hoan tat hoan toan giao dich (SPI_BUSY=0 & CS_out=4'b1111)
    task automatic wait_master_idle (
        input  int max_cycles = DEFAULT_TIMEOUT_CYC,
        output bit timed_out
    );
        int cyc;
        timed_out = 1'b0;
        cyc       = 0;
        repeat (2) @(posedge PCLK); #4;
        while (((u_dut.w_spi_busy !== 1'b0) || (u_dut.CS_out !== `CS_OUT_IDLE)) &&
               (cyc < max_cycles)) begin
            @(posedge PCLK); #4;
            cyc++;
        end
        if ((u_dut.w_spi_busy !== 1'b0) || (u_dut.CS_out !== `CS_OUT_IDLE)) begin
            timed_out = 1'b1;
            log_fail($sformatf("TIMEOUT cho Master IDLE (BUSY=%b, CS_out=4'b%04b)",
                               u_dut.w_spi_busy, u_dut.CS_out));
        end
    endtask

    // Cho Slave DUT tro ve trang thai ranh (SPI_BUSY = 0)
    task automatic wait_slave_idle (
        input  int max_cycles = DEFAULT_TIMEOUT_CYC,
        output bit timed_out
    );
        int cyc;
        timed_out = 1'b0;
        cyc       = 0;
        while ((u_dut.w_spi_busy !== 1'b0) && (cyc < max_cycles)) begin
            @(posedge PCLK); #4;
            cyc++;
        end
        if (u_dut.w_spi_busy !== 1'b0) begin
            timed_out = 1'b1;
            log_fail("TIMEOUT cho Slave IDLE (SPI_BUSY != 0)");
        end
    endtask

    //--------------------------------------------------------------------------
    // 5. Nap 6 file Big Item Testcases (ban GLS)
    //--------------------------------------------------------------------------
    `include "tc_bi01_reset_clk.sv"
    `include "tc_bi02_apb_reg.sv"
    `include "tc_bi03_fifo_irq.sv"
    `include "tc_bi04_spi_master.sv"
    `include "tc_bi05_spi_slave.sv"
    `include "tc_bi06_sys_stress.sv"

    //--------------------------------------------------------------------------
    // 6. Dieu phoi chay GLS theo tham so +TEST=BI01..BI06|ALL & +GLS_MODE=...
    //--------------------------------------------------------------------------
    initial begin
        string test_name;
        string test_upper;
        string gls_mode;
        int    verb_arg;

        reset_test_counters();
        PRESETn = 1'b0;

        if (!$value$plusargs("TEST=%s", test_name)) begin
            test_name = "ALL";
        end
        if (!$value$plusargs("GLS_MODE=%s", gls_mode)) begin
            gls_mode = "POSTROUTE";
        end
        if ($value$plusargs("VERBOSE=%d", verb_arg)) begin
            g_verbose = (verb_arg != 0);
        end
        test_upper = test_name.toupper();

        log_banner($sformatf("BAT DAU GATE-LEVEL SIMULATION [%s] — TEST = %s",
                             gls_mode.toupper(), test_upper));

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

        @(posedge PCLK); #4;
        print_final_summary($sformatf("GLS_%s_%s", gls_mode.toupper(), test_upper));

        if ($test$plusargs("GUI")) begin
            $stop;
        end else begin
            $finish;
        end
    end

endmodule : tb_top
