# AMBA 3 APB-Compliant SPI Digital Peripheral IP (RTL-to-GDSII & Post-Route GLS in 130nm CMOS)

**Bachelor's Graduation Thesis — Hanoi University of Science and Technology (HUST)**  
School of Electrical and Electronic Engineering (SEEE) · Department of Electronics and Telecommunications  
**Author:** Phan Thanh Bình (Student ID: `20223683`)  
**Advisor:** Dr. Nguyễn Vũ Thắng · **Lab:** IC Design Lab (HUST)

---

## 1. Overview

This repository contains the complete **RTL-to-GDSII** design, coverage-driven functional verification, independent **SPI VIP interoperability** (commercial Microchip `M25LC256` EEPROM & open-source UVM `spi_avip`), **RISC-V MCU SoC integration** with bare-metal firmware, logic synthesis with Automatic Discrete Clock Gating, physical implementation up to **Merged GDSII**, and **SDF 2.1 Post-Route Gate-Level Simulation (GLS)** of **`APB_SPI_top`** — a full-duplex **Serial Peripheral Interface (SPI)** digital peripheral IP compliant with the **ARM AMBA 3 APB v1.0** bus standard for microcontroller (MCU) integration, implemented on the open-source **SkyWater `Sky130_scl_9T` (130nm CMOS)** standard-cell library at **50 MHz**.

### Key Features
- **AMBA 3 APB Slave Interface:** 32-bit bus, Zero Wait-State (`PREADY = 1`), local `PADDR[7:0]` decoding across 5 registers (`0x00`–`0x10`), and protocol error detection (`PSLVERR` on invalid address, read of WO, or write to RO).
- **Dual-Role SPI Protocol Engine:** Configurable **Master** and **Slave** modes supporting all 4 timing modes (`CPOL`/`CPHA`), programmable frame length (**1–32 bits**, MSB-first), and continuous **Burst** transfers.
- **SPI Master Robustness:** 4-channel 1-cold chip-select (`CS_out[3:0]`), 16-bit baud divider with hardware clamping (`eff_divisor >= 4`, up to `6.25 MHz` at `PCLK = 50 MHz` when external Slave `t_odly + t_pcb + t_setup <= 40 ns`), dynamic divisor reduction safety, and guaranteed minimum `CS` de-assertion gap (`m_gap_cnt >= eff_divisor`).
- **SPI Slave Robustness:** Single-clock-domain architecture using 2-FF metastability synchronizers and a **3-of-4 majority glitch filter** (rejecting isolated `< 40 ns` spikes on `CS_in`, `SCLK_in`, `MOSI_in`), and Burst TX preservation (`tx_loaded`). *(Known limitations: `MISO_out` has no tri-state `miso_oe` control for multi-Slave shared MISO buses; keep `CLK_GATE_EN = 1` in Slave mode to avoid stale filter state across clock-gate restart; `t_CSH >= 20 ns + t_skew_ext` required for external Master.)*
- **Buffering, Interrupts & Low-Power Clock Gating:** Dual synchronous **16 × 32-bit FWFT FIFOs** (`TX_fifo`, `RX_fifo`), hardware-priority `RX_OVERRUN` (`R/W1C`), level-sensitive `spi_irq` gated by `SPI_EN`, 2-FF Reset synchronizer (`reset_sync`), and glitch-free **Discrete Clock Gating** (`CLKINVX2 + TLATX1 + CLKAND2X2` for `u_clk_gating` manually gating `140/1,218` FFs [`11.49%`] when idle, plus **34 Automatic Discrete CG** blocks inserted by Genus across `TX_fifo`, `RX_fifo`, and `register_bank` gating `1,054/1,218` FFs [`86.54%`] — avoiding the PDK `ICGX1` latch-polarity model inconsistency between `.cdl`/`.v` and `.lib` `statetable`).

### Documentation & Thesis Deliverables

