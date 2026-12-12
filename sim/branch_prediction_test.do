# Run from the repo root after compiling with sim/wave.do.
# python tools/assembler.py sim/branch_prediction_program.asm -o build/branch_prediction_program
# vsim -c -do "do sim/branch_prediction_test.do; quit -f"
onerror {quit -code 1}
onbreak {quit -code 1}
vcom -93 -work work tb/branch_prediction_tb.vhd

proc branch_signal {name} {
    return [examine -radix unsigned /branch_prediction_tb/dut/$name]
}

set outcomes {1 1 1 0 0 0 0 1 1 1}
set dynamic_predictions {0 1 1 1 1 0 0 0 0 1}

foreach dynamic {false true} {
    vsim -voptargs="+acc" work.branch_prediction_tb -gDYNAMIC_BRANCH_PREDICTION=$dynamic
    set iteration 0
    set early_target_read 0
    set operand_conflict 0

    for {set cycle 0} {$cycle < 600} {incr cycle} {
        run 10 ns
        if {[examine /branch_prediction_tb/finished] eq "TRUE"} {
            break
        }

        if {[branch_signal pc] == 40 && [branch_signal memory_write_request] == 1} {
            set operand_conflict 1
        }
        if {[branch_signal if_id_pred_taken] == 1 && [branch_signal e1_pcn] == 41 &&
            [branch_signal ram_address] == 64 && [branch_signal ram_read] == 1} {
            set early_target_read 1
        }
        if {[branch_signal e2_valid] != 1 || [branch_signal e2_pcn] != 41} {
            continue
        }

        set taken [lindex $outcomes $iteration]
        set predicted [expr {$dynamic ? [lindex $dynamic_predictions $iteration] : 0}]
        set redirect [expr {$taken ^ $predicted}]
        if {[branch_signal branch_taken] != $taken || [branch_signal flush] != $redirect} {
            error "Unexpected outcome or flush at iteration $iteration in dynamic=$dynamic"
        }
        if {$early_target_read != $predicted} {
            error "Unexpected Fetch target read at iteration $iteration in dynamic=$dynamic"
        }
        if {$redirect && [branch_signal redirect_target] != ($taken ? 64 : 41)} {
            error "Wrong recovery address at iteration $iteration in dynamic=$dynamic"
        }
        if {$iteration == 3} {
            force /branch_prediction_tb/intr_in 1 0 ns, 0 10 ns
        }
        set early_target_read 0
        incr iteration
    }

    if {$iteration != [llength $outcomes] || !$operand_conflict ||
        [examine /branch_prediction_tb/finished] ne "TRUE"} {
        error "Incomplete branch or RAM conflict coverage in dynamic=$dynamic"
    }
    quit -sim
}
