# Multi-Clock AXI4-Stream AI Accelerator (RTL-to-GDSII on SKY130)

A parameterizable, multi-clock INT8 sparse matrix-vector AI accelerator designed in Verilog/SystemVerilog and taken from RTL verification through full **OpenLane 2 RTL-to-GDSII** physical implementation on the **SkyWater 130nm (`sky130A`)** PDK.

## Key Architectural Highlights
* **Asynchronous Dual-Clock SoC Partitioning:** Separates a **50 MHz (`20.0 ns`)** AMBA bus domain (`clk_bus`) from a **125 MHz (`8.0 ns`)** compute core domain (`clk_core`).
* **Zero-Skipping INT8 Compute Engine (`zero_skip_mac_engine.v`):** 4-lane signed INT8 dot-product pipeline (`INT32` accumulation) with Stage-1 zero detection that dynamically gates off per-lane clocks on zero weights or activations.
* **Glitch-Free Integrated Clock Gating (`icg_cell.v`):** Negative-level `always_latch` enable gating (`gclk = clk & en_latched`) with DFT `test_en` bypass; verified to infer **zero unintended latches** (`4` ICG latches across `5,810` synthesized cells).
* **Clock-Domain Crossing (CDC) Bridges:**
  * **Data Plane (`axis_async_bridge.v`):** Dual Gray-code asynchronous FIFOs (`async_fifo.v`) with 2-FF synchronizers and bundled `{TLAST, TDATA}` packet framing.
  * **Control Plane (`axi4_lite_csr.v`):** Toggle-pulse CDC synchronizers for `start`/`done` handshakes, W1C status flags, and hardware performance counters.

## AMBA AXI4-Lite Register Map (`clk_bus` Domain)
| Offset | Register | Access | Description |
| :--- | :--- | :--- | :--- |
| `0x00` | `CTRL_REG` | R/W | `[0]` Start pulse (self-clearing), `[1]` Zero-skip enable |
| `0x04` | `STATUS_REG` | RO/W1C | `[0]` Core busy, `[1]` Tile batch done (Write-1-to-Clear) |
| `0x08` | `TILE_COUNT_REG` | R/W | Number of `4x4` INT8 tiles per inference batch |
| `0x0C` | `PERF_CYCLES_REG` | RO | Total active `clk_core` compute cycles |
| `0x10` | `PERF_SKIPPED_REG` | RO | Total MAC operations skipped via per-lane ICG |

## Verification & SKY130 Physical Design Sign-Off
| Metric / Sign-Off Check | Result | Tool / Corner |
| :--- | :--- | :--- |
| **Dynamic Clock-Gating Savings** | **56.25% (`18 / 32` MACs skipped)** | Icarus Verilog (`tb_top_accelerator.v`) |
| **Logic Synthesis & Latch Check** | `5,810` cells, **0 unintended latches** (`4` ICG) | Yosys `0.33` (`synth/synth.ys`) |
| **Die Area & Core Utilization** | `210,125 µm²` (`0.210 mm²`), `49.04%` util (`14,435` cells) | OpenLane 2 (`v2.3.10`) / `sky130_fd_sc_hd` |
| **Typical Corner Timing (`tt_025C_1v80`)** | **`120.3 MHz`** (`+5.695 ns` setup, `+0.210 ns` hold) | OpenSTA (`25 °C`, `1.80 V`) |
| **Fast Corner Timing (`ff_n40C_1v95`)** | `+5.660 ns` setup slack, `+0.124 ns` hold slack | OpenSTA (`-40 °C`, `1.95 V`) |
| **Physical Verification (DRC / LVS)** | **DRC Passed (`0` errors) / LVS Passed** | Magic DRC & Netgen LVS |
| **Post-Route SDF GLS | **Physical Verification (DRC / LVS)** | **DRC Passed (`0` errors) / LVS Passed** | Magic DRC & Netgen LVS | VCD Power** | **-75.0% gated clock power** (`52.8 µW` → `13.2 µW`), `0` SDF errors | Icarus `-gspecify` & OpenSTA `nom.spef` |
| **Formal CDC | **Physical Verification (DRC / LVS)** | **DRC Passed (`0` errors) / LVS Passed** | Magic DRC & Netgen LVS | SVA Coverage** | **SAT Proven (40 steps)**, `0` SVA errors, **`8/8` coverpoints (`84%` RTL)** | Yosys `0.46` SAT & Verilator `5.020` |

## Repository Structure
* `rtl/` — Parameterizable Verilog/SystemVerilog RTL (`icg_cell.v`, `async_fifo.v`, `axi4_lite_csr.v`, `axis_async_bridge.v`, `zero_skip_mac_engine.v`, `axi4_cdc_ai_accelerator_top.v`)
* `tb/` — Unit and full-SoC self-checking testbenches (`tb_cdc_icg.v`, `tb_axi_interfaces.v`, `tb_top_accelerator.v`)
* `synth/` — Yosys gate-level synthesis script and zero-error `CHECK` log
* `openlane/` — Multi-clock SDC timing constraints (`base.sdc`) and OpenLane 2 flow configuration (`config.json`)
* `signoff/` — Final SKY130 physical design metrics (`metrics_sky130.json`) and DRC/LVS manufacturability report

## Verification Waveforms & SKY130 Physical Layout

### 1. Routed SkyWater 130nm GDSII Layout (`0.210 mm²`, DRC/LVS Clean)
![SKY130 GDSII Layout](docs/gdsii_layout_sky130.jpeg)

### 2. Per-Lane Zero-Skipping Integrated Clock Gating (`56.25%` MAC Savings)
![Zero-Skipping ICG Waveform](docs/waveform_zero_skip_icg.jpeg)

### 3. Multi-Clock AXI4-Stream CDC Dataflow (`50 MHz` Bus ↔ `125 MHz` Core)
![Multi-Clock AXI4-Stream CDC Waveform](docs/waveform_top_cdc.jpeg)

## Reproducible Verification Flows (`Makefile`)
Full v2.0 post-route SDF, dynamic power, formal SAT, and SVA coverage metrics are documented in [docs/V2_VERIFICATION_SIGNOFF.md](docs/V2_VERIFICATION_SIGNOFF.md).

```bash
make sim_rtl   # Icarus Verilog full-SoC RTL testbench
make sim_sva   # Verilator 5.020 bound SVA (14 assertions) & 8/8 functional coverage
make formal    # Yosys SAT formal CDC proof of async_fifo (40 steps)
make gls       # Post-route SDF back-annotated gate-level simulation (SKY130)
make power     # OpenSTA VCD dynamic power comparison (ICG_ON vs. ICG_OFF)
