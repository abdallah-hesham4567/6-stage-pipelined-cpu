# ModelSim Do File for Execute-1 Stage Verification
# Usage (GUI): do sim/ex1_test.do
# Usage (CLI): vsim -c -do "do sim/ex1_test.do; quit -f"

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
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock, Reset, and Gating"
    add wave -color Gold /ex1_stage_tb/clk
    add wave -color Red /ex1_stage_tb/reset_in
    add wave /ex1_stage_tb/valid_in
    add wave /ex1_stage_tb/kill_in

    add wave -divider "ID/EX1 Inputs"
    add wave -radix symbolic /ex1_stage_tb/control_in
    add wave -color Yellow /ex1_stage_tb/control_in.alu_op
    add wave -color Green /ex1_stage_tb/control_in.b_sel
    add wave -color Green /ex1_stage_tb/control_in.t_write
    add wave /ex1_stage_tb/rsrc1_addr
    add wave /ex1_stage_tb/rsrc2_addr
    add wave /ex1_stage_tb/rdst_in
    add wave -radix hex /ex1_stage_tb/rsrc1_in
    add wave -radix hex /ex1_stage_tb/rsrc2_in
    add wave -radix hex /ex1_stage_tb/imm_in
    add wave -radix hex /ex1_stage_tb/in_port

    add wave -divider "Forwarding & ALU"
    add wave /ex1_stage_tb/dut/fwd_a_sel
    add wave /ex1_stage_tb/dut/fwd_b_sel
    add wave -radix hex /ex1_stage_tb/dut/fwd_a_val
    add wave -radix hex /ex1_stage_tb/dut/fwd_b_val
    add wave -radix hex /ex1_stage_tb/dut/alu_op_b
    add wave -radix hex -color Green /ex1_stage_tb/alu_result_out
    add wave -radix hex /ex1_stage_tb/imm_out

    add wave -divider "CCR, Temp T, and OUT.PORT"
    add wave -radix binary -color Orange /ex1_stage_tb/ccr_out
    add wave -radix binary /ex1_stage_tb/shadow_ccr_out
    add wave -color Yellow /ex1_stage_tb/dut/t_write_en
    add wave -radix hex -color Magenta /ex1_stage_tb/dut/temp_reg
    add wave -radix hex -color Cyan /ex1_stage_tb/out_port

    add wave -divider "EX1/EX2 Outputs"
    add wave -radix symbolic /ex1_stage_tb/control_out
    add wave -radix hex /ex1_stage_tb/rsrc1_out
    add wave -radix hex /ex1_stage_tb/rsrc2_out
    add wave /ex1_stage_tb/rdst_out
    add wave -radix hex /ex1_stage_tb/pcn_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
