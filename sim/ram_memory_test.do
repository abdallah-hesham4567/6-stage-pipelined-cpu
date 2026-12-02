# ModelSim Do File for RAM Memory Verification
# Usage (GUI): do sim/ram_memory_test.do
# Usage (CLI): vsim -c -do "do sim/ram_memory_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/ram_memory.vhd
vcom -93 -work work tb/ram_memory_tb.vhd

vsim -voptargs="+acc" work.ram_memory_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 200
    configure wave -valuecolwidth 100
    configure wave -timelineunits ns

    add wave -divider "Clock & RAM Controls"
    add wave -color Gold /ram_memory_tb/clk
    add wave -radix hex /ram_memory_tb/address
    add wave /ram_memory_tb/mem_read
    add wave /ram_memory_tb/mem_write

    add wave -divider "RAM Data"
    add wave -radix hex /ram_memory_tb/data
    add wave -radix hex -color Green /ram_memory_tb/q
    add wave -divider "Internal RAM Array"
    add wave -radix hex /ram_memory_tb/dut/ram
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
