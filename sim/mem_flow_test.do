# ModelSim Do File for Memory-Stage and RAM Flow Verification
# Usage (GUI): do sim/mem_flow_test.do
# Usage (CLI): vsim -c -do "do sim/mem_flow_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/ram_memory.vhd
vcom -93 -work work src/mem_stage.vhd
vcom -93 -work work tb/ex2_mem_wb_tb.vhd

vsim -voptargs="+acc" work.ex2_mem_wb_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 120
    configure wave -timelineunits ns

    add wave -divider "Clock and EX2/MEM Controls"
    add wave -color Gold /ex2_mem_wb_tb/clk
    add wave /ex2_mem_wb_tb/control_in
    add wave -radix hex /ex2_mem_wb_tb/rdst_in
    add wave -radix hex /ex2_mem_wb_tb/result_in
    add wave -radix hex /ex2_mem_wb_tb/mem_addr_in
    add wave -radix hex /ex2_mem_wb_tb/pcn_in

    add wave -divider "Shared RAM Request and Data"
    add wave /ex2_mem_wb_tb/m_mem_read
    add wave /ex2_mem_wb_tb/m_mem_write
    add wave -radix hex /ex2_mem_wb_tb/m_mem_addr
    add wave -radix hex /ex2_mem_wb_tb/store_data_in
    add wave -radix hex /ex2_mem_wb_tb/store_data_out
    add wave -radix hex /ex2_mem_wb_tb/ram_q

    add wave -divider "Combinational Inputs to MEM/WB Register"
    add wave /ex2_mem_wb_tb/control_out
    add wave -radix hex /ex2_mem_wb_tb/rdst_out
    add wave -radix hex /ex2_mem_wb_tb/result_out
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
