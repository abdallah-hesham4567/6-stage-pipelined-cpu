# ModelSim Do File for Forwarding Unit + Integrated Datapath Verification
# Usage (GUI): do sim/forwarding_test.do
# Usage (CLI): vsim -c -do "do sim/forwarding_test.do; quit -f"

if {![file exists work]} {
    vlib work
}
vmap work work

vcom -93 -work work src/cpu_pkg.vhd
vcom -93 -work work src/forwarding_unit.vhd
vcom -93 -work work src/control_unit.vhd
vcom -93 -work work src/alu.vhd
vcom -93 -work work src/ccr.vhd
vcom -93 -work work src/branch_unit.vhd
vcom -93 -work work tb/forwarding_unit_tb.vhd

vsim -voptargs="+acc" work.forwarding_unit_tb

if {[batch_mode] == 0} {
    configure wave -namecolwidth 220
    configure wave -valuecolwidth 110
    configure wave -timelineunits ns

    add wave -divider "Clock & Reset"
    add wave -color Gold   /forwarding_unit_tb/clk
    add wave -color Red    /forwarding_unit_tb/reset_in

    add wave -divider "Forwarding Comparators"
    add wave               /forwarding_unit_tb/e1_rsrc1
    add wave               /forwarding_unit_tb/e1_rsrc2
    add wave               /forwarding_unit_tb/e2_rdst
    add wave               /forwarding_unit_tb/e2_reg_write
    add wave               /forwarding_unit_tb/e2_mem_read
    add wave               /forwarding_unit_tb/m_rdst
    add wave               /forwarding_unit_tb/m_reg_write
    add wave               /forwarding_unit_tb/m_mem_read
    add wave               /forwarding_unit_tb/wb_rdst
    add wave               /forwarding_unit_tb/wb_reg_write

    add wave -divider "Forwarding Select & Muxed Operands"
    add wave -color Cyan   /forwarding_unit_tb/fwd_a_sel
    add wave -color Cyan   /forwarding_unit_tb/fwd_b_sel
    add wave -radix hex    /forwarding_unit_tb/mux_a_out
    add wave -radix hex    /forwarding_unit_tb/mux_b_out

    add wave -divider "Live Control -> ALU -> CCR -> Branch"
    add wave               /forwarding_unit_tb/opcode
    add wave -radix hex -color Green /forwarding_unit_tb/alu_res
    add wave -color Orange /forwarding_unit_tb/ccr_out
    add wave -color Green  /forwarding_unit_tb/branch_taken
}

run -all

if {[batch_mode] == 0} {
    wave zoom full
}
