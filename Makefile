RTL_SRCS = rtl/async_fifo.v rtl/axi4_lite_csr.v rtl/axis_async_bridge.v \
	       rtl/icg_cell.v rtl/zero_skip_mac_engine.v rtl/axi4_cdc_ai_accelerator_top.v
RUN_DIR  = openlane/runs/RUN_2026-12-03_08-00-03
OL2_IMG  = ghcr.io/efabless/openlane2:2.3.10

.PHONY: all sim_rtl sim_sva formal gls power clean

all: sim_rtl sim_sva

sim_rtl:
	mkdir -p sim
	iverilog -g2012 -o sim/top_accelerator.vvp $(RTL_SRCS) tb/tb_top_accelerator.v
	vvp sim/top_accelerator.vvp

sim_sva:
	mkdir -p logs sim/verilator_obj
	verilator --binary --assert --coverage -Wno-lint -Wno-INITIALDLY -Wno-COMBDLY -Wno-MULTIDRIVEN \
	    --top-module tb_verilator_sva_cov --Mdir sim/verilator_obj \
	    $(RTL_SRCS) tb/sva_accelerator_bind.sv tb/tb_verilator_sva_cov.sv
	sed -i '1i #include "verilated_cov.h"' sim/verilator_obj/Vtb_verilator_sva_cov__main.cpp
	sed -i 's/return 0;/Verilated::threadContextp()->coveragep()->write("logs\/coverage.dat"); return 0;/' sim/verilator_obj/Vtb_verilator_sva_cov__main.cpp
	$(MAKE) -j4 -C sim/verilator_obj -f Vtb_verilator_sva_cov.mk
	./sim/verilator_obj/Vtb_verilator_sva_cov
	rm -rf logs/annotated_cov
	verilator_coverage --annotate logs/annotated_cov --annotate-min 1 logs/coverage.dat

formal:
	docker run --rm -v "$(CURDIR):/work" -w /work $(OL2_IMG) \
	    yosys -p "read_verilog -formal rtl/async_fifo.v; read_verilog -sv -formal formal/async_fifo_formal.sv; prep -top async_fifo; memory_map; clk2fflogic; opt_clean; sat -prove-asserts -verify -seq 40"

gls:
	docker run --rm -v "$(CURDIR):/work" -w /work $(OL2_IMG) bash -c ' \
	    PDK_V=$$(dirname $$(find /root/.volare -name primitives.v | head -n 1)); \
	    iverilog -gspecify -Ttyp -DFUNCTIONAL -DUNIT_DELAY=#0.05 -o sim/gls_sdf.vvp \
	    $$PDK_V/primitives.v $$PDK_V/sky130_fd_sc_hd.v $(RUN_DIR)/final/pnl/axi4_cdc_ai_accelerator_top.pnl.v tb/tb_gls_sdf.v && \
	    vvp sim/gls_sdf.vvp'

power:
	docker run --rm -v "$(CURDIR):/work" -w /work $(OL2_IMG) sta -exit scripts/sta_vcd_power.tcl

clean:
	rm -rf sim/*.vvp sim/*.vcd sim/verilator_obj logs/*.dat logs/annotated_cov
