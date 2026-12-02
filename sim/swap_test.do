# ModelSim Do File for SWAP FSM + Fetch/Control/Hazard Verification
# Usage (GUI): do sim/swap_test.do
# Usage (CLI): vsim -c -do "do sim/swap_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/interrupt_fsm.vhd
vcom -93 -work work src/fetch_stage.vhd
vcom -93 -work work src/control_unit.vhd
vcom -93 -work work src/swap_fsm.vhd
vcom -93 -work work src/hazard_unit.vhd
vcom -93 -work work tb/swap_fsm_tb.vhd

vsim -voptargs="+acc" work.swap_fsm_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold   /swap_fsm_tb/clk
    add wave -color Red    /swap_fsm_tb/reset_in

    add wave -divider "Fetch & IF/ID"
    add wave -radix hex -color Cyan /swap_fsm_tb/pc_out
    add wave -radix hex             /swap_fsm_tb/if_id_inst
    add wave -color Green           /swap_fsm_tb/if_id_fdvalid

    add wave -divider "SWAP FSM & Control"
    add wave               /swap_fsm_tb/is_swap_id
    add wave -color Orange /swap_fsm_tb/swap_phase
    add wave -color Green  /swap_fsm_tb/ctrl_id.t_write
    add wave -color Green  /swap_fsm_tb/ctrl_id.b_sel
    add wave               /swap_fsm_tb/swap_hold_out
    add wave               /swap_fsm_tb/swap_busy_out

    add wave -divider "Stall & Flush Guards"
    add wave               /swap_fsm_tb/stall_out
    add wave -color Red    /swap_fsm_tb/flush_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
