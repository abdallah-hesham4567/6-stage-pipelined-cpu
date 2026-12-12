# Focused ModelSim view showing ONLY SWAP (Temp T + Mux B) zoomed to 125ns-180ns
# Usage (GUI): do sim/ex1_swap_view.do

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/forwarding_unit.vhd
vcom -93 -work work src/alu.vhd
vcom -93 -work work src/ccr.vhd
vcom -93 -work work src/ex1_stage.vhd
vcom -93 -work work tb/ex1_stage_tb.vhd

vsim -voptargs="+acc" work.ex1_stage_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 230
    configure wave -valuecolwidth 120
    configure wave -timelineunits ns

    add wave -divider "SWAP Micro-op 1 -> Micro-op 2 (125ns - 180ns)"
    add wave -color Gold    /ex1_stage_tb/clk
    add wave -radix hex     /ex1_stage_tb/rsrc1_in
    add wave -radix hex     /ex1_stage_tb/rsrc2_in
    add wave -color Green   /ex1_stage_tb/control_in.b_sel
    add wave -color Yellow  /ex1_stage_tb/control_in.t_write
    add wave -color Yellow  /ex1_stage_tb/dut/t_write_en
    add wave -radix hex -color Magenta /ex1_stage_tb/dut/temp_reg
    add wave -radix hex -color Cyan    /ex1_stage_tb/dut/alu_op_b
    add wave -radix hex -color Green   /ex1_stage_tb/alu_result_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom range 125ns 180ns
}
