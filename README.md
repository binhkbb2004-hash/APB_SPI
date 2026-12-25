# AMBA 3 APB-Compliant SPI Digital Peripheral IP (RTL-to-GDSII in 130nm CMOS)

**Bachelor's Graduation Thesis — Hanoi University of Science and Technology (HUST)**  
School of Electrical and Electronic Engineering (SEEE) · Department of Electronics and Telecommunications  
**Author:** Phan Thanh Bình (Student ID: `20223683`)  
**Advisor:** Dr. Nguyễn Vũ Thắng · **Lab:** IC Design Lab (HUST)

---

## 1. Overview

This repository contains the complete **RTL-to-GDSII** design, coverage-driven functional verification, logic synthesis, and physical implementation of **`APB_SPI_top`**, a full-duplex **Serial Peripheral Interface (SPI)** digital peripheral IP compliant with the **ARM AMBA 3 APB v1.0** bus standard for microcontroller (MCU) integration, implemented on the open-source **SkyWater Sky130 9T (130nm CMOS)** standard-cell library at **50 MHz**.

### Key Features
- **AMBA 3 APB Slave Interface:** 32-bit bus, Zero Wait-State (`PREADY = 1`), local `PADDR[7:0]` decoding across 5 registers (`0x00`–`0x10`), and protocol error detection (`PSLVERR` on invalid address, read of WO, or write to RO).
- **Dual-Role SPI Protocol Engine:** Configurable **Master** and **Slave** modes supporting all 4 timing modes (`CPOL`/`CPHA`), programmable frame length (**1–32 bits**, MSB-first), and continuous **Burst** transfers.
- **SPI Master Robustness:** 4-channel 1-cold chip-select (`CS_out[3:0]`), 16-bit baud divider with hardware clamping (`eff_divisor >= 4`, up to `6.25 MHz` at `PCLK = 50 MHz`), dynamic divisor reduction safety, and guaranteed minimum `CS` de-assertion gap (`m_gap_cnt >= eff_divisor`).
- **SPI Slave Robustness:** Single-clock-domain architecture using 2-FF metastability synchronizers and a **3-of-4 majority glitch filter** (rejecting 1- and 2-cycle spikes on `CS_in`, `SCLK_in`, `MOSI_in`), Burst TX preservation (`tx_loaded`), and zero hold-time boundary protection (`t_CSH = 0`).
- **Buffering, Interrupts & Power Management:** Dual synchronous **16 × 32-bit FWFT FIFOs** (`TX_fifo`, `RX_fifo`), hardware-priority `RX_OVERRUN` (`R/W1C`), level-sensitive `spi_irq` gated by `SPI_EN`, 2-FF Reset synchronizer (`reset_sync`), and glitch-free Integrated Clock Gating (`clk_gating` / Sky130 `ICGX4`) with 1-cycle safe shutdown (`spi_en_d1`).

### Documentation & Thesis Deliverables

| Document | Online View (PDF) | Source File | Description |
| :--- | :---: | :---: | :--- |
| **Graduation Thesis Report** | [View PDF](Report/Bao_cao_DATN_PhanThanhBinh_20223683.pdf) | [DOCX](Report/Bao_cao_DATN_PhanThanhBinh_20223683.docx) | Full HUST Bachelor's thesis report (Chapters 1–5 & Appendices A–C) |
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

## 3. Front-End Verification Results (QuestaSim-64 2024.1)

Verification follows a two-level strategy: unit & Dual-DUT sanity testbenches (`tb/sanity/`) followed by a unified coverage-driven **Single-DUT + 3 BFM** SystemVerilog environment (`tb_top.sv`) with **20 bound SVA checkers** (`apb_spi_sva.sv`) and **7 Covergroups / 18 Coverpoints & Crosses / 164 Bins** (`apb_spi_cov.sv`).

| Metric | Result | Details |
| :--- | :---: | :--- |
| **Regression Suite (`BI01`–`BI06`)** | **6/6 PASS (100%)** | 57 scenarios (30 Normal + 27 Corner) across 30 Small Items |
| **Self-Checking Assertions / Checks** | **8,901 PASS / 0 FAIL** | 0 Directed Failures, 0 SVA Failures, 0 Compile Errors/Warnings |
| **Code Coverage (`+cover=bcesf`)** | **100.00%** | Statements `243/243`, Branches `165/165`, Conditions `41/41`, Expressions `194/194`, FSM States `7/7`, Transitions `12/12` |
| **Assertion Coverage (SVA)** | **100.00%** | `20/20` protocol & safety assertions active and passing |
| **Functional Coverage (Covergroups)** | **100.00%** | `164/164` bins across 7 Covergroups after UCDB merge |
| **Total Merged Coverage (Filtered)** | **100.00% (`846/846`)** | 6 documented structurally unreachable exclusions in `cov_exclude.do` |

---

## 4. Back-End Synthesis & Physical Design Results (Sky130 9T 130nm)

Logic synthesis was executed with **Cadence Genus 23.17 (PLE mode)** at the worst-case SS corner (`1.62 V, 125 °C`), and physical implementation was completed with **Cadence Innovus Stylus 23.37** under **MMMC (`SS` Setup / `FF` Hold)** with **tQuantus RC extraction, OCV, CPPR, and SI analysis enabled**.

