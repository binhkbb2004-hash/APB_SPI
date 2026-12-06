//==============================================================================
// File        : apb_spi_cov.sv
// Location    : Code/tb/cov/
// Project     : APB-SPI Hardware IP
// Description : SystemVerilog Functional Coverage collector covering all 9
//               VPlan coverpoints/crosses across 7 covergroups:
//                 1. cg_reset_icg  (cp_reset_ctx, cp_icg_modes)
//                 2. cg_apb_bus    (cp_addr_dir_err: 14 valid cross bins)
//                 3. cg_fifo_irq   (cp_fifo_events, cp_overrun_irq)
//                 4. cg_spi_cfg    (cx_role_mode_len: 72 cross bins)
//                 5. cg_spi_master (cp_cs_sel, cp_divisor, cp_mst_events)
//                 6. cg_spi_slave  (cp_slave_corners: 12 bins)
//                 7. cg_system     (cp_sys_scenarios: 6 bins)
// Version     : 05/12/26
//==============================================================================

`include "apb_spi_defs.vh"

module apb_spi_cov (
    // Clock và Reset hệ thống
    input logic                       PCLK,
    input logic                       PRESETn,
    input logic                       rstn_sync,
    input logic                       gated_clk,

    // Bus AMBA 3 APB
    input logic                       PSEL,
    input logic                       PENABLE,
    input logic                       PWRITE,
    input logic [31:0]                PADDR,
    input logic [31:0]                PWDATA,
    input logic                       PSLVERR,

    // Cấu hình & trạng thái từ register_bank
    input logic                       SPI_EN,
    input logic                       ROLE,
    input logic                       CPOL,
    input logic                       CPHA,
    input logic [4:0]                 DATA_LEN,
    input logic [1:0]                 CS_SEL,
    input logic [15:0]                DIVISOR,
    input logic                       tx_int_en_reg,
    input logic                       rx_int_en_reg,
    input logic                       rx_overrun_reg,
    input logic                       spi_irq,

    // Tín hiệu FIFO & con trỏ 5-bit
    input logic                       tx_full,
    input logic                       tx_empty,
    input logic                       tx_wr_en,
    input logic                       tx_pop,
    input logic [`FIFO_PTR_WIDTH-1:0] tx_wr_ptr,
    input logic                       rx_full,
    input logic                       rx_empty,
    input logic                       rx_push,
    input logic                       rx_rd_en,
    input logic [`FIFO_PTR_WIDTH-1:0] rx_wr_ptr,

    // Bộ đếm khoảng nghỉ CS trong master_fsm (bão hòa 16'hFFFF)
    input logic [15:0]                m_gap_cnt
);
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // Kiểu liệt kê nội bộ cho cg_fifo_irq
    //--------------------------------------------------------------------------
    typedef enum logic [2:0] {
        FE_TX_FULL     = 3'd0,
        FE_TX_EMPTY    = 3'd1,
        FE_TX_SIMUL_RW = 3'd2,
        FE_TX_WRAP     = 3'd3,
        FE_RX_FULL     = 3'd4,
        FE_RX_EMPTY    = 3'd5,
        FE_RX_SIMUL_RW = 3'd6,
        FE_RX_WRAP     = 3'd7
    } fifo_evt_e;

    typedef enum logic [2:0] {
        OI_OVR_SET       = 3'd0,
        OI_OVR_W1C_CLR   = 3'd1,
        OI_OVR_HW_SW_COL = 3'd2,
        OI_IRQ_TX_EMP    = 3'd3,
        OI_IRQ_RX_RDY    = 3'd4,
        OI_IRQ_RX_OVR    = 3'd5,
        OI_IRQ_MULTI     = 3'd6,
        OI_IRQ_GATED_EN0 = 3'd7
    } ovr_irq_evt_e;

    //==========================================================================
    // 1. cg_reset_icg (BI01): Reset & chế độ Clock Gating
    //==========================================================================
    covergroup cg_reset_icg with function sample (
        bit            en_rst,
        cov_rst_ctx_e  rst_ctx_s,
        bit            en_icg,
        cov_icg_mode_e icg_mode_s
    );
        option.per_instance = 1;

        cp_reset_ctx: coverpoint rst_ctx_s iff (en_rst) {
            bins por_idle        = {COV_RST_POR_IDLE};
            bins mid_master_xfer = {COV_RST_MID_MASTER};
            bins mid_slave_xfer  = {COV_RST_MID_SLAVE};
            bins mid_apb         = {COV_RST_MID_APB};
        }

        cp_icg_modes: coverpoint icg_mode_s iff (en_icg) {
            bins idle_gate_off             = {COV_ICG_IDLE_OFF};
            bins active_override_en1_gate0 = {COV_ICG_OVERRIDE};
            bins safe_shutdown_d1          = {COV_ICG_SHUTDOWN_D1};
            bins wakeup_from_gate0         = {COV_ICG_WAKEUP_GATE0};
        }
    endgroup

    //==========================================================================
    // 2. cg_apb_bus (BI02, BI03): Tích chéo Địa chỉ x Chiều R/W x PSLVERR
    //    (Không dùng default bin để invalid tham gia đầy đủ vào phép cross)
    //==========================================================================
    covergroup cg_apb_bus with function sample (
        logic [7:0] addr_s,
        logic       pwrite_s,
        logic       slverr_s
    );
        option.per_instance = 1;

        cp_addr: coverpoint addr_s {
            bins ctrl    = {`ADDR_SPI_CTRL};
            bins status  = {`ADDR_SPI_STATUS};
            bins baud    = {`ADDR_SPI_BAUD};
            bins txdata  = {`ADDR_SPI_TXDATA};
            bins rxdata  = {`ADDR_SPI_RXDATA};
            bins invalid = {[8'h01:8'h03], [8'h05:8'h07], [8'h09:8'h0B],
                            [8'h0D:8'h0F], [8'h11:8'hFF]};
        }

        cp_pwrite: coverpoint pwrite_s {
            bins rd = {1'b0};
            bins wr = {1'b1};
        }

        cp_slverr: coverpoint slverr_s {
            bins ok  = {1'b0};
            bins err = {1'b1};
        }

        // 24 tổ hợp gốc - 12 tổ hợp bất khả thi = 12 bin hợp lệ
        cp_addr_dir_err: cross cp_addr, cp_pwrite, cp_slverr {
            ignore_bins rw_regs_no_err =
                (binsof(cp_addr.ctrl)   && binsof(cp_slverr.err)) ||
                (binsof(cp_addr.status) && binsof(cp_slverr.err)) ||
                (binsof(cp_addr.baud)   && binsof(cp_slverr.err));

            ignore_bins txdata_illegal_combos =
                (binsof(cp_addr.txdata) && binsof(cp_pwrite.rd) && binsof(cp_slverr.ok))  ||
                (binsof(cp_addr.txdata) && binsof(cp_pwrite.wr) && binsof(cp_slverr.err));

            ignore_bins rxdata_illegal_combos =
                (binsof(cp_addr.rxdata) && binsof(cp_pwrite.wr) && binsof(cp_slverr.ok))  ||
                (binsof(cp_addr.rxdata) && binsof(cp_pwrite.rd) && binsof(cp_slverr.err));

            ignore_bins invalid_no_ok =
                binsof(cp_addr.invalid) && binsof(cp_slverr.ok);
        }
    endgroup

    //==========================================================================
    // 3. cg_fifo_irq (BI03, BI06): Sự kiện biên/xoay vòng FIFO, Overrun & IRQ
    //==========================================================================
    covergroup cg_fifo_irq with function sample (
        bit           en_fifo,
        fifo_evt_e    fifo_evt_s,
        bit           en_oi,
        ovr_irq_evt_e oi_evt_s
    );
        option.per_instance = 1;

        cp_fifo_events: coverpoint fifo_evt_s iff (en_fifo) {
            bins tx_full     = {FE_TX_FULL};
            bins tx_empty    = {FE_TX_EMPTY};
            bins tx_simul_rw = {FE_TX_SIMUL_RW};
            bins tx_wrap     = {FE_TX_WRAP};
            bins rx_full     = {FE_RX_FULL};
            bins rx_empty    = {FE_RX_EMPTY};
            bins rx_simul_rw = {FE_RX_SIMUL_RW};
            bins rx_wrap     = {FE_RX_WRAP};
        }

        cp_overrun_irq: coverpoint oi_evt_s iff (en_oi) {
            bins ovr_set             = {OI_OVR_SET};
            bins ovr_w1c_clear       = {OI_OVR_W1C_CLR};
            bins ovr_hw_sw_collision = {OI_OVR_HW_SW_COL};
            bins irq_tx_emp          = {OI_IRQ_TX_EMP};
            bins irq_rx_rdy          = {OI_IRQ_RX_RDY};
            bins irq_rx_ovr          = {OI_IRQ_RX_OVR};
            bins irq_multi_src       = {OI_IRQ_MULTI};
            bins irq_gated_by_spi_en0= {OI_IRQ_GATED_EN0};
        }
    endgroup

    //==========================================================================
    // 4. cg_spi_cfg (BI04, BI05): Ma trận 72 bin ROLE x CPOL x CPHA x DATA_LEN
    //==========================================================================
    covergroup cg_spi_cfg with function sample (
        logic       role_s,
        logic       cpol_s,
        logic       cpha_s,
        logic [4:0] data_len_s
    );
        option.per_instance = 1;

        cp_role: coverpoint role_s {
            bins slave  = {1'b0};
            bins master = {1'b1};
        }

        cp_cpol: coverpoint cpol_s {
            bins cpol0 = {1'b0};
            bins cpol1 = {1'b1};
        }

        cp_cpha: coverpoint cpha_s {
            bins cpha0 = {1'b0};
            bins cpha1 = {1'b1};
        }

        cp_data_len: coverpoint data_len_s {
            bins len_1b     = {5'd0};
            bins len_2_7b   = {[5'd1:5'd6]};
            bins len_8b     = {5'd7};
            bins len_9_15b  = {[5'd8:5'd14]};
            bins len_16b    = {5'd15};
            bins len_17_23b = {[5'd16:5'd22]};
            bins len_24b    = {5'd23};
            bins len_25_31b = {[5'd24:5'd30]};
            bins len_32b    = {5'd31};
        }

        cx_role_mode_len: cross cp_role, cp_cpol, cp_cpha, cp_data_len;
    endgroup

    //==========================================================================
    // 5. cg_spi_master (BI04, BI06): CS_SEL, DIVISOR, Burst & Gap Saturation
    //==========================================================================
    covergroup cg_spi_master with function sample (
        bit           en_xfer,
        logic [1:0]   cs_sel_s,
        logic [15:0]  div_s,
        bit           en_evt,
        cov_mst_evt_e mst_evt_s
    );
        option.per_instance = 1;

        cp_cs_sel: coverpoint cs_sel_s iff (en_xfer) {
            bins cs0 = {2'b00};
            bins cs1 = {2'b01};
            bins cs2 = {2'b10};
            bins cs3 = {2'b11};
        }

        cp_divisor: coverpoint div_s iff (en_xfer) {
            bins clamped_0_3   = {[16'd0:16'd3]};
            bins min_4         = {16'd4};
            bins mid_5_50      = {[16'd5:16'd50]};
            bins high_bit_8001 = {[16'h8000:16'hFFFF]};
        }

        cp_cs_baud_burst: coverpoint mst_evt_s iff (en_evt) {
            bins dyn_reduce   = {COV_MST_DYN_DIV_REDUCE};
            bins div_high_bit = {COV_MST_DIV_HIGHBIT};
            bins burst_cpha0  = {COV_MST_BURST_C0};
            bins burst_cpha1  = {COV_MST_BURST_C1};
            bins gap_sat_ffff = {COV_MST_GAP_SAT};
        }
    endgroup

    //==========================================================================
    // 6. cg_spi_slave (BI05): Glitch Filter 1/2 cyc, Burst tx_loaded, t_CSH=0, Abort
    //==========================================================================
    covergroup cg_spi_slave with function sample (cov_slave_evt_e slv_evt_s);
        option.per_instance = 1;

        cp_slave_corners: coverpoint slv_evt_s {
            bins glitch_cs_1c    = {COV_SLV_GLITCH_CS_1C};
            bins glitch_cs_2c    = {COV_SLV_GLITCH_CS_2C};
            bins glitch_sclk_1c  = {COV_SLV_GLITCH_SCLK_1C};
            bins glitch_sclk_2c  = {COV_SLV_GLITCH_SCLK_2C};
            bins glitch_mosi_1c  = {COV_SLV_GLITCH_MOSI_1C};
            bins glitch_mosi_2c  = {COV_SLV_GLITCH_MOSI_2C};
            bins burst_txload_c0 = {COV_SLV_BURST_TXLOAD_C0};
            bins burst_txload_c1 = {COV_SLV_BURST_TXLOAD_C1};
            bins tcsh0_cpha0     = {COV_SLV_TCSH0_CPHA0};
            bins tcsh0_cpha1     = {COV_SLV_TCSH0_CPHA1};
            bins premature_cs    = {COV_SLV_PREMATURE_CS};
            bins tx_empty_xfer   = {COV_SLV_TX_EMPTY_XFER};
        }
    endgroup

    //==========================================================================
    // 7. cg_system (BI04, BI05, BI06): Streaming, Đổi vai trò động & Hủy SPI_EN=0
    //==========================================================================
    covergroup cg_system with function sample (cov_sys_evt_e sys_evt_s);
        option.per_instance = 1;

        cp_sys_scenarios: coverpoint sys_evt_s {
            bins stream_gt_16_master  = {COV_SYS_STREAM_M};
            bins stream_gt_16_slave   = {COV_SYS_STREAM_S};
            bins dyn_role_m2s         = {COV_SYS_ROLE_M2S};
            bins dyn_role_s2m         = {COV_SYS_ROLE_S2M};
            bins abort_spi_en0_master = {COV_SYS_ABORT_M};
            bins abort_spi_en0_slave  = {COV_SYS_ABORT_S};
        }
    endgroup

    //--------------------------------------------------------------------------
    // Khởi tạo 7 covergroup
    //--------------------------------------------------------------------------
    cg_reset_icg  u_cg_reset_icg  = new();
    cg_apb_bus    u_cg_apb_bus    = new();
    cg_fifo_irq   u_cg_fifo_irq   = new();
    cg_spi_cfg    u_cg_spi_cfg    = new();
    cg_spi_master u_cg_spi_master = new();
    cg_spi_slave  u_cg_spi_slave  = new();
    cg_system     u_cg_system     = new();

    //--------------------------------------------------------------------------
    // Lấy mẫu phần cứng tự động (miền PCLK và miền gated_clk)
    //--------------------------------------------------------------------------
    logic prev_tx_wr_msb;
    logic prev_rx_wr_msb;
    logic gap_sat_sampled;

    wire  wr_status_w1c = PSEL && PENABLE && PWRITE &&
                          (PADDR[7:0] == `ADDR_SPI_STATUS) &&
                          PWDATA[`STAT_RX_OVR_BIT];

    wire  irq_tx_empty  = tx_int_en_reg && tx_empty;
    wire  irq_rx_ready  = rx_int_en_reg && (!rx_empty);
    wire  irq_rx_ovr    = rx_overrun_reg;
    wire [1:0] irq_active_cnt = {1'b0, irq_tx_empty} +
                                {1'b0, irq_rx_ready} +
                                {1'b0, irq_rx_ovr};

    always @(posedge PCLK or negedge rstn_sync) begin
        if (!rstn_sync) begin
            prev_tx_wr_msb <= 1'b0;
            prev_rx_wr_msb <= 1'b0;
        end else begin
            // (a) Lấy mẫu bus APB tại mọi pha ACCESS
            if (PSEL && PENABLE) begin
                u_cg_apb_bus.sample(PADDR[7:0], PWRITE, PSLVERR);
            end

            // (b) Lấy mẫu các sự kiện biên, đẩy/rút đồng thời và xoay vòng FIFO
            if (tx_full)
                u_cg_fifo_irq.sample(1'b1, FE_TX_FULL, 1'b0, OI_OVR_SET);
            if (tx_empty)
                u_cg_fifo_irq.sample(1'b1, FE_TX_EMPTY, 1'b0, OI_OVR_SET);
            if (tx_wr_en && !tx_full && tx_pop && !tx_empty)
                u_cg_fifo_irq.sample(1'b1, FE_TX_SIMUL_RW, 1'b0, OI_OVR_SET);
            if (tx_wr_ptr[`FIFO_PTR_WIDTH-1] !== prev_tx_wr_msb)
                u_cg_fifo_irq.sample(1'b1, FE_TX_WRAP, 1'b0, OI_OVR_SET);

            if (rx_full)
                u_cg_fifo_irq.sample(1'b1, FE_RX_FULL, 1'b0, OI_OVR_SET);
            if (rx_empty)
                u_cg_fifo_irq.sample(1'b1, FE_RX_EMPTY, 1'b0, OI_OVR_SET);
            if (rx_push && !rx_full && rx_rd_en && !rx_empty)
                u_cg_fifo_irq.sample(1'b1, FE_RX_SIMUL_RW, 1'b0, OI_OVR_SET);
            if (rx_wr_ptr[`FIFO_PTR_WIDTH-1] !== prev_rx_wr_msb)
                u_cg_fifo_irq.sample(1'b1, FE_RX_WRAP, 1'b0, OI_OVR_SET);

            prev_tx_wr_msb <= tx_wr_ptr[`FIFO_PTR_WIDTH-1];
            prev_rx_wr_msb <= rx_wr_ptr[`FIFO_PTR_WIDTH-1];

            // (c) Lấy mẫu sự kiện RX_OVERRUN & các nguồn ngắt spi_irq
            if (rx_full && rx_push)
                u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_OVR_SET);
            if (rx_overrun_reg && wr_status_w1c && !(rx_full && rx_push))
                u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_OVR_W1C_CLR);
            if ((rx_full && rx_push) && wr_status_w1c)
                u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_OVR_HW_SW_COL);

            if (SPI_EN) begin
                if (irq_tx_empty)
                    u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_IRQ_TX_EMP);
                if (irq_rx_ready)
                    u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_IRQ_RX_RDY);
                if (irq_rx_ovr)
                    u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_IRQ_RX_OVR);
                if (irq_active_cnt >= 2'd2)
                    u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_IRQ_MULTI);
            end else if (irq_tx_empty || irq_rx_ready || irq_rx_ovr) begin
                u_cg_fifo_irq.sample(1'b0, FE_TX_FULL, 1'b1, OI_IRQ_GATED_EN0);
            end

            // (d) Lấy mẫu ma trận 72 tổ hợp SPI & cấu hình Master khi hoàn tất mỗi khung
            if (SPI_EN && rx_push) begin
                u_cg_spi_cfg.sample(ROLE, CPOL, CPHA, DATA_LEN);
                if (ROLE) begin
                    u_cg_spi_master.sample(1'b1, CS_SEL, DIVISOR,
                                           1'b0, COV_MST_DYN_DIV_REDUCE);
                    if (DIVISOR[15]) begin
                        u_cg_spi_master.sample(1'b0, CS_SEL, DIVISOR,
                                               1'b1, COV_MST_DIV_HIGHBIT);
                    end
                end
            end
        end
    end

    // Phát hiện tự động bão hòa bộ đếm m_gap_cnt == 16'hFFFF (miền gated_clk)
    always @(posedge gated_clk or negedge rstn_sync) begin
        if (!rstn_sync) begin
            gap_sat_sampled <= 1'b0;
        end else if (m_gap_cnt == 16'hFFFF) begin
            if (!gap_sat_sampled) begin
                u_cg_spi_master.sample(1'b0, CS_SEL, DIVISOR, 1'b1, COV_MST_GAP_SAT);
                gap_sat_sampled <= 1'b1;
            end
        end else begin
            gap_sat_sampled <= 1'b0;
        end
    end

    //--------------------------------------------------------------------------
    // Các tác vụ giao tiếp cho 6 file Big Item ghi nhận sự kiện kịch bản góc
    //--------------------------------------------------------------------------
    task automatic sample_reset_ctx(input cov_rst_ctx_e ctx);
        u_cg_reset_icg.sample(1'b1, ctx, 1'b0, COV_ICG_IDLE_OFF);
    endtask

    task automatic sample_icg_mode(input cov_icg_mode_e mode);
        u_cg_reset_icg.sample(1'b0, COV_RST_POR_IDLE, 1'b1, mode);
    endtask

    task automatic sample_master_evt(input cov_mst_evt_e evt);
        u_cg_spi_master.sample(1'b0, CS_SEL, DIVISOR, 1'b1, evt);
    endtask

    task automatic sample_slave_evt(input cov_slave_evt_e evt);
        u_cg_spi_slave.sample(evt);
    endtask

    task automatic sample_sys_evt(input cov_sys_evt_e evt);
        u_cg_system.sample(evt);
    endtask

    //--------------------------------------------------------------------------
    // In bảng tổng hợp kết quả
    //--------------------------------------------------------------------------
    task automatic print_cov_summary();
        $display("----------------------------------------------------------------------");
        $display("  FUNCTIONAL COVERAGE SUMMARY (INSTANCE):");
        $display("    cg_reset_icg  : %6.2f %%", u_cg_reset_icg.get_inst_coverage());
        $display("    cg_apb_bus    : %6.2f %%", u_cg_apb_bus.get_inst_coverage());
        $display("    cg_fifo_irq   : %6.2f %%", u_cg_fifo_irq.get_inst_coverage());
        $display("    cg_spi_cfg    : %6.2f %%", u_cg_spi_cfg.get_inst_coverage());
        $display("    cg_spi_master : %6.2f %%", u_cg_spi_master.get_inst_coverage());
        $display("    cg_spi_slave  : %6.2f %%", u_cg_spi_slave.get_inst_coverage());
        $display("    cg_system     : %6.2f %%", u_cg_system.get_inst_coverage());
        $display("----------------------------------------------------------------------");
    endtask

endmodule : apb_spi_cov