# From the repository root, use "do sim/wave.do" for the built-in regression.
# For an assembled program, use:
#   do sim/wave.do HEX_FILE ?RUN_NS? ?DYNAMIC? ?INPUT_HEX? ?PCN:INPUT_HEX,...?
# INPUT events are applied when the matching valid instruction enters EX1.
onerror {quit -code 1}

set run_program [info exists 1]
if {$run_program} {
    set program_file $1
    set run_ns 10000
    set dynamic false
    set input_hex 00000000
    set input_events {}
    if {[info exists 2]} {set run_ns $2}
    if {[info exists 3]} {set dynamic $3}
    if {[info exists 4]} {set input_hex $4}
    if {[info exists 5]} {set input_events $5}

    if {![regexp {^[1-9][0-9]*$} $run_ns] ||
        $dynamic ni {true false} || ![regexp {^[0-9a-fA-F]{8}$} $input_hex]} {
        error "Usage: do sim/wave.do HEX_FILE ?RUN_NS? ?true|false? ?INPUT_HEX_8_DIGITS? ?PCN:INPUT_HEX,...?"
    }
    if {$input_events ne ""} {
        foreach event [split $input_events ,] {
            if {![regexp {^([0-9a-fA-F]{1,3}):([0-9a-fA-F]{8})$} $event]} {
                error "Invalid input event '$event'; expected PCN:8_HEX_DIGITS"
            }
        }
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

    # Pipeline trace: valid bit plus instruction/PC tag at each stage.
    # F uses the fetch PC and the synchronous-RAM response; Decode onward
    # carries PCn, which identifies the sequential address after the instruction.
    add wave -divider {Pipeline Trace}
    add wave -radix hex -label F_PC $cpu_path/pc
    add wave -radix hex -label F_RAM_Address $cpu_path/ram_address
    add wave -radix binary -label F_RAM_Valid $cpu_path/u_fetch/fdvalid_ram_reg
    add wave -radix hex -label F_RAM_Data $cpu_path/ram_data

    add wave -radix binary -label D_IFID_Valid $cpu_path/if_id_valid
    add wave -radix hex -label D_Instruction $cpu_path/if_id_word
    add wave -radix hex -label D_PCn $cpu_path/if_id_pcn
    add wave -radix binary -label D_Decode_Valid $cpu_path/decode_valid

    add wave -radix binary -label E1_Valid $cpu_path/e1_valid
    add wave -radix hex -label E1_PCn $cpu_path/e1_pcn
    add wave -radix hex -label E1_Destination $cpu_path/e1_dst
    add wave -radix hex -label E1_Result $cpu_path/e1_result

    add wave -radix binary -label E2_Valid $cpu_path/e2_valid
    add wave -radix hex -label E2_PCn $cpu_path/e2_pcn
    add wave -radix hex -label E2_Destination $cpu_path/e2_dst
    add wave -radix hex -label E2_Result $cpu_path/e2_result

    add wave -radix binary -label M_Valid $cpu_path/mem_valid
    add wave -radix hex -label M_PCn $cpu_path/mem_pcn
    add wave -radix hex -label M_Destination $cpu_path/mem_dst
    add wave -radix hex -label M_Result $cpu_path/mem_result

    add wave -radix binary -label WB_Valid $cpu_path/wb_valid
    add wave -radix binary -label WB_RegWrite $cpu_path/wb_reg_write
    add wave -radix hex -label WB_Destination $cpu_path/wb_dst
    add wave -radix hex -label WB_Data $cpu_path/wb_data

    # The instructor requests a visible RAM list and memory contents window.
    if {$run_program} {
        mem list -r $cpu_path
        view memory list
        add mem $cpu_path/u_ram/ram
    }
} elseif {$run_program} {
    log {*}$control_signals $cpu_path/pc $cpu_path/sp $cpu_path/ccr_flags \
        {*}$registers $io_path/in_port $io_path/out_port
}

if {$run_program} {
    if {$input_events ne ""} {
        set event_index 0
        foreach event [split $input_events ,] {
            regexp {^([0-9a-fA-F]{1,3}):([0-9a-fA-F]{8})$} $event -> event_pcn event_input
            set event_pcn [format %03X [expr 0x$event_pcn]]
            binary scan [binary format H3 $event_pcn] B12 event_pcn_bits
            binary scan [binary format H8 $event_input] B32 event_input_bits
            set event_condition [format {%s/e1_pcn'event and %s/e1_valid='1' and %s/e1_pcn="%s"} \
                $cpu_path $cpu_path $cpu_path $event_pcn_bits]
            set event_command [format {force -freeze %s/in_port %s} $io_path $event_input_bits]
            set event_label "doctor_input_$event_index"
            catch {nowhen $event_label}
            when -fast -label $event_label $event_condition $event_command
            incr event_index
        }
    }
    run $run_ns ns
} else {
    run -all
}

if {![batch_mode]} {
    wave zoom full
}