| Document | Online View (PDF) | Source File | Description |
| :--- | :---: | :---: | :--- |
| **Graduation Thesis Report** | [View PDF](Report/Report_ĐATN_PhanThanhBinh_20223683.pdf) | [DOCX](Report/Report_ĐATN_PhanThanhBinh_20223683.docx) | Full HUST Bachelor's thesis report (Chapters 1–5 & Appendices A–C) |
| **Detailed Design Specification** | [View PDF](Document/APB-SPI_Detail_Specification.pdf) | [DOCX](Document/APB-SPI_Detail_Specification.docx) | Complete hardware specification (all 16 RTL modules, timing & architecture) |
| **Verification Plan** | [View PDF](Document/APB_SPI_Verification_Plan.pdf) | [XLSX](Document/APB_SPI_Verification_Plan.xlsx) | Full 4-sheet verification plan (`Verification_Plan`, `Summary_Dashboard`, `SVA_Checkers`, `Functional_Coverage`) |

---

## 2. Register Map (`APB_SPI_top`)

| Offset | Register | Access | Reset Value | Description |
| :---: | :--- | :---: | :---: | :--- |
| `0x00` | `SPI_CTRL` | R/W | `0x0000_1E48` | `SPI_EN`, `ROLE`, `CPOL`, `CPHA`, `CS_SEL[1:0]`, `CLK_GATE_EN`, `DATA_LEN[4:0]`, IRQ masks (`TX/RX/OVR`) |
| `0x04` | `SPI_STATUS` | RO / R/W1C | `0x0000_0005` | `TX_EMPTY`, `TX_FULL`, `RX_EMPTY`, `RX_FULL`, `SPI_BUSY` (RO); `RX_OVERRUN` (R/W1C, HW-set priority) |
| `0x08` | `SPI_BAUD` | R/W | `0x0000_0004` | 16-bit Master clock half-period divider (`DIVISOR < 4` clamped to `4`) |
| `0x0C` | `SPI_TXDATA` | WO | — | Transmit FIFO push port (reading triggers `PSLVERR`) |
| `0x10` | `SPI_RXDATA` | RO | — | Receive FIFO pop port (writing triggers `PSLVERR`) |

---

## 3. Front-End Verification & SoC Integration Results (QuestaSim-64 2024.1)

### 3.1 Coverage-Driven Self-Checking Verification (`Front_End_Design/Code/`)

Verification follows a two-level strategy: unit & Dual-DUT sanity testbenches (`tb/sanity/`) followed by a unified coverage-driven **Single-DUT + 3 BFM** SystemVerilog environment (`tb_top.sv`) with **20 bound SVA checkers** (`apb_spi_sva.sv`) and **7 Covergroups / 18 Coverpoints & Crosses / 164 Bins** (`apb_spi_cov.sv`).

| Metric | Result | Details |
| :--- | :---: | :--- |
| **Sanity Suite (`tb/sanity/`)** | **3/3 PASS (`213/213`)** | `tb_APB_Interface` (`87/87`), `tb_SPI_Core` (`54/54`), `tb_APB_SPI_top` (`72/72`); logs in `Code/sim/logs/sanity/` |
| **Regression Suite (`BI01`–`BI06`)** | **6/6 PASS (100%)** | 57 scenarios (30 Normal + 27 Corner) across 30 Small Items *(Slave BFM drives synchronous to `PCLK`; `6.25 MHz` tested with zero-delay Slave BFM)* |
| **Self-Checking Assertions / Checks** | **8,901 PASS / 0 FAIL** | 0 Directed Failures, 0 SVA Failures, 0 Compile Errors/Warnings |
| **Code Coverage (`+cover=bcesft`)** | **100.00%** *(excl. FIFO arrays)* | Statements `243/243`, Branches `165/165`, Conditions `41/41`, Expressions `194/194`, FSM States `7/7`, Transitions `12/12`, **Toggles `1,302/1,302`** *(2-D FIFO memory arrays `tx_fifo_mem`/`rx_fifo_mem` = `1,024` bits are not collected by QuestaSim Toggle; 66 constant-tied bins `PREADY` & `reg_rdata[31:16]` excluded)* |
| **Assertion Coverage (SVA)** | **100.00%** | `20/20` protocol & safety assertions active and passing |
| **Functional Coverage (Covergroups)** | **100.00%** | `164/164` bins across 7 Covergroups after UCDB merge *(3 groups act as event-driven scenario checklists)* |
| **Total Merged Coverage (Filtered)** | **100.00% (`2,148/2,148`)** | 8 documented structurally unreachable / constant-tied exclusions in `cov_exclude.do` |

