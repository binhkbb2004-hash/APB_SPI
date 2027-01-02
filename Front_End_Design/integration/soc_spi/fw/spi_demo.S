//==============================================================================
// File        : spi_demo.S
// Location    : Front_End_Design/integration/soc_spi/fw/
// Project     : APB-SPI Hardware IP - RISC-V MCU SoC Firmware
// Description : Bare-metal RISC-V RV32I_Zicsr firmware running on riscv_core_top
//               to control APB_SPI_top (0x4000_1000) and report pass/fail status
//               via APB GPIO (0x4000_0000).
//
// Test Suite Executed by MCU Firmware:
//   TEST 1 (GPIO[0]) : SPI Master Loopback (CS_out[1], Mode 0, DIV=4)
//                      - 4-byte 8-bit continuous burst (0xA5, 0x5A, 0x3C, 0xC3)
//                      - 32-bit single frame (0xDEAD_BEEF)
//   TEST 2 (GPIO[1]) : Real Microchip M25LC256 EEPROM Driver (CS_out[0], Mode 0, DIV=8)
//                      - WREN (0x06) -> RDSR (0x05) check WEL=1
//                      - 4-byte WRITE (0x02) @ 0x0020 (0x11, 0x22, 0x33, 0x44)
//                      - Real WIP polling via RDSR across tWC = 5 ms
//                      - 4-byte READ (0x03) @ 0x0020 & full byte verification
//   TEST 3 (GPIO[2]) : Interrupt-Driven SPI & WFI Low-Power Wakeup (CS_out[1])
//                      - Enable RX_INT_EN=1, push 16-bit 0xCAFE, execute WFI
//                      - spi_irq wakes PMU -> MEIP ISR (mcause=0x8000_000B)
//                      - ISR reads SPI_RXDATA (0xCAFE), clears IRQ, MRET
//   TEST 4 (GPIO[3]) : APB Bus Error (PSLVERR -> RISC-V Load Access Fault)
//                      - Intentional illegal LW from write-only SPI_TXDATA (0x4000_100C)
//                      - Trap handler verifies mcause=5, mtval=0x4000_100C, skips & MRET
//
// Final GPIO_OUT Signature:
//   - 0xA00F : ALL 4 TESTS PASSED!
//   - 0xE00x : FAIL (low nibble x shows which tests passed)
//==============================================================================

//------------------------------------------------------------------------------
// MMIO Register Constants
//------------------------------------------------------------------------------
.equ GPIO_BASE,      0x40000000
.equ GPIO_DIR,       0x00
.equ GPIO_OUT,       0x04

.equ SPI_BASE,       0x40001000
.equ SPI_CTRL,       0x00
.equ SPI_STATUS,     0x04
.equ SPI_BAUD,       0x08
.equ SPI_TXDATA,     0x0C
.equ SPI_RXDATA,     0x10

// SPI_CTRL presets (CLK_GATE_EN=1, ROLE=1 Master, Mode 0: CPOL=0, CPHA=0)
.equ CTRL_LB_8B_DIS,  0x0E4A   // DATA_LEN=7,  CS_SEL=1 (loopback), SPI_EN=0
.equ CTRL_LB_8B_EN,   0x0E4B   // DATA_LEN=7,  CS_SEL=1 (loopback), SPI_EN=1
.equ CTRL_LB_32B_DIS, 0x3E4A   // DATA_LEN=31, CS_SEL=1 (loopback), SPI_EN=0
.equ CTRL_LB_32B_EN,  0x3E4B   // DATA_LEN=31, CS_SEL=1 (loopback), SPI_EN=1
.equ CTRL_EE_8B_DIS,  0x0E48   // DATA_LEN=7,  CS_SEL=0 (M25LC256), SPI_EN=0
.equ CTRL_EE_8B_EN,   0x0E49   // DATA_LEN=7,  CS_SEL=0 (M25LC256), SPI_EN=1
.equ CTRL_LB_16B_IRQ_DIS, 0x1ECA // DATA_LEN=15, RX_INT=1, CS_SEL=1, SPI_EN=0
.equ CTRL_LB_16B_IRQ_EN,  0x1ECB // DATA_LEN=15, RX_INT=1, CS_SEL=1, SPI_EN=1

// SPI_STATUS bit masks
.equ MASK_SPI_BUSY,  0x10      // bit 4

// Microchip M25LC256 opcodes
.equ EE_CMD_WRITE,   0x02
.equ EE_CMD_READ,    0x03
.equ EE_CMD_RDSR,    0x05
.equ EE_CMD_WREN,    0x06

// DMEM breadcrumb base (top of 8 KB DMEM, well clear of code)
.equ DMEM_LOG_BASE,  0x00001F00

