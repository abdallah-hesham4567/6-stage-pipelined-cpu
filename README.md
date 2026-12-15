# 6-stage-pipelined-cpu

## Assemble a program

Use Python 3.10 or later. This command assembles the bundled processor test into a build directory.

```powershell
python tools/assembler.py sim/processor_program.asm -o build/processor_program
```

This writes `build/processor_program.hex` for ModelSim and
`build/processor_program.mif` for Quartus. Both contain the same memory image.
Without `-o`, the files are written next to the source using its base name.

Assembly uses the operand order from the project ISA. Mnemonics, registers,
directives, and labels are case-insensitive. Put a colon after a label and use
commas between operands. Write values in decimal, hex (`0x10` or `010h`), or
binary (`0b10000`). Start comments with `;`, `--`, `//`, or `#`.

```asm
.ORG 0
    .WORD start
.ORG 0x010
start:
    LDM R2, 3
    OUT R2
    HLT
```

`.ORG` sets the next **word** address in the range `0x000`–`0xFFF`. Fill
address zero with the reset entry point. Programs that use interrupts can set
`0x001`, `0x002`, and `0x003` for hardware INTR, INT 0, and INT 1. The
assembler fills address gaps with zero. Branches and calls use absolute word
addresses. `IADD` and memory offsets take signed 16-bit values or explicit hex
or binary bit patterns, `LDM` takes an unsigned 16-bit value, and shifts take
counts from 0 through 31.

In Quartus, place the MIF alongside the project and set
`set_parameter -name RAM_INIT_FILE processor_program.mif` in the QSF.

Run the assembler regression tests with `python -B -m unittest discover -s tests`.

## Simulate any assembled program

Start ModelSim in the repository root and enter this in the Transcript.

```tcl
do sim/wave.do build/processor_program.hex
```

The script compiles the CPU, applies reset, and runs for 10,000 ns. The wave
shows the clock, reset, interrupt, R0–R7, PC, SP, CCR, and both I/O ports.
The optional arguments set the run time in ns, dynamic prediction, and the
initial input value as eight hex digits. This example enables prediction and
starts with input `0x00000009`.

```tcl
do sim/wave.do build/processor_program.hex 20000 true 00000009
```

The default input is zero and the interrupt starts low. To set a new input or
pulse the interrupt after the initial run, use the Transcript.

```tcl
force -freeze /processor_top/in_port 16#00000005
force -freeze /processor_top/intr_in 1 0 ns, 0 10 ns
run 1000 ns
```

Run `do sim/wave.do` with no arguments for the bundled self-checking regression.

## Branch prediction

`processor_top` defaults to static predict-not-taken. Set the
`DYNAMIC_BRANCH_PREDICTION` generic to `true` for two-bit dynamic prediction.
Use the default mode for the Quartus resource ranking.

After compiling with `sim/wave.do`, run the full processor regression in dynamic
mode and the directed branch regression in both modes from the repo root.

```powershell
vsim -c work.processor_tb -gDYNAMIC_BRANCH_PREDICTION=true -do "run -all; quit -f"
python tools/assembler.py sim/branch_prediction_program.asm -o build/branch_prediction_program
vsim -c -do "do sim/branch_prediction_test.do; quit -f"
```