### 3.2 Independent SPI VIP & Commercial Device Interoperability (`Front_End_Design/verification_vip/`)

To validate protocol compliance beyond self-authored BFMs, `APB_SPI_top` (unmodified) was verified against two independent third-party SPI partners with all SVA checkers bound continuously:

| Verification Environment | Scope & Protocol Partner | Result | Key Observations |
| :--- | :--- | :---: | :--- |
| **Commercial EEPROM (`sim_eeprom/`, Mode 0)** | `APB_SPI_top` Master ↔ **Microchip `M25LC256`** (`25LC256.v`, `specify` checks ON, default **`VCC = 4.5–5.5 V`** parameters) across `51.07 ms` (`TC01`–`TC07`: `WREN`/`RDSR`/`WRDI`, 1B `WRITE`/`READ`, `WEL=0` rejection, 12B burst, 32-bit packed burst, `WRSR`/`BP=01`/`WP_N=0`, `DIVISOR=6` `4.167 MHz` 32B streaming) | **208 / 208 PASS** · **`0` SVA FAIL** | **`0` `specify` violations** under `VCC = 4.5–5.5 V` (`t_CSH = 100 ns`); *for `VCC = 2.5–4.5 V` (`t_CSH = 200 ns`), `D >= 9` (`<= 2.78 MHz`) is required and not yet simulated* |
| **Commercial EEPROM (`sim_eeprom/`, Mode 3)** | `APB_SPI_top` Master (`CPOL=1, CPHA=1`, `DIVISOR=8`) ↔ **Microchip `M25LC256`** (`TC08`: `WREN` / 8B `WRITE` / `tWC` poll / `READ`) | **21 / 21 data checks PASS** · **`0` SVA FAIL** | **15 `$hold` timing errors** (`t_CSH = 20 ns` vs. `100 ns` required): **not timing-compliant** with `M25LC256` in Mode 3 |
| **Open-Source UVM VIP (`sim_avip/`, Modes 0–3)** | Bidirectional UVM-1.1d **`mbits-mirafra/spi_avip`**: **Dir A** DUT Master (`3.125 MHz`) ↔ `SpiSlaveAgent` (**44 pkts**) & **Dir B** `SpiMasterAgent` (`2.5 MHz`, edges aligned to `negedge PCLK`) ↔ DUT Slave (**44 pkts**) covering 8/16/24/32-bit + 64-bit continuous bursts | **440 / 440 PASS** (`110/mode`) · **`0` SVA FAIL** | **`0` `UVM_FATAL`**, **`22` demoted `UVM_ERROR`s** (`SpiSlaveDriverBFM.sv` L135 1-bit erratum); **`IFSIGNALSARESTABLE_SIMPLE_SPI` disabled** via `$assertoff` and replaced by SCLK-only idle assertions (`MOSI`/`MISO` idle stability while `CS=1` unchecked by VIP) |

### 3.3 RISC-V MCU SoC Integration & Bare-Metal Firmware (`Front_End_Design/integration/`)

> **Attribution & IP Notice:** The 4-stage pipelined **RISC-V `RV32I_Zicsr_Zmmul` MCU RTL** in `Front_End_Design/integration/rtl_mcu/` is the intellectual property of **Nguyễn Đức Duy (Student ID: `20223933`)**, **IC Design Lab — Hanoi University of Science and Technology (HUST)**, and is included strictly for SoC-level integration verification with the author's explicit permission. Both `rtl_mcu/` and `Code/rtl/` remain **100% unmodified**.

