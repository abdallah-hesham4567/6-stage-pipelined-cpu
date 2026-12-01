# ModelSim Do File for Stack Pointer (SP) Unit Verification
# Usage (GUI): do sim/sp_unit_test.do
# Usage (CLI): vsim -c -do "do sim/sp_unit_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/sp_unit.vhd
vcom -93 -work work tb/sp_unit_tb.vhd

vsim -voptargs="+acc" work.sp_unit_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 200
    configure wave -valuecolwidth 100
    configure wave -timelineunits ns

    add wave -divider "Clock & Control"
    add wave -color Gold   /sp_unit_tb/clk
    add wave -color Red    /sp_unit_tb/reset_in
    add wave -color Cyan   /sp_unit_tb/stack_op

    add wave -divider "SP Outputs"
    add wave -radix hex -color Green  /sp_unit_tb/sp_out
    add wave -radix hex -color Orange /sp_unit_tb/sp_plus1_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
