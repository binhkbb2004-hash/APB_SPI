#==============================================================================
# File        : cov_exclude.do
# Location    : Code/sim/scripts/
# Description : Documented exclusions for structurally unreachable defensive
#               RTL branches/defaults, FEC expression rows, and constant-tied
#               toggle nodes in APB-SPI IP
# Version     : 01/01/27
#==============================================================================

# 1. shift_reg.v (dòng 74-75): nhánh (load_en && sample_en)
#    Lý do: spi_fsm chỉ phát load_en ở M_SETUP/S_IDLE/M_DONE/S_DONE hoặc tại
#    sườn trail (CPHA=0), trong khi sample_en (CPHA=0) chỉ phát tại sườn lead
#    -> hai tín hiệu loại trừ lẫn nhau về mặt cấu trúc.
coverage exclude -du work.shift_reg -linerange 74-75

# 2. master_fsm.v (dòng 132-134): nhánh default của case (m_state)
#    Lý do: m_state 2-bit đã liệt kê đủ 4 trạng thái (M_IDLE, M_SETUP,
#    M_TRANSFER, M_DONE), không tồn tại trạng thái thứ 5.
coverage exclude -du work.master_fsm -linerange 132-134

# 3. slave_fsm.v (dòng 118-120): nhánh default của case (s_state)
#    Lý do: s_state dùng 3 trạng thái hợp lệ (S_IDLE, S_TRANSFER, S_DONE),
#    mã 2'b11 không có đường chuyển tới.
coverage exclude -du work.slave_fsm -linerange 118-120

# 4. slave_select.v (dòng 47): nhánh default của case (CS_SEL)
#    Lý do: CS_SEL 2-bit đã liệt kê đủ 4 giá trị (2'b00..2'b11).
coverage exclude -du work.slave_select -linerange 47-47

# 5. master_fsm.v (dòng 194, FEC Row 4): m_tx_pop = m_load_en && (!tx_empty)
#    Lý do: mọi điều kiện kích m_load_en = 1 (vào M_SETUP, Burst CPHA=0,
#    M_DONE CPHA=1) đều đã đảm bảo tx_empty = 0; tổ hợp (m_load_en=1, tx_empty=1)
#    không thể xảy ra trong hệ thống.
coverage exclude -du work.master_fsm -fecexprrow 194 4 -item 1 -comment "Defensive guard: tx_empty is structurally 0 whenever m_load_en=1"

# 6. slave_fsm.v (dòng 161, FEC Row 7): s_load_en, target (s_state == 1)_0
#    Lý do: điều kiện ~(s_state==0) && ~(s_state==2) kết hợp
#    (s_state!=1) đòi hỏi trạng thái bất hợp lệ s_state == 2'b11.
coverage exclude -du work.slave_fsm -fecexprrow 161 7 -item 1 -comment "Unreachable state 2'b11 in 3-state slave_fsm"

# 7. APB_decoder.v (dòng 67): Toggle tín hiệu PREADY (2 bin)
#    Lý do: Kiến trúc Zero Wait-State AMBA 3 APB gán cứng assign PREADY = 1'b1
coverage exclude -scope /tb_top/u_dut                               -togglenode PREADY -comment "Zero Wait-State APB: PREADY is structurally hardwired to 1'b1"
coverage exclude -scope /tb_top/u_dut/u_apb_interface               -togglenode PREADY -comment "Zero Wait-State APB: PREADY is structurally hardwired to 1'b1"
coverage exclude -scope /tb_top/u_dut/u_apb_interface/u_apb_decoder -togglenode PREADY -comment "Zero Wait-State APB: PREADY is structurally hardwired to 1'b1"

# 8. register_bank.v (dòng 142-173): Toggle 16 bit cao reg_rdata[31:16] & w_reg_rdata[31:16] (64 bin)
#    Lý do: Cả 3 thanh ghi trong register_bank (SPI_CTRL[13:0], SPI_STATUS[5:0],
#    SPI_BAUD[15:0]) và nhánh default đều gán cứng 16 bit cao [31:16] = 16'd0 (vùng Reserved đọc trả về 0).
for {set i 16} {$i <= 31} {incr i} {
    coverage exclude -scope /tb_top/u_dut/u_apb_interface/u_register_bank -togglenode "reg_rdata\[$i\]"   -comment "Reserved upper bits [31:16] of register_bank read bus are hardwired to 16'd0"
    coverage exclude -scope /tb_top/u_dut/u_apb_interface                 -togglenode "w_reg_rdata\[$i\]" -comment "Reserved upper bits [31:16] of register_bank read bus are hardwired to 16'd0"
    coverage exclude -scope /tb_top/u_dut/u_apb_interface/u_apb_decoder   -togglenode "reg_rdata\[$i\]"   -comment "Reserved upper bits [31:16] of register_bank read bus are hardwired to 16'd0"
}