The integration wrapper (`integration/soc_spi/rtl/riscv_spi_soc_top.v`) attaches `APB_SPI_top` as **AMBA 3 APB Slave #1 (`0x4000_1000`–`0x4000_1FFF`)** alongside the original `apb_gpio` Slave #0 (`0x4000_0000`–`0x4000_0FFF`), routes `PSLVERR` back into `apb_bridge`, and OR-combines `ext_irq = gpio_irq | spi_irq` to drive both `u_core.irq_external` (`MEIP`) and `u_pmu.irq_pending` (WFI low-power wakeup). A 261-instruction bare-metal RISC-V program (`spi_demo.S` → `memfile.hex`, assembled by `asm_rv32.py`) executes end-to-end on the CPU core:

| Firmware Test (`GPIO_OUT` bit) | Hardware Scenario Executed by RISC-V CPU | Verified Evidence (`soc_spi_demo.log`) | Status |
| :---: | :--- | :--- | :---: |
| **Test 1 (`GPIO[0]`)** | SPI Master Loopback (`CS_out[1]`, Mode 0, `DIVISOR=4`): 4-byte 8-bit burst (`0xA5, 0x5A, 0x3C, 0xC3`) + 32-bit frame | `DMEM[0x1F00] = 0xDEADBEEF` (`t = 12.67 µs`) | **PASS** |
| **Test 2 (`GPIO[1]`)** | **Microchip `M25LC256`** Verilog model (`CS_out[0]`, `DIVISOR=8`): `WREN` → `RDSR(WEL=1)` → `WRITE 4B @ 0x0020` → `WIP` poll (`tWC = 5 ms`) → `READ 4B` | `M25LC256[0x0020..0x0023] = 0x11223344` & `DMEM[0x1F04] = 0x11223344` (`0` timing errors) | **PASS** |
| **Test 3 (`GPIO[2]`)** | Interrupt-driven 16-bit SPI (`RX_INT_EN=1`) + CPU `WFI` sleep (`PMU` gates `clk_gated`) → `spi_irq` wakeup → `MEIP` ISR (`mcause = 0x8000_000B`) → `MRET` | `wfi_sleep_cycles = 259`, `spi_irq_rise_cnt = 1`, `DMEM[0x1F08] = 0x0000CAFE` | **PASS** |
| **Test 4 (`GPIO[3]`)** | Intentional illegal read of write-only `SPI_TXDATA` (`0x4000_100C`) → `APB_SPI_top` `PSLVERR=1` → RISC-V `Load Access Fault` trap (`mcause = 5`) → `MRET` | `pslverr_seen_cnt = 1`, `DMEM[0x1F0C] = 0x4000100C`, `GPIO_OUT = 0xA00F` | **PASS** |
| **Overall SoC Run** | `5.201 ms` simulation with 20 bound `apb_spi_sva` checkers & `M25LC256` `specify` checks ON | **12 / 12 PASS · `0` Directed FAIL · `0` SVA FAIL · `0` Timing Violations** | **PASS** |

---

## 4. Back-End Physical Implementation & Post-Route GLS (`Sky130_scl_9T`, 130nm)

Logic synthesis was executed with **Cadence Genus 23.17 (PLE mode + Automatic Discrete Clock Gating)** at the SS corner (`1.62 V, 125 °C`), and physical implementation was completed with **Cadence Innovus Stylus 23.37** under **MMMC (`SS` Setup / `FF` Hold)** with **tQuantus RC extraction, CPPR, SI analysis, and Merged GDSII stream-out** *(note: `set_timing_derate` was not set, so OCV derate remains `1.0`, and `rc_worst/typ/best` share one QRC techfile varying only temperature)*.

### 4.1 Synthesis & Post-Route PPA Summary

