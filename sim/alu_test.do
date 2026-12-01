# ModelSim Do File for Integrated ALU + CCR + Branch Unit Verification
# Usage (GUI): do sim/alu_test.do
# Usage (CLI): vsim -c -do "do sim/alu_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/alu.vhd
vcom -93 -work work src/ccr.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work tb/alu_tb.vhd

vsim -voptargs="+acc" work.alu_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 210
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold   /alu_tb/clk
    add wave -color Red    /alu_tb/reset_in

    add wave -divider "ALU (E1)"
    add wave               /alu_tb/alu_op
    add wave -radix hex    /alu_tb/op_a
    add wave -radix hex    /alu_tb/op_b
    add wave -radix hex -color Cyan /alu_tb/result
    add wave -color Orange /alu_tb/alu_flags

    add wave -divider "CCR & Branch Unit (E1/E2)"
    add wave               /alu_tb/flag_ctl
    add wave -color Green  /alu_tb/ccr_out
    add wave               /alu_tb/is_branch
    add wave               /alu_tb/branch_cond
    add wave -color Green  /alu_tb/branch_taken
    add wave -color Red    /alu_tb/flag_clr
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
