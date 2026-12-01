# ModelSim Do File for Fetch Stage & PC Unit Verification
# Usage (GUI): do sim/fetch_test.do
# Usage (CLI): vsim -c -do "do sim/fetch_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

# Compile VHDL-93 sources cleanly (Quartus Prime Lite 16.1 compatible)
vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/interrupt_fsm.vhd
vcom -93 -work work src/fetch_stage.vhd
vcom -93 -work work tb/fetch_stage_tb.vhd

# Start simulation
vsim -voptargs="+acc" work.fetch_stage_tb

# Clean Waveform Setup (only in GUI mode)
if {[batch_mode] == 0} {
    configure wave -namecolwidth 230
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Global Inputs"
    add wave -color Gold     /fetch_stage_tb/clk
    add wave -color Red      /fetch_stage_tb/reset_in
    add wave -color Orange   /fetch_stage_tb/intr_in

    add wave -divider "PC & Memory Interface"
    add wave -radix hex -color Cyan   /fetch_stage_tb/pc_out
    add wave -radix hex               /fetch_stage_tb/mem_addr_out
    add wave -radix hex               /fetch_stage_tb/ram_data_in

    add wave -divider "IF/ID Pipeline Output"
    add wave -radix hex -color Green  /fetch_stage_tb/if_id_inst
    add wave -color Green             /fetch_stage_tb/if_id_fdvalid
    add wave -radix hex               /fetch_stage_tb/if_id_pcn
    add wave                          /fetch_stage_tb/halted_out

    add wave -divider "Hazards & Control Inputs"
    add wave /fetch_stage_tb/m_mem_read
    add wave /fetch_stage_tb/m_mem_write
    add wave -radix hex /fetch_stage_tb/m_mem_addr
    add wave /fetch_stage_tb/stall_in
    add wave /fetch_stage_tb/swap_hold_in
    add wave /fetch_stage_tb/decode_stop_fetch
    add wave /fetch_stage_tb/br_in_flight
    add wave /fetch_stage_tb/branch_taken
    add wave -radix hex /fetch_stage_tb/branch_target
    add wave /fetch_stage_tb/halt_e2
    add wave /fetch_stage_tb/wb_pc_load

    add wave -divider "Interrupt FSM Status"
    add wave /fetch_stage_tb/dut/u_interrupt_fsm/state_reg
    add wave /fetch_stage_tb/dut/u_interrupt_fsm/pending_reg
    add wave /fetch_stage_tb/intr_push_en
    add wave /fetch_stage_tb/intr_save_flags
    add wave /fetch_stage_tb/intr_in_isr
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
