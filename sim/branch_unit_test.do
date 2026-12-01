# ModelSim Do File for Branch Unit Verification
# Usage (GUI): do sim/branch_unit_test.do
# Usage (CLI): vsim -c -do "do sim/branch_unit_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work tb/branch_unit_tb.vhd

vsim -voptargs="+acc" work.branch_unit_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 200
    configure wave -valuecolwidth 90
    configure wave -timelineunits ns

    add wave -divider "Branch Unit Inputs"
    add wave -color Gold   /branch_unit_tb/is_branch
    add wave -color Cyan   /branch_unit_tb/branch_cond
    add wave -color Orange /branch_unit_tb/ccr

    add wave -divider "Branch Unit Outputs"
    add wave -color Green  /branch_unit_tb/branch_taken
    add wave -color Red    /branch_unit_tb/flag_clr
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
