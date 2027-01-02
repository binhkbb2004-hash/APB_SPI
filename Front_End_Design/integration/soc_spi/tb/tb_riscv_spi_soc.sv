//==============================================================================
// File        : tb_riscv_spi_soc.sv
// Location    : Front_End_Design/integration/soc_spi/tb/
// Project     : APB-SPI Hardware IP - RISC-V MCU SoC Integration
// Description : System-level testbench simulating the integrated RISC-V SoC
//               (riscv_spi_soc_top) executing bare-metal RV32I_Zicsr firmware
//               (../fw/memfile.hex) to control APB_SPI_top across 4 tests:
//                 1) SPI Master Loopback (CS_out[1], 8-bit 4B burst + 32-bit)
//                 2) Real Microchip M25LC256 EEPROM Driver (CS_out[0], 5 ms tWC)
//                 3) Interrupt-Driven SPI & WFI Low-Power PMU Wakeup (spi_irq)
//                 4) APB PSLVERR -> RISC-V Load Access Fault Trap (mcause=5)
//               Simultaneously monitors 18 APB-SPI SVA checkers and Microchip
//               datasheet specify timing checks.
//==============================================================================

`timescale 1ns/1ps
`include "apb_spi_defs.vh"

module tb_riscv_spi_soc;

    import tb_pkg::*;

    //--------------------------------------------------------------------------
    // 1. Xung nhịp 50 MHz (T = 20 ns), Reset và tín hiệu nối ngoài SoC
    //--------------------------------------------------------------------------
    logic        clk_in;
    logic        rst_n;

    wire  [15:0] gpio_pad_out;
    wire  [15:0] gpio_pad_oe;

    wire         spi_sclk_out;
    wire  [3:0]  spi_cs_out;
    wire         spi_mosi_out;
    wire         spi_miso_in;
    wire         spi_miso_out;

    wire         spi_irq_obs;
    wire         clk_gated_obs;

    wire  [31:0] dbg_commit_pc;
    wire  [31:0] dbg_commit_instr;
    wire         dbg_wb_en;
    wire  [4:0]  dbg_wb_addr;
    wire  [31:0] dbg_wb_data;

    // Chân SO từ EEPROM Microchip M25LC256 (có pull-up PCB chống Hi-Z)
    wire         eeprom_so;
    pullup (eeprom_so);

    // MISO MUX cho bus SPI đa Slave:
    //   - CS_out[0] = 0 -> Microchip M25LC256 EEPROM
    //   - CS_out[1] = 0 -> Loopback phần cứng (MOSI_out -> MISO_in)
    assign spi_miso_in = (spi_cs_out[0] === 1'b0) ? eeprom_so    :
                         (spi_cs_out[1] === 1'b0) ? spi_mosi_out :
                                                    1'b1;

    // Tạo xung nhịp hệ thống 50 MHz
    initial begin
        clk_in = 1'b0;
        forever #(CLK_HALF_PERIOD) clk_in = ~clk_in;
    end

    //--------------------------------------------------------------------------
    // 2. Khởi tạo SoC RISC-V tích hợp APB_SPI_top và EEPROM Microchip M25LC256
    //--------------------------------------------------------------------------
    riscv_spi_soc_top #(
        .P_N_GPIO    (16),
        .P_INIT_FILE ("../fw/memfile.hex")
    ) u_soc (
        .clk_in           (clk_in),
        .rst_n            (rst_n),
        .irq_timer        (1'b0),
        .irq_soft         (1'b0),
        .gpio_pad_in      (16'h0000),
        .gpio_pad_out     (gpio_pad_out),
        .gpio_pad_oe      (gpio_pad_oe),
        .spi_sclk_out     (spi_sclk_out),
        .spi_cs_out       (spi_cs_out),
        .spi_mosi_out     (spi_mosi_out),
        .spi_miso_in      (spi_miso_in),
        .spi_sclk_in      (1'b0),
        .spi_cs_in        (1'b1),
        .spi_mosi_in      (1'b0),
        .spi_miso_out     (spi_miso_out),
        .spi_irq_obs      (spi_irq_obs),
        .clk_gated_obs    (clk_gated_obs),
        .dbg_commit_pc    (dbg_commit_pc),
        .dbg_commit_instr (dbg_commit_instr),
        .dbg_wb_en        (dbg_wb_en),
        .dbg_wb_addr      (dbg_wb_addr),
        .dbg_wb_data      (dbg_wb_data)
    );

    // EEPROM thương mại chính hãng Microchip M25LC256 gắn trên kênh CS_out[0]
    M25LC256 u_eeprom (
        .SI     (spi_mosi_out),
        .SO     (eeprom_so),
        .SCK    (spi_sclk_out),
        .CS_N   (spi_cs_out[0]),
        .WP_N   (1'b1),
        .HOLD_N (1'b1),
        .RESET  (~rst_n)
    );

    //--------------------------------------------------------------------------
    // 3. Binding 18 SVA Checkers lên khối APB_SPI_top bên trong SoC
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
        .rx_empty        (u_apb_interface.w_rx_empty),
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
    // 4. Giám sát phần cứng theo thời gian thực (WFI sleep cycles & GPIO progress)
    //--------------------------------------------------------------------------
    int          wfi_sleep_cycles;
    int          spi_irq_rise_cnt;
    int          pslverr_seen_cnt;
    logic [15:0] prev_gpio;
    logic        prev_irq;
    logic [31:0] eeprom_word_0020_obs;

    always @(posedge clk_in or negedge rst_n) begin
        if (!rst_n) begin
            wfi_sleep_cycles     <= 0;
            spi_irq_rise_cnt     <= 0;
            pslverr_seen_cnt     <= 0;
            prev_gpio            <= 16'h0000;
            prev_irq             <= 1'b0;
            eeprom_word_0020_obs <= 32'h0000_0000;
        end else begin
            // Quan sát trực tiếp 4 byte EEPROM tại địa chỉ 0x0020..0x0023 lên waveform
            eeprom_word_0020_obs <= {u_eeprom.MemoryBlock[15'h0020],
                                     u_eeprom.MemoryBlock[15'h0021],
                                     u_eeprom.MemoryBlock[15'h0022],
                                     u_eeprom.MemoryBlock[15'h0023]};

            // Đếm số chu kỳ CPU thực sự ở trạng thái ngủ WFI (PMU sleep_state == 1)
            if (u_soc.u_pmu.sleep_state === 1'b1) begin
                wfi_sleep_cycles <= wfi_sleep_cycles + 1;
            end

            // Đếm số lần spi_irq kích hoạt lên mức cao
            prev_irq <= spi_irq_obs;
            if (spi_irq_obs && !prev_irq) begin
                spi_irq_rise_cnt <= spi_irq_rise_cnt + 1;
                log_info("Phat hien canh len spi_irq -> gui MEIP & danh thuc PMU");
            end

            // Đếm số lần APB_SPI_top phát PSLVERR=1 hợp lệ ở pha ACCESS
            if (u_soc.psel_spi_s && u_soc.penable && u_soc.pslverr_spi) begin
                pslverr_seen_cnt <= pslverr_seen_cnt + 1;
                log_info($sformatf("Phat hien APB PSLVERR=1 tai PADDR=0x%08h (PWRITE=%b)",
                                   u_soc.paddr, u_soc.pwrite));
            end

            // In tiến trình firmware qua chân gpio_pad_out
            if (gpio_pad_out !== prev_gpio) begin
                prev_gpio <= gpio_pad_out;
                if ((gpio_pad_out & 16'h0001) && !(prev_gpio & 16'h0001))
                    log_info("[MCU FW] TEST 1 PASS: SPI Master Loopback (8-bit Burst + 32-bit)");
                if ((gpio_pad_out & 16'h0002) && !(prev_gpio & 16'h0002))
                    log_info("[MCU FW] TEST 2 PASS: Microchip M25LC256 EEPROM Write/Poll/Read");
                if ((gpio_pad_out & 16'h0004) && !(prev_gpio & 16'h0004))
                    log_info("[MCU FW] TEST 3 PASS: Interrupt-Driven SPI & WFI PMU Wakeup");
                if ((gpio_pad_out & 16'h0008) && !(prev_gpio & 16'h0008))
                    log_info("[MCU FW] TEST 4 PASS: APB PSLVERR -> RISC-V Load Access Fault Trap");
            end
        end
    end

    //--------------------------------------------------------------------------
    // 5. Kịch bản điều phối mô phỏng SoC và tự kiểm tra (Self-Checking)
    //--------------------------------------------------------------------------
    initial begin
        bit          done_flag;
        int          wait_us;
        logic [31:0] ee_word;
        logic [31:0] dmem_t1, dmem_t2, dmem_t3, dmem_t4, dmem_sig;

        $timeformat(-9, 0, "", 0);
        reset_test_counters();
        g_verbose = 1'b1;

        log_banner("CONG VIEC 2: TICH HOP APB_SPI_TOP VAO MCU RISC-V RV32I_Zicsr_Zmmul");

        // Giữ reset 5 chu kỳ PCLK rồi nhả đồng bộ (lệch 3 ns khớp SVA #1b)
        rst_n = 1'b0;
        repeat (5) @(posedge clk_in);
        #3;
        rst_n = 1'b1;
        log_info("Da nha reset SoC, CPU RISC-V bat dau thuc thi firmware ../fw/memfile.hex");

        // Chờ firmware hoàn tất cả 4 kịch bản (bao gồm tWC = 5 ms của M25LC256, timeout 15 ms)
        done_flag = 1'b0;
        wait_us   = 0;
        while ((!done_flag) && (wait_us < 15000)) begin
            #1000; // 1 us
            wait_us++;
            if ((gpio_pad_out[15:12] === 4'hA) || (gpio_pad_out[15:12] === 4'hE)) begin
                done_flag = 1'b1;
            end
        end

        // Chờ thêm 20 chu kỳ để lệnh lưu DMEM cuối cùng hoàn tất
        repeat (20) @(posedge clk_in);

        log_section("KIEM TRA KET QUA TICH HOP HE THONG SoC");

        check_cond("SoC Firmware hoan tat truoc timeout 15 ms", done_flag,
                   $sformatf("thoi gian chay = %0d us, GPIO_OUT = 0x%04h", wait_us, gpio_pad_out));

        // 1. Kiểm tra chữ ký đầu ra GPIO (0xA00F = hoàn tất & 4/4 PASS)
        check_eq16("GPIO_OE toan bo 16 chan la ngo ra", gpio_pad_oe, 16'hFFFF);
        check_eq16("GPIO_OUT chu ky hoan tat (0xA00F = 4/4 TEST PASS)", gpio_pad_out, 16'hA00F);

        // 2. Kiểm tra trực tiếp dữ liệu trong bộ nhớ EEPROM thực Microchip M25LC256
        ee_word = {u_eeprom.MemoryBlock[15'h0020],
                   u_eeprom.MemoryBlock[15'h0021],
                   u_eeprom.MemoryBlock[15'h0022],
                   u_eeprom.MemoryBlock[15'h0023]};
        check_eq32("M25LC256 MemoryBlock[0x0020..0x0023] == 0x11223344", ee_word, 32'h1122_3344);

        // 3. Kiểm tra bằng chứng thực thi trong DMEM của MCU (0x1F00..0x1F10 -> word 0x7C0..0x7C4)
        dmem_t1  = u_soc.u_dmem.mem[11'h7C0];
        dmem_t2  = u_soc.u_dmem.mem[11'h7C1];
        dmem_t3  = u_soc.u_dmem.mem[11'h7C2];
        dmem_t4  = u_soc.u_dmem.mem[11'h7C3];
        dmem_sig = u_soc.u_dmem.mem[11'h7C4];

        check_eq32("DMEM[0x1F00] Test 1 (32-bit Loopback RX)",    dmem_t1,  32'hDEAD_BEEF);
        check_eq32("DMEM[0x1F04] Test 2 (M25LC256 READ 4B)",      dmem_t2,  32'h1122_3344);
        check_eq32("DMEM[0x1F08] Test 3 (ISR RXDATA 16-bit)",     dmem_t3,  32'h0000_CAFE);
        check_eq32("DMEM[0x1F0C] Test 4 (Trap mtval PSLVERR)",    dmem_t4,  32'h4000_100C);
        check_eq32("DMEM[0x1F10] Chu ky firmware cuoi cung",      dmem_sig, 32'h0000_A00F);

        // 4. Kiểm tra phần cứng PMU WFI sleep, ngắt spi_irq và APB PSLVERR thực sự đã xảy ra
        check_cond("PMU da ngat xung clk_gated khi CPU vao WFI (> 50 chu ky)",
                   (wfi_sleep_cycles > 50),
                   $sformatf("wfi_sleep_cycles = %0d chu ky", wfi_sleep_cycles));
        check_cond("spi_irq da kich hoat it nhat 1 lan de danh thuc CPU",
                   (spi_irq_rise_cnt >= 1),
                   $sformatf("spi_irq_rise_cnt = %0d", spi_irq_rise_cnt));
        check_int("So lan phat hien APB PSLVERR=1 (Test 4)", pslverr_seen_cnt, 1);

        print_final_summary("RISC-V RV32I SoC + APB_SPI_TOP + M25LC256 INTEGRATION");

        if ($test$plusargs("GUI")) begin
            $stop;
        end else begin
            $finish;
        end
    end

endmodule : tb_riscv_spi_soc
