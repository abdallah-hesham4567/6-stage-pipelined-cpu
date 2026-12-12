if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/control_unit.vhd
vcom -93 -work work src/register_file.vhd
vcom -93 -work work src/swap_fsm.vhd
vcom -93 -work work src/decode_stage.vhd
vcom -93 -work work tb/decode_stage_tb.vhd

vsim -voptargs="+acc" work.decode_stage_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Instruction"
    add wave -color Gold /decode_stage_tb/clk
    add wave -color Red /decode_stage_tb/reset_in
    add wave -radix hex /decode_stage_tb/instruction
    add wave /decode_stage_tb/fd_valid_in
    add wave /decode_stage_tb/fd_valid_out

    add wave -divider "Decoded Fields"
    add wave /decode_stage_tb/rdst_out
    add wave /decode_stage_tb/imm_out
    add wave -radix hex /decode_stage_tb/rsrc1_data
    add wave -radix hex /decode_stage_tb/rsrc2_data
    add wave -radix hex /decode_stage_tb/pcn_out
    add wave /decode_stage_tb/wait_out

    add wave -divider "Control Signals"
    add wave /decode_stage_tb/control_out.alu_op
    add wave /decode_stage_tb/control_out.b_sel
    add wave /decode_stage_tb/control_out.reg_write
    add wave /decode_stage_tb/control_out.mem_read
    add wave /decode_stage_tb/control_out.mem_write
    add wave /decode_stage_tb/control_out.wb_sel
    add wave /decode_stage_tb/control_out.SelPcn
    add wave /decode_stage_tb/control_out.t_write
    add wave /decode_stage_tb/decode_stop_fetch
    add wave /decode_stage_tb/br_in_id

    add wave -divider "SWAP Sequencer"
    add wave /decode_stage_tb/is_swap
    add wave /decode_stage_tb/swap_phase
    add wave /decode_stage_tb/stall_in
    add wave /decode_stage_tb/flush_in
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
