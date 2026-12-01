# ModelSim Do File for Control Unit + Integrated ALU/CCR/Branch Verification
# Usage (GUI): do sim/control_unit_test.do
# Usage (CLI): vsim -c -do "do sim/control_unit_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/control_unit.vhd
vcom -93 -work work src/alu.vhd
vcom -93 -work work src/ccr.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work tb/control_unit_tb.vhd

vsim -voptargs="+acc" work.control_unit_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 210
    configure wave -valuecolwidth 100
    configure wave -timelineunits ns

    add wave -divider "Clock & Opcode"
    add wave -color Gold   /control_unit_tb/clk
    add wave -color Red    /control_unit_tb/reset_in
    add wave -color Cyan   /control_unit_tb/opcode
    add wave               /control_unit_tb/swap_phase
    add wave               /control_unit_tb/is_two_word
    add wave               /control_unit_tb/decode_stop_fetch

    add wave -divider "Decoded Control Signals"
    add wave               /control_unit_tb/ctrl.alu_op
    add wave               /control_unit_tb/ctrl.b_sel
    add wave               /control_unit_tb/ctrl.flag_ctl
    add wave               /control_unit_tb/ctrl.reg_write
    add wave               /control_unit_tb/ctrl.mem_read
    add wave               /control_unit_tb/ctrl.mem_write
    add wave               /control_unit_tb/ctrl.stack_op
    add wave               /control_unit_tb/ctrl.is_branch

    add wave -divider "Live ALU -> CCR -> Branch"
    add wave -radix hex    /control_unit_tb/alu_res
    add wave -color Green  /control_unit_tb/ccr_out
    add wave -color Green  /control_unit_tb/branch_taken
    add wave -color Red    /control_unit_tb/flag_clr
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