| Parameter | Pre-Layout (Genus 23.17) | Post-Route (Innovus 23.37) | Technical Notes & Tradeoffs |
| :--- | :---: | :---: | :--- |
| **Target Clock Frequency** | `50 MHz` (`20.0 ns`) | `50 MHz` (`20.0 ns`) | Single synchronous clock domain |
| **Logic Cells (excl. Fillers)** | `3,034` | **`3,385`** *(+ `5,696` fillers = `9,081`)* | `+351` cells post-route, including **50 `CLKBUFX2` (`FE_PHC*`)** Hold-fix buffers and `2` `ANTENNA` diodes (`0` `DLY*`) |
| **Clock Gating Coverage** | `86.54%` Auto + `11.49%` Manual | **`86.54%` Auto (`1,054`) + `11.49%` Manual (`140`)** | **34 Auto Discrete CG** (`TX/RX_fifo`, `register_bank`) + **1 manual `u_clk_gating`** (`SPI_Core`, gated only when `SPI_EN=0` & `CLK_GATE_EN=0`) |
| **Logic Cell Area (`kGE`)** | `64,700.09 µm²` (`8.49 kGE`) | **`69,687.71 µm²`** (**`9.15 kGE`**) | `+7.71%` post-route (`NAND2X1 = 7.618 µm²`); `1,024 DFFX1` = `54.25%` (`35,102 µm²`), full `TX/RX_fifo` blocks (incl. MUX/CG) = `73.36%` |
| **Die Size / Pure Gate Density** | `126,636.85 µm²` *(PLE est.)* | **`0.169 mm²`** (`353.0 × 478.0 µm`) / **`48.40%`** | `45%` initial floorplan density (`48.40%` post-route; `9.19% H` overflow post-place, `10.60% H` post-CTS hold fix; `0` DRC; other densities not swept) |
| **Total Routed Wire Length** | *(PLE est.)* | **`165.07 mm`** (`4,972` nets, `met1`–`met5`) | `33.20 µm/net` average across 5 metal layers *(tap-integrated cells; dummy metal fill not run)* |
| **Setup WNS (`av_func_ss`)** | `PCLK +7.140 ns` · `CG 0.0 ps` *(borrows `2.25 ns`)* | **`+1.185 ns`** *(0 ns borrow; cgate `+9.726 ns`)* | Meets `50 MHz` (`TNS = 0`); `+1.185 ns` is margin to `TLATX1` latch open edge (`10 ns`, no borrowing) |
| **Hold WNS (`av_func_ff`)** | — | **`0.000 ns`** (`TNS = 0`) | Closed at `av_func_ff` after `0.20 ns` uncertainty via **50 `CLKBUFX2`** *(Hold STA not run at `av_func_ss`)* |
| **Est. Power (`SS 1.62 V, 125 °C`)** | `0.873 mW` *(vectorless)* | **`3.249 mW`** *(default activity `0.2`)* | Post-route breakdown: `Seq 50.35%`, `Clk 31.46%`, `Comb 18.19%` (`Leak 0.34%`). *Not VCD/SAIF-based; Genus vectorless and Innovus activity `0.2` are not directly comparable; in `Sky130_scl_9T`, FF (`1.98 V, 0 °C`) is worst-case for both dynamic (~`1.49×`) and leakage (`4–7×` in `.lib`) power; idle ICG power not yet measured* |
| **Physical Checks & GDSII** | `0` DRC | **`0` DRC · `0` Conn · `0` Ant\*** · **Merged GDSII (`4.74 MB`)** | `115/115` legal pins; `5` `max_fanout` (`17–21` vs `16`) on `CLKBUFX8` clock leaves (`slew <= 0.117 ns`); \*`IMPLF-200` `ANTENNAGATEAREA` warning noted |

### 4.2 Post-Route Gate-Level Simulation (GLS — QuestaSim-64 2024.1)

The post-route netlist (`APB_SPI_top_postroute.v`) and real `Sky130_scl_9T` Verilog library (`sky130_scl_9T.v` + `sky130_phy_sim.v`) were verified across all **6 Big Items (`BI01`–`BI06`, 57 testcases, including synchronized `0x06`/`0x0F` addresses in `BI02-1.2`)** in three modes, with full **SDF 2.1** back-annotation (`vsim-3587`: `0` SDF errors, `40–41` `vsim-SDF-3438` top-output interconnect driver warnings; `21,083 IOPATH`, `8,366 INTERCONNECT`, `33,760` module path delays, `8,325` MIPDs, `6,247` timing checks), gate-level sampling/probe adjustments (`#1->#4` in `BI01/02/04/05`, `#1->#3` in APB BFM, `m_gap_cnt` probe in `BI04`), and timing checks disabled strictly on the 6 asynchronous-boundary synchronizer FFs (`disable_sync_tcheck.do`).

