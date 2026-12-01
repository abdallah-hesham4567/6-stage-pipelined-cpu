# ModelSim Do File for CCR + Shadow CCR + Branch Unit Verification
# Usage (GUI): do sim/ccr_test.do
# Usage (CLI): vsim -c -do "do sim/ccr_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/ccr.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work tb/ccr_tb.vhd

vsim -voptargs="+acc" work.ccr_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 210
    configure wave -valuecolwidth 90
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold  /ccr_tb/clk
    add wave -color Red   /ccr_tb/reset_in

    add wave -divider "E1 Flag Inputs"
    add wave              /ccr_tb/flag_ctl
    add wave -color Cyan  /ccr_tb/alu_flags

    add wave -divider "CCR & Shadow CCR"
    add wave -color Green /ccr_tb/ccr_out
    add wave -color Orange /ccr_tb/shadow_out

    add wave -divider "Branch Unit & Interrupt"
    add wave              /ccr_tb/is_branch
    add wave              /ccr_tb/branch_cond
    add wave -color Green /ccr_tb/branch_taken
    add wave -color Red   /ccr_tb/flag_clr
    add wave              /ccr_tb/save_flags
    add wave              /ccr_tb/rti_e2
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
