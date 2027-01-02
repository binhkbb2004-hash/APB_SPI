//==============================================================================
// File        : apb_spi_avip_pkg.sv
// Location    : Front_End_Design/verification_vip/sim_avip/tb/
// Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
// Description : UVM verification package integrating mbits-mirafra/spi_avip
//               (SpiMasterAgent & SpiSlaveAgent) with APB_SPI_top across all
//               4 SPI Modes (Mode 0..3) in both directions:
//                 - Part A: APB_SPI_top (Master) <-> UVM SpiSlaveAgent (Slave)
//                 - Part B: UVM SpiMasterAgent (Master) <-> APB_SPI_top (Slave)
//==============================================================================

`ifndef APB_SPI_AVIP_PKG_SV
`define APB_SPI_AVIP_PKG_SV

`include "apb_spi_defs.vh"

package apb_spi_avip_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"

    import SpiGlobalsPkg::*;
    import SpiMasterPkg::*;
    import SpiSlavePkg::*;
    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. UVM Report Catcher cho lỗi đếm dư 1 bit của SpiSlaveDriverProxy khi
    //    vip.cpha == 1 (tương ứng Motorola CPHA = 0). Không sửa code VIP gốc.
    //--------------------------------------------------------------------------
    class SpiAvipCpha1ErratumCatcher extends uvm_report_catcher;
        int caught_cnt = 0;

        function new(string name = "SpiAvipCpha1ErratumCatcher");
            super.new(name);
        endfunction

        virtual function action_e catch();
            if ((get_severity() == UVM_ERROR) &&
                (get_id() == "DEBUG_SpiSlaveDriverProxy") &&
                (get_message() == "MOSI AND MISO TRANSFER SIZE IS DIFFERENT")) begin
                caught_cnt++;
                set_severity(UVM_INFO);
                set_verbosity(UVM_HIGH);
            end
            return THROW;
        endfunction
    endclass : SpiAvipCpha1ErratumCatcher

    //--------------------------------------------------------------------------
    // 2. Sequence cho UVM SpiSlaveAgent (gửi mảng byte MISO tùy ý 0x00..0xFF)
    //--------------------------------------------------------------------------
    class AvipSlavePayloadSeq extends uvm_sequence #(SpiSlaveTransaction);
        `uvm_object_utils(AvipSlavePayloadSeq)

        bit [7:0] miso_bytes[];

        function new(string name = "AvipSlavePayloadSeq");
            super.new(name);
        endfunction

        virtual task body();
            req = SpiSlaveTransaction::type_id::create("req");
            start_item(req);
            req.masterInSlaveOut = new[miso_bytes.size()];
            foreach (miso_bytes[i]) begin
                req.masterInSlaveOut[i] = miso_bytes[i];
            end
            finish_item(req);
        endtask
    endclass : AvipSlavePayloadSeq

    //--------------------------------------------------------------------------
    // 3. Sequence cho UVM SpiMasterAgent (gửi mảng byte MOSI tùy ý tới Slave 0)
    //--------------------------------------------------------------------------
    class AvipMasterPayloadSeq extends uvm_sequence #(SpiMasterTransaction);
        `uvm_object_utils(AvipMasterPayloadSeq)

        bit [7:0] mosi_bytes[];

        function new(string name = "AvipMasterPayloadSeq");
            super.new(name);
        endfunction

        virtual task body();
            req = SpiMasterTransaction::type_id::create("req");
            start_item(req);
            req.cs               = '0; // Chọn Slave 0 (tích cực mức thấp)
            req.masterOutSlaveIn = new[mosi_bytes.size()];
            foreach (mosi_bytes[i]) begin
                req.masterOutSlaveIn[i] = mosi_bytes[i];
            end
            finish_item(req);
        endtask
    endclass : AvipMasterPayloadSeq

    //--------------------------------------------------------------------------
    // 4. UVM Scoreboard lấy Analysis Port từ cả 2 Monitor của AVIP
    //--------------------------------------------------------------------------
    class AvipInteropScoreboard extends uvm_component;
        `uvm_component_utils(AvipInteropScoreboard)

        uvm_tlm_analysis_fifo #(SpiSlaveTransaction)  slave_mon_fifo;
        uvm_tlm_analysis_fifo #(SpiMasterTransaction) master_mon_fifo;

        int dir_a_pkts = 0;
        int dir_b_pkts = 0;

        function new(string name = "AvipInteropScoreboard", uvm_component parent = null);
            super.new(name, parent);
            slave_mon_fifo  = new("slave_mon_fifo",  this);
            master_mon_fifo = new("master_mon_fifo", this);
        endfunction

        // Chờ & đối chiếu gói thu được từ SpiSlaveMonitorProxy (Chiều A: DUT Master)
        task automatic verify_slave_monitor (
            input string    tag,
            input bit [7:0] exp_mosi[],
            input bit [7:0] exp_miso[]
        );
            SpiSlaveTransaction pkt;
            bit                 got_pkt;
            int                 mismatch;

            got_pkt = 1'b0;
            fork
                begin
                    slave_mon_fifo.get(pkt);
                    got_pkt = 1'b1;
                end
                begin
                    #200_000; 
                end
            join_any
            disable fork;

            if (!got_pkt) begin
                `uvm_error("SB_DIR_A_TIMEOUT", $sformatf("%s: Khong nhan duoc goi tu SpiSlaveMonitorProxy", tag))
                log_fail($sformatf("%s [SpiSlaveMonitor TIMEOUT]", tag));
                return;
            end

            dir_a_pkts++;
            check_int({tag, " [VIP SlaveMon MOSI size]"}, pkt.masterOutSlaveIn.size(), exp_mosi.size());
            check_int({tag, " [VIP SlaveMon MISO size]"}, pkt.masterInSlaveOut.size(), exp_miso.size());

            mismatch = 0;
            for (int i = 0; i < exp_mosi.size(); i++) begin
                if ((i >= pkt.masterOutSlaveIn.size()) || (pkt.masterOutSlaveIn[i] !== exp_mosi[i])) begin
                    mismatch++;
                    `uvm_error("SB_DIR_A_MOSI", $sformatf("%s MOSI[%0d]: mon=0x%02h exp=0x%02h",
                               tag, i, (i < pkt.masterOutSlaveIn.size()) ? pkt.masterOutSlaveIn[i] : 8'h00, exp_mosi[i]))
                    log_fail($sformatf("%s [VIP SlaveMon MOSI[%0d]] act=0x%02h exp=0x%02h",
                                       tag, i, (i < pkt.masterOutSlaveIn.size()) ? pkt.masterOutSlaveIn[i] : 8'h00, exp_mosi[i]));
                end
            end
            check_int({tag, " [VIP SlaveMon MOSI match]"}, mismatch, 0);

            mismatch = 0;
            for (int i = 0; i < exp_miso.size(); i++) begin
                if ((i >= pkt.masterInSlaveOut.size()) || (pkt.masterInSlaveOut[i] !== exp_miso[i])) begin
                    mismatch++;
                    `uvm_error("SB_DIR_A_MISO", $sformatf("%s MISO[%0d]: mon=0x%02h exp=0x%02h",
                               tag, i, (i < pkt.masterInSlaveOut.size()) ? pkt.masterInSlaveOut[i] : 8'h00, exp_miso[i]))
                    log_fail($sformatf("%s [VIP SlaveMon MISO[%0d]] act=0x%02h exp=0x%02h",
                                       tag, i, (i < pkt.masterInSlaveOut.size()) ? pkt.masterInSlaveOut[i] : 8'h00, exp_miso[i]));
                end
            end
            check_int({tag, " [VIP SlaveMon MISO match]"}, mismatch, 0);
        endtask

        // Chờ & đối chiếu gói thu được từ SpiMasterMonitorProxy (Chiều B: DUT Slave)
        task automatic verify_master_monitor (
            input string    tag,
            input bit [7:0] exp_mosi[],
            input bit [7:0] exp_miso[]
        );
            SpiMasterTransaction pkt;
            bit                  got_pkt;
            int                  mismatch;

            got_pkt = 1'b0;
            fork
                begin
                    master_mon_fifo.get(pkt);
                    got_pkt = 1'b1;
                end
                begin
                    #500_000;
                end
            join_any
            disable fork;

            if (!got_pkt) begin
                `uvm_error("SB_DIR_B_TIMEOUT", $sformatf("%s: Khong nhan duoc goi tu SpiMasterMonitorProxy", tag))
                log_fail($sformatf("%s [SpiMasterMonitor TIMEOUT]", tag));
                return;
            end

            dir_b_pkts++;
            check_int({tag, " [VIP MasterMon MOSI size]"}, pkt.masterOutSlaveIn.size(), exp_mosi.size());
            check_int({tag, " [VIP MasterMon MISO size]"}, pkt.masterInSlaveOut.size(), exp_miso.size());

            mismatch = 0;
            for (int i = 0; i < exp_mosi.size(); i++) begin
                if ((i >= pkt.masterOutSlaveIn.size()) || (pkt.masterOutSlaveIn[i] !== exp_mosi[i])) begin
                    mismatch++;
                    `uvm_error("SB_DIR_B_MOSI", $sformatf("%s MOSI[%0d]: mon=0x%02h exp=0x%02h",
                               tag, i, (i < pkt.masterOutSlaveIn.size()) ? pkt.masterOutSlaveIn[i] : 8'h00, exp_mosi[i]))
                    log_fail($sformatf("%s [VIP MasterMon MOSI[%0d]] act=0x%02h exp=0x%02h",
                                       tag, i, (i < pkt.masterOutSlaveIn.size()) ? pkt.masterOutSlaveIn[i] : 8'h00, exp_mosi[i]));
                end
            end
            check_int({tag, " [VIP MasterMon MOSI match]"}, mismatch, 0);

            mismatch = 0;
            for (int i = 0; i < exp_miso.size(); i++) begin
                if ((i >= pkt.masterInSlaveOut.size()) || (pkt.masterInSlaveOut[i] !== exp_miso[i])) begin
                    mismatch++;
                    `uvm_error("SB_DIR_B_MISO", $sformatf("%s MISO[%0d]: mon=0x%02h exp=0x%02h",
                               tag, i, (i < pkt.masterInSlaveOut.size()) ? pkt.masterInSlaveOut[i] : 8'h00, exp_miso[i]))
                    log_fail($sformatf("%s [VIP MasterMon MISO[%0d]] act=0x%02h exp=0x%02h",
                                       tag, i, (i < pkt.masterInSlaveOut.size()) ? pkt.masterInSlaveOut[i] : 8'h00, exp_miso[i]));
                end
            end
            check_int({tag, " [VIP MasterMon MISO match]"}, mismatch, 0);
        endtask

        virtual function void check_phase(uvm_phase phase);
            super.check_phase(phase);
            if (slave_mon_fifo.used() != 0) begin
                `uvm_error("SB_LEFTOVER_SLAVE", $sformatf("Con du %0d goi chua kiem tra trong slave_mon_fifo", slave_mon_fifo.used()))
            end
            if (master_mon_fifo.used() != 0) begin
                `uvm_error("SB_LEFTOVER_MASTER", $sformatf("Con du %0d goi chua kiem tra trong master_mon_fifo", master_mon_fifo.used()))
            end
            `uvm_info("AVIP_SB", $sformatf("Da doi chieu: %0d goi Chieu A (DUT Master) + %0d goi Chieu B (DUT Slave)",
                                           dir_a_pkts, dir_b_pkts), UVM_NONE)
        endfunction
    endclass : AvipInteropScoreboard

    //--------------------------------------------------------------------------
    // 5. UVM Base Test: kiểm thử 2 chiều (8/16/24/32-bit + 64-bit Burst)
    //    cho một cặp (dut_cpol, dut_cpha) bất kỳ
    //--------------------------------------------------------------------------
    class ApbSpiAvipBaseTest extends uvm_test;
        `uvm_component_utils(ApbSpiAvipBaseTest)

        // Cấu hình chế độ SPI chuẩn Motorola cho DUT
        bit dut_cpol = 1'b0;
        bit dut_cpha = 1'b0;

        // Các thành phần UVM của mbits-mirafra/spi_avip và Scoreboard tích hợp
        SpiMasterAgentConfig        m_cfg;
        SpiSlaveAgentConfig         s_cfg;
        SpiMasterAgent              m_agent;
        SpiSlaveAgent               s_agent;
        AvipInteropScoreboard       sb;
        SpiAvipCpha1ErratumCatcher  erratum_catcher;

        // Virtual interface điều khiển DUT APB_SPI_top và đồng bộ reset
        virtual apb_master_bfm      apb_vif;
        virtual avip_ctrl_if        ctrl_vif;

        function new(string name = "ApbSpiAvipBaseTest", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        virtual function void build_phase(uvm_phase phase);
            operationModesEnum vip_mode;
            super.build_phase(phase);

            if (!uvm_config_db#(virtual apb_master_bfm)::get(this, "", "apb_vif", apb_vif)) begin
                `uvm_fatal("NO_APB_VIF", "Khong lay duoc virtual apb_master_bfm tu uvm_config_db")
            end
            if (!uvm_config_db#(virtual avip_ctrl_if)::get(this, "", "ctrl_vif", ctrl_vif)) begin
                `uvm_fatal("NO_CTRL_VIF", "Khong lay duoc virtual avip_ctrl_if tu uvm_config_db")
            end

            // Quy ước CPHA của spi_avip đảo ngược chuẩn Motorola: vip_cpha = ~dut_cpha
            vip_mode = operationModesEnum'({dut_cpol, ~dut_cpha});

            // Cấu hình UVM SpiMasterAgent (dùng cho Chiều B: VIP Master -> DUT Slave)
            m_cfg = SpiMasterAgentConfig::type_id::create("m_cfg");
            m_cfg.isActive       = UVM_ACTIVE;
            m_cfg.noOfSlaves     = NO_OF_SLAVES;
            m_cfg.spiMode        = vip_mode;
            m_cfg.shiftDirection = MSB_FIRST;
            m_cfg.c2tdelay       = 2;
            m_cfg.t2cdelay       = 2;
            m_cfg.wdelay         = 2;
            m_cfg.hasCoverage    = 1;
            m_cfg.spiType        = SIMPLE_SPI;
            m_cfg.setBaudrateDivisor(0, 0); // baudrateDivisor = 2 -> SCLK_in = vip_m_pclk / 2 = 2.5 MHz

            // Cấu hình UVM SpiSlaveAgent (dùng cho Chiều A: DUT Master -> VIP Slave)
            s_cfg = SpiSlaveAgentConfig::type_id::create("s_cfg");
            s_cfg.slaveID        = 0;
            s_cfg.isActive       = UVM_ACTIVE;
            s_cfg.spiMode        = vip_mode;
            s_cfg.shiftDirection = MSB_FIRST;
            s_cfg.hasCoverage    = 1;
            s_cfg.spiType        = SIMPLE_SPI;

            uvm_config_db#(SpiMasterAgentConfig)::set(this, "m_agent*", "SpiMasterAgentConfig", m_cfg);
            uvm_config_db#(SpiSlaveAgentConfig)::set (this, "s_agent*", "SpiSlaveAgentConfig",  s_cfg);

            m_agent = SpiMasterAgent::type_id::create("m_agent", this);
            s_agent = SpiSlaveAgent::type_id::create("s_agent",  this);
            sb      = AvipInteropScoreboard::type_id::create("sb", this);

            // Khi dut_cpha == 0 (vip.cpha == 1), đăng ký report catcher cho erratum đếm dư 1 bit MISO của spi_avip
            if (dut_cpha == 1'b0) begin
                erratum_catcher = new("erratum_catcher");
                uvm_report_cb::add(null, erratum_catcher);
            end
        endfunction

        virtual function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            s_agent.spiSlaveMonitorProxy.slaveAnalysisPort.connect(sb.slave_mon_fifo.analysis_export);
            m_agent.spiMasterMonitorProxy.masterAnalysisPort.connect(sb.master_mon_fifo.analysis_export);
        endfunction

        //----------------------------------------------------------------------
        // Các task phụ trợ cấu hình DUT APB_SPI_top qua APB Master BFM
        //----------------------------------------------------------------------
        task automatic cfg_dut (
            input logic [4:0]  data_len,
            input logic [15:0] divisor,
            input logic        role,
            input logic        spi_en
        );
            apb_vif.write_ok(ADDR32_SPI_CTRL,
                             build_ctrl(data_len, 1'b0, 1'b0, 1'b1, dut_cpha, dut_cpol, role, 2'b00, 1'b0));
            apb_vif.write_ok(ADDR32_SPI_BAUD, {16'd0, divisor});
            ctrl_vif.wait_pclk(3);
            if (spi_en) begin
                apb_vif.write_ok(ADDR32_SPI_CTRL,
                                 build_ctrl(data_len, 1'b0, 1'b0, 1'b1, dut_cpha, dut_cpol, role, 2'b00, 1'b1));
                ctrl_vif.wait_pclk(2);
            end
        endtask

        // Tách một từ N-byte (1..4 byte) theo chuẩn MSB-first thành mảng byte cho spi_avip
        function automatic void word_to_bytes (
            input  logic [31:0] word_val,
            input  int          n_bytes,
            output bit [7:0]    bytes_out[]
        );
            bytes_out = new[n_bytes];
            for (int i = 0; i < n_bytes; i++) begin
                bytes_out[i] = word_val[(n_bytes - 1 - i)*8 +: 8];
            end
        endfunction

        // Chạy 1 phiên Chiều A (DUT Master <-> VIP Slave) với khung 8/16/24/32-bit
        task automatic run_dir_a_single (
            input string       tag,
            input int          n_bytes,
            input logic [31:0] dut_tx_word,
            input logic [31:0] vip_miso_word
        );
            bit [7:0]           exp_mosi[];
            bit [7:0]           exp_miso[];
            AvipSlavePayloadSeq s_seq;
            logic [31:0]        dut_rx_word;

            word_to_bytes(dut_tx_word,   n_bytes, exp_mosi);
            word_to_bytes(vip_miso_word, n_bytes, exp_miso);

            s_seq = AvipSlavePayloadSeq::type_id::create("s_seq");
            s_seq.miso_bytes = exp_miso;

            fork
                begin
                    s_seq.start(s_agent.spiSlaveSequencer);
                end
                begin
                    ctrl_vif.wait_pclk(2);
                    apb_vif.write_ok(ADDR32_SPI_TXDATA, dut_tx_word);
                    ctrl_vif.wait_dut_master_idle();
                end
            join

            apb_vif.read_ok(ADDR32_SPI_RXDATA, dut_rx_word);
            check_eq32({tag, " [DUT Master RX_fifo]"}, dut_rx_word, vip_miso_word);

            ctrl_vif.wait_pclk(4);
            sb.verify_slave_monitor(tag, exp_mosi, exp_miso);
        endtask

        // Chạy 1 phiên Chiều A Burst nhiều byte 8-bit liên tục (CS_out[0] = 0 suốt gói)
        task automatic run_dir_a_burst8 (
            input string    tag,
            input bit [7:0] tx_bytes[],
            input bit [7:0] miso_bytes[]
        );
            int                 n;
            AvipSlavePayloadSeq s_seq;
            logic [31:0]        rd_word;
            int                 mismatch;

            n     = tx_bytes.size();
            s_seq = AvipSlavePayloadSeq::type_id::create("s_seq");
            s_seq.miso_bytes = miso_bytes;

            fork
                begin
                    s_seq.start(s_agent.spiSlaveSequencer);
                end
                begin
                    ctrl_vif.wait_pclk(2);
                    for (int i = 0; i < n; i++) begin
                        apb_vif.write_ok(ADDR32_SPI_TXDATA, {24'd0, tx_bytes[i]});
                    end
                    ctrl_vif.wait_dut_master_idle();
                end
            join

            mismatch = 0;
            for (int i = 0; i < n; i++) begin
                apb_vif.read_ok(ADDR32_SPI_RXDATA, rd_word);
                if (rd_word[7:0] !== miso_bytes[i]) begin
                    mismatch++;
                    log_fail($sformatf("%s [DUT RX byte[%0d]] act=0x%02h exp=0x%02h", tag, i, rd_word[7:0], miso_bytes[i]));
                end
            end
            check_int({tag, " [DUT Master RX burst match]"}, mismatch, 0);

            ctrl_vif.wait_pclk(4);
            sb.verify_slave_monitor(tag, tx_bytes, miso_bytes);
        endtask

        // Chạy 1 phiên Chiều B (VIP Master <-> DUT Slave) với khung 8/16/24/32-bit
        task automatic run_dir_b_single (
            input string       tag,
            input int          n_bytes,
            input logic [31:0] vip_mosi_word,
            input logic [31:0] dut_tx_word
        );
            bit [7:0]            exp_mosi[];
            bit [7:0]            exp_miso[];
            AvipMasterPayloadSeq m_seq;
            logic [31:0]         dut_rx_word;

            word_to_bytes(vip_mosi_word, n_bytes, exp_mosi);
            word_to_bytes(dut_tx_word,   n_bytes, exp_miso);

            // Nạp sẵn dữ liệu MISO vào TX_fifo của DUT Slave trước khi VIP Master kéo CS_in = 0
            apb_vif.write_ok(ADDR32_SPI_TXDATA, dut_tx_word);
            ctrl_vif.wait_pclk(2);

            m_seq = AvipMasterPayloadSeq::type_id::create("m_seq");
            m_seq.mosi_bytes = exp_mosi;
            m_seq.start(m_agent.spiMasterSequencer);

            ctrl_vif.wait_dut_slave_idle();
            apb_vif.read_ok(ADDR32_SPI_RXDATA, dut_rx_word);
            check_eq32({tag, " [DUT Slave RX_fifo]"}, dut_rx_word, vip_mosi_word);

            ctrl_vif.wait_vip_pclk(2);
            sb.verify_master_monitor(tag, exp_mosi, exp_miso);
        endtask

        // Chạy 1 phiên Chiều B Burst nhiều byte 8-bit liên tục (CS_in = 0 suốt gói)
        task automatic run_dir_b_burst8 (
            input string    tag,
            input bit [7:0] mosi_bytes[],
            input bit [7:0] dut_tx_bytes[]
        );
            int                  n;
            AvipMasterPayloadSeq m_seq;
            logic [31:0]         rd_word;
            int                  mismatch;

            n = mosi_bytes.size();
            for (int i = 0; i < n; i++) begin
                apb_vif.write_ok(ADDR32_SPI_TXDATA, {24'd0, dut_tx_bytes[i]});
            end
            ctrl_vif.wait_pclk(2);

            m_seq = AvipMasterPayloadSeq::type_id::create("m_seq");
            m_seq.mosi_bytes = mosi_bytes;
            m_seq.start(m_agent.spiMasterSequencer);

            ctrl_vif.wait_dut_slave_idle();
            mismatch = 0;
            for (int i = 0; i < n; i++) begin
                apb_vif.read_ok(ADDR32_SPI_RXDATA, rd_word);
                if (rd_word[7:0] !== mosi_bytes[i]) begin
                    mismatch++;
                    log_fail($sformatf("%s [DUT Slave RX byte[%0d]] act=0x%02h exp=0x%02h", tag, i, rd_word[7:0], mosi_bytes[i]));
                end
            end
            check_int({tag, " [DUT Slave RX burst match]"}, mismatch, 0);

            ctrl_vif.wait_vip_pclk(2);
            sb.verify_master_monitor(tag, mosi_bytes, dut_tx_bytes);
        endtask

        //----------------------------------------------------------------------
        // Trình tự thực thi chính của testcase UVM cho Mode (CPOL, CPHA)
        //----------------------------------------------------------------------
        virtual task run_phase(uvm_phase phase);
            string    mode_str;
            bit [7:0] d_tx[];
            bit [7:0] d_rx[];

            phase.raise_objection(this, get_type_name());
            reset_test_counters();

            mode_str = $sformatf("SPI MODE %0d (DUT CPOL=%0b, CPHA=%0b | VIP spiMode=%s)",
                                 {dut_cpol, dut_cpha}, dut_cpol, dut_cpha, s_cfg.spiMode.name());
            log_banner({"BUOC 2: UVM SPI AVIP INTEROP - ", mode_str});

            // 1. Reset DUT và đồng bộ CPOL trước khi nhả reset VIP
            ctrl_vif.start_reset_and_release_dut(dut_cpol, dut_cpha);
            apb_vif.reset_bus();
            cfg_dut(5'd7, 16'd8, 1'b1, 1'b0); // Khóa SCLK_out = dut_cpol khi SPI_EN = 0
            ctrl_vif.release_vip_reset(dut_cpol, dut_cpha);

            //==================================================================
            // PHAN A: DUT MASTER (APB_SPI_top, DIV=8) <-> UVM SpiSlaveAgent
            //==================================================================
            log_section({"PHAN A (DUT MASTER <-> VIP SLAVE) - ", mode_str});

            // A1: 8-bit Single Frame (4 mẫu kiểm thử biên)
            cfg_dut(5'd7, 16'd8, 1'b1, 1'b1);
            run_dir_a_single("A1_8B_0", 1, 32'h0000_00A5, 32'h0000_005A);
            run_dir_a_single("A1_8B_1", 1, 32'h0000_003C, 32'h0000_00C3);
            run_dir_a_single("A1_8B_2", 1, 32'h0000_00FF, 32'h0000_0000);
            run_dir_a_single("A1_8B_3", 1, 32'h0000_0081, 32'h0000_007E);

            // A2: 16-bit Single Frame
            cfg_dut(5'd15, 16'd8, 1'b1, 1'b1);
            run_dir_a_single("A2_16B_0", 2, 32'h0000_CAFE, 32'h0000_1234);
            run_dir_a_single("A2_16B_1", 2, 32'h0000_BEEF, 32'h0000_5678);

            // A3: 24-bit Single Frame
            cfg_dut(5'd23, 16'd8, 1'b1, 1'b1);
            run_dir_a_single("A3_24B_0", 3, 32'h00A1_B2C3, 32'h001A_2B3C);
            run_dir_a_single("A3_24B_1", 3, 32'h0080_55AA, 32'h007F_AA55);

            // A4: 32-bit Single Frame
            cfg_dut(5'd31, 16'd8, 1'b1, 1'b1);
            run_dir_a_single("A4_32B_0", 4, 32'hDEAD_BEEF, 32'hCAFE_BABE);
            run_dir_a_single("A4_32B_1", 4, 32'h0123_4567, 32'h89AB_CDEF);

            // A5: 8-Byte Continuous Burst (64-bit trong 1 xung CS_out[0]=0)
            cfg_dut(5'd7, 16'd8, 1'b1, 1'b1);
            d_tx = new[8];
            d_rx = new[8];
            for (int i = 0; i < 8; i++) begin
                d_tx[i] = 8'h10 + i[7:0];
                d_rx[i] = 8'hE0 - i[7:0];
            end
            run_dir_a_burst8("A5_BURST_64B", d_tx, d_rx);

            //==================================================================
            // PHAN B: UVM SpiMasterAgent (2.5 MHz) <-> DUT SLAVE (APB_SPI_top)
            //==================================================================
            log_section({"PHAN B (VIP MASTER <-> DUT SLAVE) - ", mode_str});

            // B1: 8-bit Single Frame
            cfg_dut(5'd7, 16'd8, 1'b0, 1'b1);
            run_dir_b_single("B1_8B_0", 1, 32'h0000_0096, 32'h0000_0069);
            run_dir_b_single("B1_8B_1", 1, 32'h0000_0055, 32'h0000_00AA);
            run_dir_b_single("B1_8B_2", 1, 32'h0000_000F, 32'h0000_00F0);
            run_dir_b_single("B1_8B_3", 1, 32'h0000_0083, 32'h0000_00C1);

            // B2: 16-bit Single Frame
            cfg_dut(5'd15, 16'd8, 1'b0, 1'b1);
            run_dir_b_single("B2_16B_0", 2, 32'h0000_1357, 32'h0000_2468);
            run_dir_b_single("B2_16B_1", 2, 32'h0000_ABCD, 32'h0000_EF01);

            // B3: 24-bit Single Frame
            cfg_dut(5'd23, 16'd8, 1'b0, 1'b1);
            run_dir_b_single("B3_24B_0", 3, 32'h0011_2233, 32'h0044_5566);
            run_dir_b_single("B3_24B_1", 3, 32'h00FE_DCBA, 32'h0098_7654);

            // B4: 32-bit Single Frame
            cfg_dut(5'd31, 16'd8, 1'b0, 1'b1);
            run_dir_b_single("B4_32B_0", 4, 32'hFACE_B00C, 32'h1234_5678);
            run_dir_b_single("B4_32B_1", 4, 32'hA5A5_5A5A, 32'h0F1E_2D3C);

            // B5: 8-Byte Continuous Burst (64-bit trong 1 xung CS_in=0)
            cfg_dut(5'd7, 16'd8, 1'b0, 1'b1);
            for (int i = 0; i < 8; i++) begin
                d_tx[i] = 8'hA0 + i[7:0]; // VIP Master MOSI
                d_rx[i] = 8'h30 + i[7:0]; // DUT Slave MISO
            end
            run_dir_b_burst8("B5_BURST_64B", d_tx, d_rx);

            ctrl_vif.wait_vip_pclk(2);
            print_final_summary({"UVM SPI AVIP INTEROP - ", mode_str});

            phase.drop_objection(this, get_type_name());
        endtask
    endclass : ApbSpiAvipBaseTest

    //--------------------------------------------------------------------------
    // 6. 4 lớp Test UVM tương ứng 4 chế độ chuẩn Motorola SPI (Mode 0..3)
    //--------------------------------------------------------------------------
    class ApbSpiAvipMode0Test extends ApbSpiAvipBaseTest;
        `uvm_component_utils(ApbSpiAvipMode0Test)
        function new(string name = "ApbSpiAvipMode0Test", uvm_component parent = null);
            super.new(name, parent);
            dut_cpol = 1'b0;
            dut_cpha = 1'b0;
        endfunction
    endclass : ApbSpiAvipMode0Test

    class ApbSpiAvipMode1Test extends ApbSpiAvipBaseTest;
        `uvm_component_utils(ApbSpiAvipMode1Test)
        function new(string name = "ApbSpiAvipMode1Test", uvm_component parent = null);
            super.new(name, parent);
            dut_cpol = 1'b0;
            dut_cpha = 1'b1;
        endfunction
    endclass : ApbSpiAvipMode1Test

    class ApbSpiAvipMode2Test extends ApbSpiAvipBaseTest;
        `uvm_component_utils(ApbSpiAvipMode2Test)
        function new(string name = "ApbSpiAvipMode2Test", uvm_component parent = null);
            super.new(name, parent);
            dut_cpol = 1'b1;
            dut_cpha = 1'b0;
        endfunction
    endclass : ApbSpiAvipMode2Test

    class ApbSpiAvipMode3Test extends ApbSpiAvipBaseTest;
        `uvm_component_utils(ApbSpiAvipMode3Test)
        function new(string name = "ApbSpiAvipMode3Test", uvm_component parent = null);
            super.new(name, parent);
            dut_cpol = 1'b1;
            dut_cpha = 1'b1;
        endfunction
    endclass : ApbSpiAvipMode3Test

endpackage : apb_spi_avip_pkg

`endif