// Register allocation across main & ISR:
//   s0  = GPIO_BASE (0x4000_0000)
//   s1  = SPI_BASE  (0x4000_1000)
//   s2  = DMEM_LOG_BASE (0x0000_1F00)
//   s5  = ISR_IRQ_FLAG (set to 1 by MEIP ISR)
//   s6  = ISR_RX_DATA  (SPI_RXDATA captured by MEIP ISR)
//   s7  = ISR_MTVAL    (mtval captured by sync trap handler)
//   s8  = ISR_MCAUSE   (mcause captured by trap handler)
//   s9  = ISR_TRAP_FLAG (set to 1 by sync trap handler)
//   s10 = PASS_MASK (bits [3:0] = Tests 1..4)
//   s11 = FAIL_COUNT

//==============================================================================
// Reset Entry Point (PC = 0x0000_0000)
//==============================================================================
_start:
    // Khởi tạo con trỏ MMIO và biến trạng thái
    li   s0, GPIO_BASE
    li   s1, SPI_BASE
    li   s2, DMEM_LOG_BASE
    li   sp, 0x00001E00          // Stack tại gần cuối DMEM 8 KB

    li   s5, 0
    li   s6, 0
    li   s7, 0
    li   s8, 0
    li   s9, 0
    li   s10, 0
    li   s11, 0

    // Cấu hình 16 chân GPIO làm ngõ ra và xóa về 0x0000
    li   t0, 0xFFFF
    sw   t0, GPIO_DIR(s0)
    sw   x0, GPIO_OUT(s0)

    // Cài đặt địa chỉ bảng vector ngắt/ngoại lệ mtvec = trap_handler
    la   t0, trap_handler
    csrw mtvec, t0

//==============================================================================
// TEST 1: SPI Master External Loopback (CS_out[1], Mode 0, DIV=4)
//         1a) 4-byte 8-bit continuous burst: 0xA5, 0x5A, 0x3C, 0xC3
//         1b) 32-bit single frame: 0xDEAD_BEEF
//==============================================================================
test1_loopback:
    // 1a) Cấu hình 8-bit Master Mode 0, CS_SEL=1 (loopback), DIVISOR=4 (6.25 MHz)
    li   t0, CTRL_LB_8B_DIS
    sw   t0, SPI_CTRL(s1)
    li   t0, 4
    sw   t0, SPI_BAUD(s1)
    li   t0, CTRL_LB_8B_EN
    sw   t0, SPI_CTRL(s1)

    // Nạp 4 byte liên tiếp vào TX_fifo -> phát 1 burst 32-bit liên tục
    li   t0, 0xA5
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x5A
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x3C
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0xC3
    sw   t0, SPI_TXDATA(s1)
    nop                          // Tránh branch/call vào EX khi APB đang bus_stall
    call spi_wait_idle

    // Đọc và kiểm tra cả 4 byte từ RX_fifo
    lw   t1, SPI_RXDATA(s1)
    li   t2, 0xA5
    bne  t1, t2, test1_fail

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x5A
    bne  t1, t2, test1_fail

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x3C
    bne  t1, t2, test1_fail

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0xC3
    bne  t1, t2, test1_fail

    // 1b) Chuyển sang khung 32-bit (DATA_LEN=31), gửi 0xDEAD_BEEF
    li   t0, CTRL_LB_32B_DIS
    sw   t0, SPI_CTRL(s1)
    li   t0, CTRL_LB_32B_EN
    sw   t0, SPI_CTRL(s1)

    li   t0, 0xDEADBEEF
    sw   t0, SPI_TXDATA(s1)
    nop
    call spi_wait_idle

    lw   t1, SPI_RXDATA(s1)
    sw   t1, 0(s2)               // Lưu breadcrumb vào DMEM[0x1F00]
    bne  t1, t0, test1_fail

    // Test 1 PASS -> đặt cờ GPIO[0]
    ori  s10, s10, 0x01
    sw   s10, GPIO_OUT(s0)
    nop
    j    test2_eeprom

test1_fail:
    addi s11, s11, 1

