//==============================================================================
// File        : apb_spi_defs.vh
// Location    : Back_End_Design/physical_design/rtl/inc/
// Project     : APB-SPI Hardware IP
// Description : Shared macros and constant definitions for APB-SPI IP Core
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

`ifndef APB_SPI_DEFS_VH
`define APB_SPI_DEFS_VH

//------------------------------------------------------------------------------
// 1. APB Register Offset Addresses (PADDR[7:0])
//------------------------------------------------------------------------------
`define ADDR_SPI_CTRL       8'h00   // R/W   : Control Register
`define ADDR_SPI_STATUS     8'h04   // R/W1C : Status Register
`define ADDR_SPI_BAUD       8'h08   // R/W   : Baud Rate Divisor Register
`define ADDR_SPI_TXDATA     8'h0C   // WO    : Transmit Data Register (TX_fifo)
`define ADDR_SPI_RXDATA     8'h10   // RO    : Receive Data Register (RX_fifo)

//------------------------------------------------------------------------------
// 2. SPI_CTRL Register (Offset 0x00) Bit Positions & Reset Defaults
//------------------------------------------------------------------------------
`define CTRL_SPI_EN_BIT     0
`define CTRL_CS_SEL_LSB     1
`define CTRL_CS_SEL_MSB     2
`define CTRL_ROLE_BIT       3
`define CTRL_CPOL_BIT       4
`define CTRL_CPHA_BIT       5
`define CTRL_CLK_GATE_BIT   6
`define CTRL_RX_INT_BIT     7
`define CTRL_TX_INT_BIT     8
`define CTRL_DATA_LEN_LSB   9
`define CTRL_DATA_LEN_MSB   13

`define RST_SPI_EN          1'b0    // IP disabled after reset
`define RST_CS_SEL          2'b00   // Default Slave 0
`define RST_ROLE            1'b1    // Default Master mode
`define RST_CPOL            1'b0    // Default SCLK idle low
`define RST_CPHA            1'b0    // Default sample leading, shift trailing
`define RST_CLK_GATE_EN     1'b1    // Clock enabled to SPI_Core after reset
`define RST_RX_INT_EN       1'b0    // RX interrupt masked
`define RST_TX_INT_EN       1'b0    // TX interrupt masked
`define RST_DATA_LEN        5'h0F   // Default 16-bit frame (N-1 encoding)

// Combined reset value of SPI_CTRL = 32'h0000_1E48
`define RST_SPI_CTRL_VAL    32'h0000_1E48

//------------------------------------------------------------------------------
// 3. SPI_STATUS Register (Offset 0x04) Bit Positions
//------------------------------------------------------------------------------
`define STAT_TX_EMPTY_BIT   0       // RO
`define STAT_TX_FULL_BIT    1       // RO
`define STAT_RX_EMPTY_BIT   2       // RO
`define STAT_RX_FULL_BIT    3       // RO
`define STAT_SPI_BUSY_BIT   4       // RO
`define STAT_RX_OVR_BIT     5       // R/W1C

//------------------------------------------------------------------------------
// 4. SPI_BAUD Register (Offset 0x08) & Baud Generator Constraints
//------------------------------------------------------------------------------
`define BAUD_DIV_WIDTH      16
`define BAUD_DIV_MIN        16'd4       // Minimum clamped divisor
`define RST_DIVISOR         16'h0004    // Reset default divisor

//------------------------------------------------------------------------------
// 5. FIFO Configuration (Synchronous 16 x 32-bit FWFT)
//------------------------------------------------------------------------------
`define FIFO_DEPTH          16
`define FIFO_DATA_WIDTH     32
`define FIFO_ADDR_WIDTH     4           // log2(16)
`define FIFO_PTR_WIDTH      5           // ADDR_WIDTH + 1 wrap bit

//------------------------------------------------------------------------------
// 6. Chip Select (CS_out[3:0]) 1-Cold Active-Low Encoding
//------------------------------------------------------------------------------
`define CS_OUT_IDLE         4'b1111     // All slaves deselected
`define CS_OUT_SLAVE0       4'b1110     // CS_SEL == 2'b00
`define CS_OUT_SLAVE1       4'b1101     // CS_SEL == 2'b01
`define CS_OUT_SLAVE2       4'b1011     // CS_SEL == 2'b10
`define CS_OUT_SLAVE3       4'b0111     // CS_SEL == 2'b11

//------------------------------------------------------------------------------
// 7. SPI FSM State Encodings
//------------------------------------------------------------------------------
// Master FSM (4 states)
`define M_IDLE              2'b00
`define M_SETUP             2'b01
`define M_TRANSFER          2'b10
`define M_DONE              2'b11

// Slave FSM (3 states)
`define S_IDLE              2'b00
`define S_TRANSFER          2'b01
`define S_DONE              2'b10

`endif 