| Parameter | Pre-Layout (Genus 23.17 — PLE) | Post-Route Sign-off (Innovus 23.37) |
| :--- | :---: | :---: |
| **Target Clock Frequency** | `50 MHz` (`20.0 ns`) | `50 MHz` (`20.0 ns`) |
| **Logic Cells (excl. Fillers)** | `3,118` | `3,392` *(+ `6,772` fillers = `10,164` total)* |
| **Flip-Flops / Clock Gating** | `1,218 FF` / `1 ICGX4` | `1,218 FF` / `1 ICGX2` *(103 CTS buffers, 140 gated FFs)* |
| **Logic Cell Area** | `73,917.38 µm²` | `77,404.34 µm²` |
| **Die Size / Pure Gate Density** | `150,874.59 µm²` *(PLE est.)* | **`0.190 mm²`** (`375.82 × 506.46 µm`) / **`47.06%`** |
| **Total Routed Wire Length** | *(PLE est.)* | **`170.56 mm`** across `4,874` nets (`met1`–`met5`) |
| **Setup WNS (`av_func_ss`)** | `+7.374 ns` (`0` violations) | **`+8.050 ns`** (`0` violations; `reg2reg = +10.075 ns`) |
| **Hold WNS (`av_func_ff`)** | — | **`0.000 ns`** (`0` violations; `reg2reg = +0.016 ns`) |
| **Total Power (`SS 1.62 V, 125 °C`)** | `2.470 mW` | **`3.934 mW`** *(Clock: `1.153 mW` / `29.32%`, Leakage: `0.013 mW`)* |
| **Physical Sign-off Checks** | `0` DRC | **`0` DRC · `0` Connectivity · `0` Antenna** *(3 diodes)* · **`115/115` legal pins** |

---

## 5. Repository Structure

```text
APB_SPI/
├── Front_End_Design/
│   └── Code/
│       ├── rtl/                        # 16 synthesizable Verilog-2001 modules + apb_spi_defs.vh
│       │   ├── apb/                    # APB_Interface, APB_decoder, register_bank, TX_fifo, RX_fifo
│       │   ├── common/                 # clk_gating (behavioral ICG), reset_sync
│       │   ├── inc/                    # apb_spi_defs.vh
│       │   ├── spi/                    # SPI_Core, input_conditioner, baud_gen, slave_select, shift_reg, spi_fsm, master_fsm, slave_fsm
│       │   └── APB_SPI_top.v           # Top-level IP wrapper
│       ├── tb/                         # SystemVerilog verification environment
│       │   ├── sanity/                 # Unit & Dual-DUT sanity testbenches
│       │   ├── env/                    # tb_defs.svh + 3 BFM interfaces (APB Master, Ext SPI Slave/Master)
│       │   ├── sva/                    # apb_spi_sva.sv (20 bound SVA checkers)
│       │   ├── cov/                    # apb_spi_cov.sv (7 Covergroups, 164 Bins)
│       │   ├── tests/                  # tc_bi01_reset_clk.sv .. tc_bi06_sys_stress.sv
│       │   └── tb_top.sv               # Unified Single-DUT + 3 BFM testbench top
│       └── sim/                        # QuestaSim filelists, Tcl scripts, coverage & regression logs
├── Back_End_Design/
│   └── apb_spi/
│       ├── Sky130/                     # SkyWater Sky130 9T PDK (lef/, lib/ SS-TT-FF, qrc/)
│       ├── constraints/                # constraints.sdc (50 MHz SDC 2.0)
│       ├── rtl/                        # Back-End RTL copy (explicit Sky130 ICGX4 in clk_gating.v)
│       ├── synthesis/                  # Cadence Genus 23.17 script (genus.tcl), netlist/SDC/SDF, QoR reports
│       └── layout/                     # Cadence Innovus Stylus 23.37 MMMC view, sign-off reports & GDSII outputs
├── Document/                           # Full technical documentation & reference files
│   ├── APB-SPI_Detail_Specification.pdf / .docx   # Complete IP detailed design specification
│   └── APB_SPI_Verification_Plan.pdf / .xlsx      # Complete 4-sheet verification plan
└── Report/                             # Graduation thesis report
    └── Bao_cao_DATN_PhanThanhBinh_20223683.pdf / .docx
```

---

## 6. Quick Start

### Front-End Simulation & Coverage Closure (QuestaSim-64 2024.1)
Run from `Front_End_Design/Code/sim/`:
```tcl
# Full regression (BI01..BI06), UCDB merge, exclusions & HTML/TXT coverage reports
vsim -c -do scripts/run_all.do

# Run a single Big Item with pre-grouped waveforms (GUI)
vsim -do "do scripts/run_single.do BI04"
```

### Back-End Logic Synthesis (Cadence Genus 23.17)
Run from `Back_End_Design/apb_spi/synthesis/`:
```bash
mkdir -p reports outputs logs
genus -log logs/genus.log -f scripts/genus.tcl
```

---

## 7. Tools & PDK
- **Functional Simulation & Coverage:** Siemens EDA QuestaSim-64 2024.1
- **Logic Synthesis:** Cadence Genus 23.17 (PLE mode)
- **Physical Implementation & Sign-off:** Cadence Innovus Stylus 23.37 (Common UI, MMMC OCV/CPPR/SI)
- **Standard-Cell Library:** SkyWater Sky130 9T (130nm CMOS, 5 metal layers `met1`–`met5`)
