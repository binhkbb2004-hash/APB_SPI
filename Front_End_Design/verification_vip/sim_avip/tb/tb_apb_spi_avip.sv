//==============================================================================
// File        : tb_apb_spi_avip.sv
// Location    : Front_End_Design/verification_vip/sim_avip/tb/
// Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
// Description : Top-level SystemVerilog/UVM integration testbench connecting
//               APB_SPI_top (via APB Master BFM + 18 SVA checkers) bidirectionally
//               to unmodified open-source UVM SPI AVIP (mbits-mirafra/spi_avip):
//                 - Direction A: APB_SPI_top Master (50 MHz) <-> SpiSlaveAgentBFM
//                 - Direction B: SpiMasterAgentBFM (5 MHz pclk, 2.5 MHz SCLK) <-> APB_SPI_top Slave
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"
`include "uvm_macros.svh"

module tb_apb_spi_avip;

    import uvm_pkg::*;
    import SpiGlobalsPkg::*;
    import tb_pkg::*;
    import apb_spi_avip_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Xung nhịp hệ thống: PCLK = 50 MHz (T = 20 ns), vip_m_pclk = 5 MHz (T = 200 ns)
    //--------------------------------------------------------------------------
    logic PCLK;
    logic vip_m_pclk;

    initial begin
        PCLK = 1'b0;
        forever #(CLK_HALF_PERIOD) PCLK = ~PCLK;       // 50 MHz (half = 10 ns)
    end

    initial begin
        vip_m_pclk = 1'b0;
        forever #100 vip_m_pclk = ~vip_m_pclk;      // 5 MHz -> SCLK_in = 2.5 MHz (div=2)
    end

    //--------------------------------------------------------------------------
    // 2. Dây nối giữa DUT APB_SPI_top và 2 interface UVM SPI AVIP
    //--------------------------------------------------------------------------
    wire        spi_irq;

    // Chân SPI Master của DUT (kết nối sang SpiSlaveAgentBFM - Chiều A)
    wire        dut_sclk_out;
    wire [3:0]  dut_cs_out;
    wire        dut_mosi_out;
    wire        dut_miso_in;

    // Chân SPI Slave của DUT (kết nối sang SpiMasterAgentBFM - Chiều B)
    wire        dut_sclk_in;
    wire        dut_cs_in;
    wire        dut_mosi_in;
    wire        dut_miso_out;

    //--------------------------------------------------------------------------
    // 3. interface điều khiển đồng bộ, APB Master BFM và DUT APB_SPI_top
    //--------------------------------------------------------------------------
    avip_ctrl_if ctrl_if (
        .PCLK         (PCLK),
        .vip_m_pclk   (vip_m_pclk),
        .dut_spi_busy (u_dut.w_spi_busy),
        .dut_cs_out   (dut_cs_out),
        .vip_m_cs     (dut_cs_in)
    );

    apb_master_bfm apb_if (
        .PCLK    (PCLK),
        .PRESETn (ctrl_if.PRESETn)
    );

    APB_SPI_top u_dut (
        // Hệ thống
        .PCLK     (PCLK),
        .PRESETn  (ctrl_if.PRESETn),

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

        // Chiều A: DUT SPI Master <-> UVM SpiSlaveAgentBFM
        .SCLK_out (dut_sclk_out),
        .CS_out   (dut_cs_out),
        .MOSI_out (dut_mosi_out),
        .MISO_in  (dut_miso_in),

        // Chiều B: UVM SpiMasterAgentBFM <-> DUT SPI Slave
        .SCLK_in  (dut_sclk_in),
        .CS_in    (dut_cs_in),
        .MOSI_in  (dut_mosi_in),
        .MISO_out (dut_miso_out)
    );

    //--------------------------------------------------------------------------
    // 4. Interface của UVM SPI AVIP (Chiều A và Chiều B)
    //--------------------------------------------------------------------------
    // Chiều A: DUT Master (50 MHz) <-> UVM SpiSlaveAgentBFM (50 MHz)
    SpiInterface intf_dut_m (
        .pclk   (PCLK),
        .areset (ctrl_if.vip_rstn)
    );
    assign intf_dut_m.sclk  = dut_sclk_out;
    assign intf_dut_m.cs[0] = dut_cs_out[0];
    assign intf_dut_m.mosi0 = dut_mosi_out;
    assign dut_miso_in      = intf_dut_m.miso0;

    SpiSlaveAgentBFM u_vip_s_bfm (intf_dut_m);

    // Chiều B: UVM SpiMasterAgentBFM (5 MHz -> SCLK=2.5 MHz) <-> DUT Slave (50 MHz)
    SpiInterface intf_dut_s (
        .pclk   (vip_m_pclk),
        .areset (ctrl_if.vip_rstn)
    );
    assign dut_sclk_in      = intf_dut_s.sclk;
    assign dut_cs_in        = intf_dut_s.cs[0];
    assign dut_mosi_in      = intf_dut_s.mosi0;
    assign intf_dut_s.miso0 = dut_miso_out;

    SpiMasterAgentBFM u_vip_m_bfm (intf_dut_s);

    //--------------------------------------------------------------------------
    // 5. Binding 18 SVA Checkers lên DUT APB_SPI_top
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
        .rx_empty        (w_rx_empty),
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
    // 6. SVA cho kiểm tra ổn định SCLK khi CS ở mức cao
    //--------------------------------------------------------------------------
    property p_dir_a_idle_sclk_stable;
        @(posedge PCLK) disable iff (!ctrl_if.vip_rstn)
        ((intf_dut_m.cs[0] === 1'b1) && $past(intf_dut_m.cs[0] === 1'b1))
            |-> $stable(intf_dut_m.sclk);
    endproperty
    sva_avip_dir_a_idle_sclk: assert property (p_dir_a_idle_sclk_stable)
        else report_sva_error("sva_avip_dir_a_idle_sclk", "SCLK thay doi khi CS=1 o Chieu A");

    property p_dir_b_idle_sclk_stable;
        @(posedge vip_m_pclk) disable iff (!ctrl_if.vip_rstn)
        ((intf_dut_s.cs[0] === 1'b1) && $past(intf_dut_s.cs[0] === 1'b1))
            |-> $stable(intf_dut_s.sclk);
    endproperty
    sva_avip_dir_b_idle_sclk: assert property (p_dir_b_idle_sclk_stable)
        else report_sva_error("sva_avip_dir_b_idle_sclk", "SCLK thay doi khi CS=1 o Chieu B");

    //--------------------------------------------------------------------------
    // 7. Đồng bộ CPOL/sclkLocal và khởi tạo trạng thái sạch cho BFM/Assertions
    //--------------------------------------------------------------------------
    initial begin
        // giữ nguyên CPOL_IDLE_STATE_CHECK và CS_LOW_CHECK_SIMPLE_SPI
        $assertoff(0, u_vip_s_bfm.spiSlaveMonitorBFM.SPISLAVEASSERTIONS.IFSIGNALSARESTABLE_SIMPLE_SPI);
        $assertoff(0, u_vip_m_bfm.spiMasterMonitorBFM.SPIMASTERASSERTIONS.IFSIGNALSARESTABLE_SIMPLE_SPI);

        forever begin
            @(posedge ctrl_if.sync_req);
            // Chiều A (SpiSlaveAgentBFM)
            u_vip_s_bfm.spiSlaveDriverBFM.miso0                     = 1'b0;
            u_vip_s_bfm.spiSlaveDriverBFM.datectSclk.sclkLocal      = {2{ctrl_if.sync_cpol}};
            u_vip_s_bfm.spiSlaveMonitorBFM.datectSclk.sclkLocal     = {2{ctrl_if.sync_cpol}};
            u_vip_s_bfm.spiSlaveMonitorBFM.SPISLAVEASSERTIONS.cpol  = ctrl_if.sync_cpol;
            u_vip_s_bfm.spiSlaveMonitorBFM.SPISLAVEASSERTIONS.cpha  = ~ctrl_if.sync_cpha;

            // Chiều B (SpiMasterAgentBFM)
            u_vip_m_bfm.spiMasterDriverBFM.mosi0                    = 1'b0;
            u_vip_m_bfm.spiMasterDriverBFM.sclk                     = ctrl_if.sync_cpol;
            u_vip_m_bfm.spiMasterDriverBFM.cs                       = '1;
            u_vip_m_bfm.spiMasterMonitorBFM.detectSclk.sclkLocal    = {2{ctrl_if.sync_cpol}};
            u_vip_m_bfm.spiMasterMonitorBFM.SPIMASTERASSERTIONS.cpol = ctrl_if.sync_cpol;
            u_vip_m_bfm.spiMasterMonitorBFM.SPIMASTERASSERTIONS.cpha = ~ctrl_if.sync_cpha;
        end
    end

    //--------------------------------------------------------------------------
    // 8. Đăng ký Virtual Interfaces vào uvm_config_db và khởi chạy UVM
    //--------------------------------------------------------------------------
    initial begin
        int v_arg;
        if ($value$plusargs("VERBOSE=%d", v_arg)) begin
            g_verbose = (v_arg != 0);
        end else begin
            g_verbose = 1'b1;
        end

        uvm_config_db#(virtual apb_master_bfm)::set(null, "*", "apb_vif",  apb_if);
        uvm_config_db#(virtual avip_ctrl_if)::set  (null, "*", "ctrl_vif", ctrl_if);

        if ($test$plusargs("GUI")) begin
            uvm_top.finish_on_completion = 1'b0;
        end

        run_test();

        if ($test$plusargs("GUI")) begin
            $stop;
        end
    end

endmodule : tb_apb_spi_avip
