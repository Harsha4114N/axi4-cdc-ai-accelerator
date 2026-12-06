# v2.0 Post-Route Verification & Physical Sign-Off Report

**Design:** `axi4_cdc_ai_accelerator_top`  
**Process / PDK:** SkyWater 130nm (`sky130A` / `sky130_fd_sc_hd`)  
**Physical Implementation Run:** `RUN_2026-12-03_08-00-03` (OpenLane 2 `v2.3.10`)  
**Clock Domains:** `clk_bus` = `50.0 MHz` (`20.0 ns`), `clk_core` = `125.0 MHz` (`8.0 ns`)

---

## 1. Executive Sign-Off Summary

| Verification Pillar | Tooling & Collateral | Status | Key Quantitative Result |
| :--- | :--- | :---: | :--- |
| **Post-Route SDF GLS** | Icarus Verilog (`-gspecify -Ttyp`, `nom_tt_025C_1v80.sdf`, `.pnl.v`) | **PASS** | `0` errors across 2-tile (`56.25%` sparsity) and 16-tile (`75.0%` sparsity, `383` core cycles) workloads |
| **Post-Route VCD Power** | OpenSTA `read_vcd` (`tt_025C_1v80`, `nom.spef`) | **PASS** | **`-75.0%`** gated lane clock power (`52.8 µW` → `13.2 µW`), **`-16.8%`** sequential switching (`114.0 µW` → `94.8 µW`) |
| **Formal CDC Proof** | Yosys `0.46` SAT (`memory_map` + `clk2fflogic`, `40` steps) | **PROVEN** | `0` counterexamples across `676,741` vars / `1,790,106` clauses + non-vacuous `wfull` cover witness |
| **SVA & Coverage** | Verilator `5.020` (`--assert --coverage`) | **PASS** | `0` SVA failures across 14 properties; **`8/8 (100%)`** functional coverpoints; **`84.0%`** (`395/466`) RTL coverage |
| **Physical Sign-Off** | OpenSTA, Magic DRC, Netgen LVS | **PASS** | `120.3 MHz` (`+5.695 ns` setup, `+0.210 ns` hold), `0.210 mm²` (`14,435` cells), `0` DRC/LVS errors |

---

## 2. Post-Route VCD Dynamic Power Analysis (`ICG_ON` vs. `ICG_OFF`)

Evaluated in OpenSTA using post-route parasitic extraction (`nom.spef`) and gate-level VCD switching activity over a 16-tile sparse inference stream (`75.0%` activation sparsity = `192 / 256` MAC operations skipped):

| Power Component | `ICG_OFF` (Bypass) | `ICG_ON` (Zero-Skip) | Delta / Savings |
| :--- | :---: | :---: | :---: |
| **Gated Lane Clock Trees (`u_lane_icg`)** | `52.8 µW` | `13.2 µW` | **`-75.0%`** |
| **Full-Chip Sequential Switching** | `114.0 µW` | `94.8 µW` | **`-16.8%`** |
| **Full-Chip Total Power (`1.80 V`, `25 °C`)** | `7.59 mW` | `7.51 mW` | **`-1.05%`** |

---

## 3. Formal CDC Verification (`async_fifo.v`)

Bounded model checking (`formal/async_fifo_formal.sv`, `formal/async_fifo.sby`) proved six invariants over 40 arbitrary asynchronous `wclk`/`rclk` steps:
1. **Gray-Code Single-Bit Transitions:** `$countones(wptr ^ prev_wptr) <= 1` and `$countones(rptr ^ prev_rptr) <= 1`.
2. **Strict Occupancy Bounds:** True fill level `wbin - rbin` remains within `[0, 16]` with zero overflow or underflow.
3. **Conservative CDC Flag Safety:** `wfull` is guaranteed asserted whenever `wbin - rbin == 16`, and `rempty` whenever `wbin - rbin == 0`.
4. **Symbolic `anyconst` Payload Integrity:** Any 32-bit word written into an arbitrary symbolic slot `f_watch_addr` emerges intact on `rdata` upon readback.
5. **Non-Vacuity Witness:** SAT reachability (`-set wfull 1`) confirmed full-FIFO assertion within 36 clock steps.

---

## 4. Concurrent SVA & Functional Coverage (`tb/sva_accelerator_bind.sv`)

- **14 Concurrent SVA Properties (`0` failures):** Verified AXI4-Lite (`AW`, `W`, `B`, `AR`, `R`) and AXI4-Stream (`S_AXIS`, `M_AXIS`) handshake payload stability under stall, `OKAY` response codes, `in_fifo_full -> !s_axis_tready` backpressure, single-cycle `done_pulse`, and per-lane `lane_en_s1` ICG gating.
- **8 / 8 (100%) Functional Coverpoints Hit:** `in_fifo_full` (`12`), downstream `m_axis` backpressure (`14`), `bus_soft_reset` (`6`), all-zero beat `4'hF` (`30`), all-active beat `4'h0` (`1`), mixed lane sparsity (`9`), `ICG_OFF` zero-beat bypass (`11`), and multi-tile `TLAST` chaining (`11`).
- **Module RTL Coverage (`395 / 466` = `84.0%`):** `async_fifo.v` (`95.8%`), `axis_async_bridge.v` (`95.8%`), `zero_skip_mac_engine.v` (`92.7%`), `icg_cell.v` (`88.9%`), `axi4_cdc_ai_accelerator_top.v` (`80.9%`), `axi4_lite_csr.v` (`66.3%`).
