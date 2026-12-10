# ModelSim Do File for Register File Verification
# Usage (GUI): do sim/register_file_test.do
# Usage (CLI): vsim -c -do "do sim/register_file_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/register_file.vhd
vcom -93 -work work tb/register_file_tb.vhd

vsim -voptargs="+acc" work.register_file_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 210
    configure wave -valuecolwidth 100
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold /register_file_tb/clk
    add wave -color Red /register_file_tb/reset_in

    add wave -divider "Read Ports"
    add wave -radix unsigned /register_file_tb/rsrc1_addr
    add wave -radix hex /register_file_tb/rsrc1_data
    add wave -radix unsigned /register_file_tb/rsrc2_addr
    add wave -radix hex /register_file_tb/rsrc2_data

    add wave -divider "Write Port"
    add wave -radix unsigned /register_file_tb/rdst_addr
    add wave -radix hex /register_file_tb/write_data
    add wave /register_file_tb/reg_write
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
