set lib_path [lindex [glob /volare/volare/sky130/versions/*/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib] 0]
read_liberty $lib_path
read_verilog openlane/runs/RUN_2026-12-03_08-00-03/final/nl/axi4_cdc_ai_accelerator_top.nl.v
link_design axi4_cdc_ai_accelerator_top
read_spef openlane/runs/RUN_2026-12-03_08-00-03/final/spef/nom/axi4_cdc_ai_accelerator_top.nom.spef
read_sdc openlane/base.sdc
read_vcd -scope tb_gls_power_bench/dut $::env(VCD_FILE)
puts "================ $::env(MODE_LABEL) : FULL CHIP ================"
report_power
puts "================ $::env(MODE_LABEL) : U_ENGINE_CELLS ================"
report_power -instances [get_cells *u_engine*]
exit