//==============================================================================
// TEST 2: MCU điều khiển EEPROM thương mại Microchip M25LC256 (CS_out[0])
//         Mode 0, DIVISOR = 8 (3.125 MHz -> thỏa 100% specify timing checks)
//         WREN -> RDSR(WEL=1) -> WRITE 4B @ 0x0020 -> Poll WIP -> READ 4B
//==============================================================================
test2_eeprom:
    li   t0, CTRL_EE_8B_DIS
    sw   t0, SPI_CTRL(s1)
    li   t0, 8
    sw   t0, SPI_BAUD(s1)
    li   t0, CTRL_EE_8B_EN
    sw   t0, SPI_CTRL(s1)

    // Bước 2.1: Gửi WREN (0x06)
    li   t0, EE_CMD_WREN
    sw   t0, SPI_TXDATA(s1)
    nop
    call spi_wait_idle
    lw   x0, SPI_RXDATA(s1)      // Bỏ byte dummy RX
    nop

    // Bước 2.2: Gửi RDSR (0x05 + 0xFF) kiểm tra WEL = 1 (SR == 0x02)
    call eeprom_rdsr             // Kết quả trả về trong a0
    li   t2, 0x02
    bne  a0, t2, test2_fail

    // Bước 2.3: Ghi cụm 4 byte (0x11, 0x22, 0x33, 0x44) tại địa chỉ 0x0020
    li   t0, EE_CMD_WRITE
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x00                // Addr[15:8]
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x20                // Addr[7:0]
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x11
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x22
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x33
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x44
    sw   t0, SPI_TXDATA(s1)
    nop
    call spi_wait_idle

    // Rút bỏ 7 byte dummy trong RX_fifo
    li   t3, 7
t2_drain_wr:
    lw   x0, SPI_RXDATA(s1)
    addi t3, t3, -1
    bnez t3, t2_drain_wr

    // Bước 2.4: Đọc RDSR xác nhận WIP == 1 (EEPROM đã vào chu kỳ ghi tWC = 5 ms)
    li   a0, 50
    call delay_loops
    call eeprom_rdsr
    andi t1, a0, 0x01
    beqz t1, test2_fail          // WIP phải bằng 1 ngay sau lệnh WRITE

    // Polling RDSR định kỳ (~200 us/lần) đến khi WIP == 0
t2_poll_wip:
    li   a0, 2500
    call delay_loops
    call eeprom_rdsr
    andi t1, a0, 0x01
    bnez t1, t2_poll_wip

    // Sau tWC, WEL cũng phải tự xóa về 0 (a0 == 0x00)
    bnez a0, test2_fail

    // Bước 2.5: Đọc lại 4 byte từ địa chỉ 0x0020 bằng lệnh READ (0x03)
    li   t0, EE_CMD_READ
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x00
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0x20
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0xFF
    sw   t0, SPI_TXDATA(s1)
    sw   t0, SPI_TXDATA(s1)
    sw   t0, SPI_TXDATA(s1)
    sw   t0, SPI_TXDATA(s1)
    nop
    call spi_wait_idle

    // Bỏ 3 byte dummy ứng với CMD + ADDR_H + ADDR_L
    lw   x0, SPI_RXDATA(s1)
    lw   x0, SPI_RXDATA(s1)
    lw   x0, SPI_RXDATA(s1)

    // Đọc và ghép 4 byte dữ liệu đọc được thành từ 32-bit 0x11223344
    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x11
    bne  t1, t2, test2_fail
    slli t4, t1, 24

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x22
    bne  t1, t2, test2_fail
    slli t1, t1, 16
    or   t4, t4, t1

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x33
    bne  t1, t2, test2_fail
    slli t1, t1, 8
    or   t4, t4, t1

    lw   t1, SPI_RXDATA(s1)
    li   t2, 0x44
    bne  t1, t2, test2_fail
    or   t4, t4, t1

    sw   t4, 4(s2)               // Lưu 0x11223344 vào DMEM[0x1F04]

    // Test 2 PASS -> đặt cờ GPIO[1]
    ori  s10, s10, 0x02
    sw   s10, GPIO_OUT(s0)
    nop
    j    test3_irq_wfi

test2_fail:
    addi s11, s11, 1

//==============================================================================
// TEST 3: Truyền SPI theo ngắt & đánh thức ngủ WFI (spi_irq -> PMU -> MEIP ISR)
//         16-bit loopback (0xCAFE), RX_INT_EN = 1
//==============================================================================
test3_irq_wfi:
    li   t0, CTRL_LB_16B_IRQ_DIS
    sw   t0, SPI_CTRL(s1)
    li   t0, 8
    sw   t0, SPI_BAUD(s1)
    li   t0, CTRL_LB_16B_IRQ_EN
    sw   t0, SPI_CTRL(s1)

    // Xóa cờ ISR, bật MEIE (bit 11 của mie) và MIE toàn cục (bit 3 của mstatus)
    li   s5, 0
    li   s6, 0
    li   s8, 0
    li   t0, 0x800
    csrs mie, t0
    csrsi mstatus, 8

    // Khởi phát truyền khung 16-bit 0xCAFE rồi đưa CPU vào ngủ tiết kiệm điện WFI
    li   t0, 0xCAFE
    sw   t0, SPI_TXDATA(s1)
    wfi
    nop
    nop
    nop

    // Khi thức dậy và quay về từ ISR qua MRET: tắt ngắt toàn cục và kiểm tra kết quả
    csrci mstatus, 8
    li   t0, 0x800
    csrc mie, t0

    // Xác nhận ISR đã thực thi (s5 == 1), đúng mã MEIP (0x8000000B) và đúng 0xCAFE
    li   t1, 1
    bne  s5, t1, test3_fail

    li   t1, 0x8000000B
    bne  s8, t1, test3_fail

    li   t1, 0xCAFE
    bne  s6, t1, test3_fail

    sw   s6, 8(s2)               // Lưu 0x0000CAFE vào DMEM[0x1F08]

    // Test 3 PASS -> đặt cờ GPIO[2]
    ori  s10, s10, 0x04
    sw   s10, GPIO_OUT(s0)
    nop
    j    test4_pslverr_trap