| Big Item | Zero-Delay (`+notimingchecks`) | Post-Route SS SDF 2.1 (`1.62 V, 125 °C`) | Post-Route FF SDF 2.1 (`1.98 V, 0 °C`) | Timing Violations |
| :---: | :---: | :---: | :---: | :---: |
| **`BI01`** (Reset & Clock Gating) | `144 / 144 PASS` | `144 / 144 PASS` | `144 / 144 PASS` | **0** |
| **`BI02`** (APB3 & Register Map) | `332 / 332 PASS` | `332 / 332 PASS` | `332 / 332 PASS` | **0** |
| **`BI03`** (TX/RX FIFO & IRQ) | `495 / 495 PASS` | `495 / 495 PASS` | `495 / 495 PASS` | **0** |
| **`BI04`** (SPI Master 4 Modes) | `478 / 478 PASS` | `478 / 478 PASS` | `478 / 478 PASS` | **0** |
| **`BI05`** (SPI Slave 4 Modes) | `424 / 424 PASS` | `424 / 424 PASS` | `424 / 424 PASS` | **0** |
| **`BI06`** (System Stress & Role Switch) | `7,028 / 7,028 PASS` | `7,028 / 7,028 PASS` | `7,028 / 7,028 PASS` | **0** |
| **Total (`BI01`–`BI06`)** | **`8,901 / 8,901 (100%)`** | **`8,901 / 8,901 (100%)`** | **`8,901 / 8,901 (100%)`** | **0 Violations / 0 Errors** |

> **Scope Note:** Post-Route STA (`CPPR/SI`, Setup at `av_func_ss`, Hold at `av_func_ff`), Innovus physical checks (`DRC`, `Connectivity`, `Antenna`), Merged GDSII stream-out (`APB_SPI_top.gds`, `4.74 MB`), and SDF 2.1 Post-Route GLS (`8,901` checks repeated across Zero-Delay, SS, and FF modes = `26,703` check evaluations) are complete. Post-Route GLS confirms matching behavior with RTL on the 57 directed scenarios but does **not** replace Formal Equivalence Checking (LEC). Independent transistor-level **LVS** (`APB_SPI_top_lvs.v` + `sky130_scl_9T.cdl`), **LEC**, standalone foundry DRC/Antenna/metal-fill sign-off, `av_hold_ss` Hold STA, VCD/SAIF dynamic/idle power & IR-drop analysis, and full-chip pad-ring integration remain future extensions.

---

## 5. Repository Structure

