# ModelSim Do File for Execute-2 Stage Verification
# Usage (GUI): do sim/ex2_stage_test.do
# Usage (CLI): vsim -c -do "do sim/ex2_stage_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work src/sp_unit.vhd
vcom -93 -work work src/ex2_stage.vhd
vcom -93 -work work tb/ex2_stage_tb.vhd

vsim -voptargs="+acc" work.ex2_stage_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 100
    configure wave -timelineunits ns

    add wave -divider "Clock, Reset, and E2 Inputs"
    add wave -color Gold /ex2_stage_tb/clk
    add wave -color Red /ex2_stage_tb/reset_in
    add wave -radix symbolic /ex2_stage_tb/control_in
    add wave -radix hex /ex2_stage_tb/ALU_result_in
    add wave -radix hex /ex2_stage_tb/rsrc1_in
    add wave -radix hex /ex2_stage_tb/imm_in
    add wave -radix hex /ex2_stage_tb/CCR_in

    add wave -divider "Address and Stack"
    add wave -radix hex -color Green /ex2_stage_tb/mem_addr_out
    add wave -radix hex -color Orange /ex2_stage_tb/sp_out
    add wave -radix hex /ex2_stage_tb/rsrc2_in
    add wave -radix hex /ex2_stage_tb/store_data_out

    add wave -divider "Branch and CCR Controls"
    add wave /ex2_stage_tb/branch_taken
    add wave -radix hex /ex2_stage_tb/branch_target
    add wave -radix binary /ex2_stage_tb/flag_clr
    add wave /ex2_stage_tb/save_flags_out
    add wave /ex2_stage_tb/rti_e2_out

    add wave -divider "MEM/WB Boundary Outputs"
    add wave -radix symbolic /ex2_stage_tb/control_out
    add wave -radix hex /ex2_stage_tb/result_out
    add wave -radix hex /ex2_stage_tb/rdst_out
    add wave -radix hex /ex2_stage_tb/pcn_out

    add wave -divider "Interrupt Push"
    add wave /ex2_stage_tb/intr_push_in
    add wave /ex2_stage_tb/intr_save_flags_in
    add wave -radix hex /ex2_stage_tb/intr_pcn_in
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
