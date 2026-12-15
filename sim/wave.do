# From the repository root, use "do sim/wave.do" for the built-in regression.
# For any assembled program, use "do sim/wave.do HEX_FILE ?RUN_NS? ?DYNAMIC? ?INPUT_HEX?".
onerror {quit -code 1}

set run_program [info exists 1]
if {$run_program} {
    set program_file $1
    set run_ns 10000
    set dynamic false
    set input_hex 00000000
    if {[info exists 2]} {set run_ns $2}
    if {[info exists 3]} {set dynamic $3}
    if {[info exists 4]} {set input_hex $4}

    if {[info exists 5] || ![regexp {^[1-9][0-9]*$} $run_ns] ||
        $dynamic ni {true false} || ![regexp {^[0-9a-fA-F]{8}$} $input_hex]} {
        error "Usage: do sim/wave.do HEX_FILE ?RUN_NS? ?true|false? ?INPUT_HEX_8_DIGITS?"
    }
    if {![file isfile $program_file] || ![file readable $program_file]} {
        error "Cannot read program HEX file: $program_file"
    }
}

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
if {$run_program} {
    set program_generic [format {-G/processor_top/PROGRAM_FILE="%s"} $program_file]
    vsim -voptargs="+acc" $program_generic \
        "-G/processor_top/DYNAMIC_BRANCH_PREDICTION=$dynamic" work.processor_top
    set io_path /processor_top
    set cpu_path /processor_top

    binary scan [binary format H8 $input_hex] B32 input_bits
    force -freeze $io_path/clk 0 0 ns, 1 5 ns -repeat 10 ns
    force -freeze $io_path/reset_in 1 0 ns, 0 20 ns
    force -freeze $io_path/intr_in 0
    force -freeze $io_path/in_port $input_bits
} else {
    vcom -93 -work work tb/processor_tb.vhd
    vsim -voptargs="+acc" work.processor_tb
    set io_path /processor_tb
    set cpu_path /processor_tb/dut
}

set control_signals [list $io_path/clk $io_path/reset_in $io_path/intr_in]
set registers {}
for {set index 0} {$index < 8} {incr index} {
    lappend registers ${cpu_path}/u_decode/u_register_file/registers($index)
}
if {![batch_mode]} {
    configure wave -timelineunits ns
    add wave {*}$control_signals
    add wave -radix hex $cpu_path/pc $cpu_path/sp
    add wave -radix binary -label CCR $cpu_path/ccr_flags
    for {set index 0} {$index < 8} {incr index} {
        add wave -radix hex -label R$index [lindex $registers $index]
    }
    add wave -radix hex $io_path/in_port $io_path/out_port
} elseif {$run_program} {
    log {*}$control_signals $cpu_path/pc $cpu_path/sp $cpu_path/ccr_flags \
        {*}$registers $io_path/in_port $io_path/out_port
}

if {$run_program} {
    run $run_ns ns
} else {
    run -all
}

if {![batch_mode]} {
    wave zoom full
}