```text
APB_SPI/
├── Front_End_Design/
│   ├── Code/                           # Primary IP RTL & coverage-driven verification environment
│   │   ├── rtl/                        # 16 synthesizable Verilog-2001 modules + apb_spi_defs.vh
│   │   │   ├── apb/                    # APB_Interface, APB_decoder, register_bank, TX_fifo, RX_fifo
│   │   │   ├── common/                 # clk_gating (behavioral ICG), reset_sync
│   │   │   ├── inc/                    # apb_spi_defs.vh
│   │   │   ├── spi/                    # SPI_Core, input_conditioner, baud_gen, slave_select, shift_reg, spi_fsm, master_fsm, slave_fsm
│   │   │   └── APB_SPI_top.v           # Top-level IP wrapper
│   │   ├── tb/                         # SystemVerilog verification environment
│   │   │   ├── sanity/                 # Unit & Dual-DUT sanity testbenches
│   │   │   ├── env/                    # tb_defs.svh + 3 BFM interfaces (APB Master, Ext SPI Slave/Master)
│   │   │   ├── sva/                    # apb_spi_sva.sv (20 bound SVA checkers)
│   │   │   ├── cov/                    # apb_spi_cov.sv (7 Covergroups, 164 Bins)
│   │   │   ├── tests/                  # tc_bi01_reset_clk.sv .. tc_bi06_sys_stress.sv
│   │   │   └── tb_top.sv               # Unified Single-DUT + 3 BFM testbench top
│   │   └── sim/                        # QuestaSim filelists, Tcl scripts, coverage & regression logs
│   ├── verification_vip/               # Independent third-party SPI VIP interoperability tests
│   │   ├── vendor_eeprom/              # Microchip 25LC256.v / 25AA256.v behavioral EEPROM models (unmodified)
│   │   ├── spi_avip/                   # Open-source UVM mbits-mirafra/spi_avip (unmodified)
│   │   ├── sim_eeprom/                 # APB_SPI_top <-> M25LC256 testbench, run_eeprom.do & Mode 0/3 logs
│   │   └── sim_avip/                   # Bidirectional UVM-1.1d wrapper, run_avip.do & Mode 0..3 logs
│   └── integration/                    # RISC-V MCU SoC integration & bare-metal firmware verification
│       ├── rtl_mcu/                    # RISC-V RV32I_Zicsr_Zmmul MCU RTL (Author: Nguyễn Đức Duy, 20223933, IC Design Lab - HUST; shared with permission, unmodified)
│       └── soc_spi/                    # SoC wrapper (riscv_spi_soc_top.v), RV32I assembler/firmware (spi_demo.S, memfile.hex), TB & QuestaSim run_soc.do
├── Back_End_Design/
│   ├── physical_design/                # Logic synthesis & physical design flow (Sky130_scl_9T + Auto Discrete CG)
│   │   ├── Sky130_scl_9T/              # Complete Sky130 9T PDK (lef/, lib/ SS-TT-FF, qrc/, verilog/, gds/, cdl/)
│   │   ├── constraints/                # constraints.sdc (Genus) & constraints_layout.sdc (Innovus)
│   │   ├── rtl/                        # Back-End RTL (glitch-free discrete CLKINVX2+TLATX1+CLKAND2X2 clk_gating.v)
│   │   ├── synthesis/                  # Cadence Genus 23.17 script (genus.tcl), netlist/SDC/SDF & QoR reports
│   │   └── layout/                     # Cadence Innovus Stylus 23.37 (innovus.tcl, MMMC view, Merged GDSII, SDF 2.1, reports)
│   └── gate_level_sim/                 # Post-Route Gate-Level Simulation (QuestaSim-64 2024.1)
│       ├── lib/                        # sky130_scl_9T.v + sky130_phy_sim.v
│       ├── netlist/                    # APB_SPI_top_postroute.v + APB_SPI_top_{ss,ff}.sdf
│       ├── tb/                         # tb_top_gls.sv, env/, tests/ (BI01..BI06)
│       └── sim/                        # Filelists, run_gls_all.do, run_gls_single.do, disable_sync_tcheck.do, logs/{zero,ss,ff}/
├── Document/                           # Full technical documentation & directory trees
│   ├── APB-SPI_Detail_Specification.pdf / .docx
│   ├── APB_SPI_Verification_Plan.pdf / .xlsx
│   ├── Cây_thư_mục_Front_End_Design.txt
│   └── Cây_thư_mục_Back_End_Design.txt
└── Report/                             # Graduation thesis report
    └── Report_ĐATN_PhanThanhBinh_20223683.pdf / .docx
```

---

## 6. Quick Start

### Front-End RTL Simulation & Coverage Closure (QuestaSim-64 2024.1)
Run from `Front_End_Design/Code/sim/`:
```tcl
# Full regression (BI01..BI06), UCDB merge, exclusions & HTML/TXT coverage reports
vsim -c -do scripts/run_all.do

# Run a single Big Item with pre-grouped waveforms (GUI)
vsim -do "do scripts/run_single.do BI04"
```

### Independent SPI VIP Interoperability (QuestaSim-64 2024.1)
```tcl
# 1. Commercial Microchip M25LC256 EEPROM (from Front_End_Design/verification_vip/sim_eeprom/)
do scripts/run_eeprom.do          ;# Mode 0 full suite (TC01..TC07, 0 timing violations)
do scripts/run_eeprom.do mode3    ;# Mode 3 observation (TC08)

# 2. Bidirectional UVM-1.1d spi_avip (from Front_End_Design/verification_vip/sim_avip/)
do scripts/run_avip.do all        ;# All 4 SPI Modes (Mode 0..3, 440/440 PASS)
```

