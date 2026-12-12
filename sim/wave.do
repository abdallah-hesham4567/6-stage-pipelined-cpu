# Run from the repository root with "do sim/wave.do".
onerror {quit -code 1}

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
foreach unit {alu branch_unit ccr control_unit forwarding_unit hazard_unit interrupt_fsm ram_memory register_file sp_unit swap_fsm} {
    vcom -93 -work work src/$unit.vhd
}
foreach unit {pipe_reg_generic IF_ID ID_E1 E1_E2 E2_M M_WB} {
    vcom -93 -work work src/pipeline_registers/$unit.vhd
}
foreach unit {fetch_stage decode_stage ex1_stage ex2_stage mem_stage wb_stage processor_top} {
    vcom -93 -work work src/$unit.vhd
}
vcom -93 -work work tb/processor_tb.vhd

vsim -voptargs="+acc" work.processor_tb
if {![batch_mode]} {
    configure wave -timelineunits ns
    add wave /processor_tb/clk /processor_tb/reset_in /processor_tb/intr_in
    add wave -radix hex /processor_tb/dut/pc /processor_tb/dut/sp
    add wave -radix binary -label CCR /processor_tb/dut/ccr_flags
    for {set index 0} {$index < 8} {incr index} {
        add wave -radix hex -label R$index /processor_tb/dut/u_decode/u_register_file/registers($index)
    }
    add wave -radix hex /processor_tb/in_port /processor_tb/out_port
}

run -all

if {![batch_mode]} {
    wave zoom full
}
