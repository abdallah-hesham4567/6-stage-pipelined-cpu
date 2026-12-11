# ModelSim Do File for Write-Back Stage Verification
# Usage (GUI): do sim/wb_stage_test.do
# Usage (CLI): vsim -c -do "do sim/wb_stage_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/wb_stage.vhd
vcom -93 -work work tb/wb_stage_tb.vhd

vsim -voptargs="+acc" work.wb_stage_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 120
    configure wave -timelineunits ns

    add wave -divider "MEM/WB Inputs"
    add wave -radix symbolic /wb_stage_tb/control_in
    add wave -radix hex /wb_stage_tb/alu_result_in
    add wave -radix hex /wb_stage_tb/ram_data_in
    add wave -radix hex /wb_stage_tb/rdst_in

    add wave -divider "Register File Write Port"
    add wave /wb_stage_tb/reg_write_out
    add wave -radix hex /wb_stage_tb/write_data_out
    add wave -radix hex /wb_stage_tb/rdst_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