### RISC-V MCU SoC Integration & Bare-Metal Firmware (QuestaSim-64 2024.1)
```bash
# (Optional) Re-assemble RISC-V RV32I_Zicsr firmware from repository root
python Front_End_Design/integration/soc_spi/fw/asm_rv32.py \
       Front_End_Design/integration/soc_spi/fw/spi_demo.S \
       Front_End_Design/integration/soc_spi/fw/memfile.hex \
       Front_End_Design/integration/soc_spi/fw/spi_demo.lst
```
```tcl
# Run full SoC simulation with Microchip M25LC256 + 20 SVA checkers
# (from Front_End_Design/integration/soc_spi/sim/)
do scripts/run_soc.do
```

### Back-End Logic Synthesis (Cadence Genus 23.17)
Run from `Back_End_Design/physical_design/synthesis/`:
```bash
mkdir -p reports outputs logs
genus -log logs/genus.log -f scripts/genus.tcl
```

### Back-End Physical Implementation to Merged GDSII (Cadence Innovus Stylus 23.37)
Run from `Back_End_Design/physical_design/layout/`:
```bash
mkdir -p dbs reports outputs logs
innovus -stylus -batch -log logs/innovus.log -files scripts/innovus.tcl
```

### Post-Route Gate-Level Simulation (QuestaSim-64 2024.1)
Run from `Back_End_Design/gate_level_sim/sim/`:
```tcl
# Full Post-Route GLS regression (BI01..BI06) — choose mode: zero | ss | ff
do scripts/run_gls_all.do zero
do scripts/run_gls_all.do ss
do scripts/run_gls_all.do ff

# Single Big Item with waveforms (GUI)
do scripts/run_gls_single.do ss BI01
```

---

## 7. Tools & PDK
- **RTL Simulation, Coverage, UVM VIP, SoC Integration & Post-Route GLS:** Siemens EDA QuestaSim-64 2024.1 (with built-in UVM-1.1d)
- **Logic Synthesis:** Cadence Genus 23.17 (PLE mode + Automatic Discrete Clock Gating)
- **Physical Implementation (P&R):** Cadence Innovus Stylus 23.37 (Common UI, MMMC tQuantus/CPPR/SI, Merged GDSII)
- **Standard-Cell Library:** SkyWater `Sky130_scl_9T` (130nm CMOS, 109 standard cells, 5 metal layers `met1`–`met5`)

---

## 8. Third-Party & Shared IP Attribution

This repository contains external and shared components used strictly for independent verification, SoC integration, and physical implementation. All original ownership and licensing terms are preserved:

- **RISC-V `RV32I_Zicsr_Zmmul` MCU RTL (`Front_End_Design/integration/rtl_mcu/`):** Authored by **Nguyễn Đức Duy (Student ID: `20223933`)**, **IC Design Lab — Hanoi University of Science and Technology (HUST)**. Shared with explicit permission from the author for SoC integration verification in this thesis; all RTL files in `rtl_mcu/` are kept unmodified and remain the intellectual property of the original author.
- **Commercial SPI EEPROM Behavioral Models (`Front_End_Design/verification_vip/vendor_eeprom/`):** `25LC256.v` and `25AA256.v` provided by **Microchip Technology Inc. / Young Engineering**; used unmodified for interoperability verification.
- **Open-Source UVM SPI VIP (`Front_End_Design/verification_vip/spi_avip/`):** [mbits-mirafra/spi_avip](https://github.com/mbits-mirafra/spi_avip) (MIT License); used unmodified inside the `sim_avip/` verification wrapper.
- **Standard-Cell PDK (`Back_End_Design/physical_design/Sky130_scl_9T/`):** SkyWater 130nm 9-track standard-cell library (`sky130_scl_9T`) sourced from [cornell-c2s2/SKY130_PDK](https://github.com/cornell-c2s2/SKY130_PDK/tree/main/sky130_scl_9T) *(Cadence-proprietary `pgv/` and heavy `oa/` databases are excluded via `.gitignore`)*.