test3_fail:
    addi s11, s11, 1

//==============================================================================
// TEST 4: Xác minh đường báo lỗi APB PSLVERR -> RISC-V Load Access Fault Trap
//         Cố tình đọc thanh ghi chỉ-ghi SPI_TXDATA (0x4000_100C) -> mcause = 5
//==============================================================================
test4_pslverr_trap:
    li   s7, 0
    li   s8, 0
    li   s9, 0

    // Lệnh đọc cố tình gây lỗi APB (SPI_TXDATA là Write-Only -> PSLVERR = 1)
    lw   t0, SPI_TXDATA(s1)
    nop
    nop

    // Kiểm tra trap handler đã bắt đúng Load Access Fault (mcause=5, mtval=0x4000100C)
    li   t1, 1
    bne  s9, t1, test4_fail

    li   t1, 5
    bne  s8, t1, test4_fail

    li   t1, 0x4000100C
    bne  s7, t1, test4_fail

    sw   s7, 12(s2)              // Lưu 0x4000100C vào DMEM[0x1F0C]

    // Test 4 PASS -> đặt cờ GPIO[3]
    ori  s10, s10, 0x08
    sw   s10, GPIO_OUT(s0)
    nop
    j    all_done

test4_fail:
    addi s11, s11, 1

//==============================================================================
// Kết thúc: Xuất chữ ký cuối cùng lên GPIO_OUT (0xA00F = PASS, 0xE00x = FAIL)
//==============================================================================
all_done:
    bnez s11, report_fail
    li   t0, 0xA000
    or   t0, t0, s10
    sw   t0, GPIO_OUT(s0)
    sw   t0, 16(s2)              // DMEM[0x1F10] = 0x0000A00F
    j    halt_loop

report_fail:
    li   t0, 0xE000
    or   t0, t0, s10
    sw   t0, GPIO_OUT(s0)
    sw   t0, 16(s2)

halt_loop:
    j    halt_loop

//==============================================================================
// Chương trình con dùng chung
//==============================================================================
// Chờ SPI_BUSY (SPI_STATUS[4]) == 0
spi_wait_idle:
    lw   t6, SPI_STATUS(s1)
    andi t6, t6, MASK_SPI_BUSY
    bnez t6, spi_wait_idle
    ret

// Đọc thanh ghi trạng thái M25LC256 (RDSR 0x05 + 0xFF) -> trả về a0
eeprom_rdsr:
    addi sp, sp, -4
    sw   ra, 0(sp)

    li   t0, EE_CMD_RDSR
    sw   t0, SPI_TXDATA(s1)
    li   t0, 0xFF
    sw   t0, SPI_TXDATA(s1)
    nop
    call spi_wait_idle

    lw   x0, SPI_RXDATA(s1)      // Bỏ byte dummy đầu
    lw   a0, SPI_RXDATA(s1)      // Byte trạng thái thực của EEPROM

    lw   ra, 0(sp)
    addi sp, sp, 4
    ret

// Vòng lặp tạo trễ đơn giản (a0 = số vòng lặp)
delay_loops:
    addi a0, a0, -1
    bnez a0, delay_loops
    ret

//==============================================================================
// Trình phục vụ ngắt & ngoại lệ M-mode (mtvec)
//==============================================================================
trap_handler:
    csrr s8, mcause              // Lưu mcause vào s8
    blt  s8, x0, handle_ext_irq  // Bit[31] == 1 -> Ngắt bất đồng bộ (IRQ)

handle_sync_exc:
    csrr s7, mtval               // Lưu địa chỉ gây lỗi (0x4000_100C)
    csrr t5, mepc
    addi t5, t5, 4               // Bỏ qua lệnh LW gây lỗi để quay về lệnh kế tiếp
    csrw mepc, t5
    li   s9, 1                   // Đánh dấu đã xử lý xong ngoại lệ đồng bộ
    nop
    mret

handle_ext_irq:
    lw   s6, SPI_RXDATA(s1)      // Đọc RX_fifo (0xCAFE) -> tự động xóa spi_irq về 0
    li   s5, 1                   // Đánh dấu đã phục vụ xong ngắt SPI
    nop
    mret
