//==============================================================================
// File        : tb_avip.f
// Location    : Front_End_Design/verification_vip/sim_avip/filelist/
// Project     : APB-SPI Hardware IP - UVM SPI AVIP Bidirectional Verification
// Description : SystemVerilog + UVM compilation filelist integrating unmodified
//               mbits-mirafra/spi_avip Agents/BFMs/Assertions with APB_SPI_top
//               reusable tb_pkg, apb_master_bfm, and 18 SVA checkers
//==============================================================================

-sv
-timescale 1ns/1ps

// Include directories for APB-SPI RTL/TB
+incdir+../../../Code/rtl/inc
+incdir+../../../Code/tb/env

// Include directories for mbits-mirafra/spi_avip (reused unmodified)
+incdir+../../spi_avip/src/globals/
+incdir+../../spi_avip/src/hvlTop/spiMaster/
+incdir+../../spi_avip/src/hvlTop/spiMaster/spiMasterSequences/
+incdir+../../spi_avip/src/hvlTop/spiSlave/
+incdir+../../spi_avip/src/hvlTop/spiSlave/spiSlaveSequences/
+incdir+../../spi_avip/src/hdlTop/spiInterface/
+incdir+../../spi_avip/src/hdlTop/masterAgentBFM/
+incdir+../../spi_avip/src/hdlTop/slaveAgentBFM/

// 1. Third-party UVM SPI AVIP Packages (unmodified)
../../spi_avip/src/globals/SpiGlobalsPkg.sv
../../spi_avip/src/hvlTop/spiMaster/SpiMasterPkg.sv
../../spi_avip/src/hvlTop/spiSlave/SpiSlavePkg.sv
../../spi_avip/src/hvlTop/spiMaster/spiMasterSequences/SpiMasterSeqPkg.sv
../../spi_avip/src/hvlTop/spiSlave/spiSlaveSequences/SpiSlaveSeqPkg.sv

// 2. Third-party UVM SPI AVIP HDL Interfaces, BFMs & Protocol Assertions (unmodified)
../../spi_avip/src/hdlTop/spiInterface/SpiInterface.sv
../../spi_avip/src/hdlTop/masterAgentBFM/SpiMasterDriverBFM.sv
../../spi_avip/src/hdlTop/masterAgentBFM/SpiMasterMonitorBFM.sv
../../spi_avip/src/hdlTop/masterAgentBFM/SpiMasterAgentBFM.sv
../../spi_avip/src/hdlTop/slaveAgentBFM/SpiSlaveDriverBFM.sv
../../spi_avip/src/hdlTop/slaveAgentBFM/SpiSlaveMonitorBFM.sv
../../spi_avip/src/hdlTop/slaveAgentBFM/SpiSlaveAgentBFM.sv
../../spi_avip/src/hdlTop/SpiMasterAssertions.sv
../../spi_avip/src/hdlTop/SpiSlaveAssertions.sv

// 3. APB-SPI Reusable Verification Package, APB Master BFM & 18 SVA Checkers
../../../Code/tb/env/tb_defs.svh
../../../Code/tb/env/apb_master_bfm.sv
../../../Code/tb/sva/apb_spi_sva.sv

// 4. Integration Control Interface, UVM Integration Package & Testbench Top
../tb/avip_ctrl_if.sv
../tb/apb_spi_avip_pkg.sv
../tb/tb_apb_spi_avip.sv
