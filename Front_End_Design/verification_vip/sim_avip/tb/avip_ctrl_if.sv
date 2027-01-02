//==============================================================================
// File        : avip_ctrl_if.sv
// Location    : Front_End_Design/verification_vip/sim_avip/tb/
// Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
// Description : Lightweight control/synchronization virtual interface bridging
//               the UVM test class with HDL clocks, resets, DUT busy/CS status,
//               and third-party VIP CPOL/sclkLocal initialization hooks.
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

interface avip_ctrl_if (
    input logic       PCLK,
    input logic       vip_m_pclk,
    input logic       dut_spi_busy,
    input logic [3:0] dut_cs_out,
    input logic       vip_m_cs
);
    import tb_pkg::*;

    logic PRESETn;
    logic vip_rstn;
    bit   sync_req;
    bit   sync_cpol;
    bit   sync_cpha;

    initial begin
        PRESETn   = 1'b0;
        vip_rstn  = 1'b1;
        sync_req  = 1'b0;
        sync_cpol = 1'b0;
        sync_cpha = 1'b0;
    end

    // Bước 1 của chuỗi reset: kích hoạt negedge vip_rstn trước cạnh PCLK đầu tiên,
    // giữ vip_rstn = 0 trong khi nhả PRESETn cho DUT để cấu hình CPOL trước khi mở VIP.
    task automatic start_reset_and_release_dut(input bit cpol_val, input bit cpha_val);
        PRESETn   = 1'b0;
        vip_rstn  = 1'b1;
        sync_cpol = cpol_val;
        sync_cpha = cpha_val;

        #5; // Đảm bảo vip_rstn 1->0 xảy ra trước posedge PCLK (10 ns) và vip_m_pclk (100 ns)
        vip_rstn = 1'b0;

        // Kích hoạt đồng bộ nội bộ BFM/Assertions trong lúc vip_rstn = 0
        sync_req = 1'b1;
        #1;
        sync_req = 1'b0;

        // Nhả reset đồng bộ cho DUT APB_SPI_top (tuân thủ sva_rst_defaults_sync)
        repeat (4) @(posedge PCLK);
        #3;
        PRESETn = 1'b1;
        repeat (5) @(posedge PCLK);
        #1;
    endtask

    // Bước 2 của chuỗi reset: sau khi DUT đã chốt SCLK_out = CPOL, nhả vip_rstn = 1
    task automatic release_vip_reset(input bit cpol_val, input bit cpha_val);
        sync_cpol = cpol_val;
        sync_cpha = cpha_val;
        repeat (2) @(posedge vip_m_pclk);
        #1;

        sync_req = 1'b1;
        #1;
        sync_req = 1'b0;

        vip_rstn = 1'b1;
        // Chờ SpiMasterDriverProxy::driveIdleState(cpol) và 4 proxy hoàn tất waitForIdleState()
        repeat (4) @(posedge vip_m_pclk);
        repeat (4) @(posedge PCLK);
        #1;
    endtask

    task automatic wait_pclk(input int n);
        if (n > 0) begin
            repeat (n) @(posedge PCLK);
            #1;
        end
    endtask

    task automatic wait_vip_pclk(input int n);
        if (n > 0) begin
            repeat (n) @(posedge vip_m_pclk);
            #1;
        end
    endtask

    // Chờ DUT Master hoàn tất truyền và CS_out quay về 4'b1111
    task automatic wait_dut_master_idle(input int max_cycles = 50000);
        int cyc;
        cyc = 0;
        repeat (2) @(posedge PCLK); #1;
        while (((dut_spi_busy !== 1'b0) || (dut_cs_out !== `CS_OUT_IDLE)) &&
               (cyc < max_cycles)) begin
            @(posedge PCLK); #1;
            cyc++;
        end
        if ((dut_spi_busy !== 1'b0) || (dut_cs_out !== `CS_OUT_IDLE)) begin
            log_fail($sformatf("TIMEOUT cho DUT Master IDLE (BUSY=%b, CS_out=4'b%04b)",
                               dut_spi_busy, dut_cs_out));
        end
    endtask

    // Chờ DUT Slave rảnh và VIP Master nhả CS_in = 1
    task automatic wait_dut_slave_idle(input int max_cycles = 50000);
        int cyc;
        cyc = 0;
        repeat (2) @(posedge PCLK); #1;
        while (((dut_spi_busy !== 1'b0) || (vip_m_cs !== 1'b1)) &&
               (cyc < max_cycles)) begin
            @(posedge PCLK); #1;
            cyc++;
        end
        if ((dut_spi_busy !== 1'b0) || (vip_m_cs !== 1'b1)) begin
            log_fail($sformatf("TIMEOUT cho DUT Slave IDLE (BUSY=%b, vip_m_cs=%b)",
                               dut_spi_busy, vip_m_cs));
        end
    endtask

endinterface : avip_ctrl_if
