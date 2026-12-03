# ModelSim Do File for Hazard Detection Unit + Fetch/Control/Branch Verification
# Usage (GUI): do sim/hazard_test.do
# Usage (CLI): vsim -c -do "do sim/hazard_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/interrupt_fsm.vhd
vcom -93 -work work src/fetch_stage.vhd
vcom -93 -work work src/control_unit.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work src/hazard_unit.vhd
vcom -93 -work work tb/hazard_unit_tb.vhd

vsim -voptargs="+acc" work.hazard_unit_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold   /hazard_unit_tb/clk
    add wave -color Red    /hazard_unit_tb/reset_in

    add wave -divider "Fetch & Decode"
    add wave -radix hex -color Cyan /hazard_unit_tb/pc_out
    add wave -radix hex             /hazard_unit_tb/if_id_inst
    add wave -color Green           /hazard_unit_tb/if_id_fdvalid
    add wave                        /hazard_unit_tb/is_swap_id
    add wave                        /hazard_unit_tb/swap_phase

    add wave -divider "Hazard Unit Inputs"
    add wave               /hazard_unit_tb/e1_rsrc1
    add wave               /hazard_unit_tb/e1_rsrc2
    add wave               /hazard_unit_tb/e1_wait
    add wave               /hazard_unit_tb/e2_rdst
    add wave               /hazard_unit_tb/e2_mem_read
    add wave               /hazard_unit_tb/m_rdst
    add wave               /hazard_unit_tb/m_mem_read
    add wave               /hazard_unit_tb/branch_taken
    add wave               /hazard_unit_tb/halt_e2

    add wave -divider "Hazard Unit Outputs"
    add wave -color Orange /hazard_unit_tb/stall_out
    add wave -color Orange /hazard_unit_tb/swap_hold_out
    add wave -color Red    /hazard_unit_tb/bubble_e1_e2
    add wave -color Red    /hazard_unit_tb/flush_out
    add wave               /hazard_unit_tb/swap_busy_out
    add wave               /hazard_unit_tb/busy_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
