# Team Processor Test Plan

## Goal

Each member tests their assigned instructions with short assembly programs, records the expected and observed results, and shares simulation evidence. After individual checks, the team runs an integrated program and the instructor-style supplied-program checks.

## Work split

| Member | Main area | Assigned instructions and cases |
|---|---|---|
| **Ahmed** | Fetch and Decode | `NOP`, `HLT`, `SETC`, `OUT`, `IN`, `MOV`, `NOT`, `INC` |
| **Hussien** | Interrupt and SWAP | `SWAP`, `INT`, `RTI`, `RET`, `CMP`, `ADD`, `SUB`; also test external hardware `INTR` |
| **Omar** | Memory | `PUSH`, `POP`, `LDM`, `LDD`, `STD`, `IADD`, `AND` |
| **Hesham** | Pipeline Registers, Branching, Dynamic Prediction, and Resource Optimization | `SHL`, `SHR`, `JMP`, `JZ`, `JN`, `JC`, `CALL`; test branch prediction enabled and disabled; look for further FPGA resource optimizations |

This assigns 8 instructions to Ahmed and 7 to each other member. The interrupt, SWAP, memory, and branch-prediction scenarios add integration work to the owners of those areas.

## Ahmed checklist — Fetch and Decode

- [ ] `NOP`: following instruction still executes correctly.
- [ ] `HLT`: processor stops; reset allows it to start again.
- [ ] `SETC`: carry flag is set as specified.
- [ ] `OUT`: output port receives the selected register value.
- [ ] `IN`: destination register receives the input-port value.
- [ ] `MOV`: destination receives the source register value.
- [ ] `NOT`: destination receives the bitwise complement; check specified flags.
- [ ] `INC`: destination increments by one; check result and specified flags.
- [ ] Check reset and instruction fetch across a multiword instruction.
- [ ] Save the short test program, expected results, observed results, and waveform/transcript evidence.

## Hussien checklist — Interrupt and SWAP

- [ ] `SWAP`: both registers exchange values; verify both directions and adjacent instructions.
- [ ] `INT 0`: control reaches the correct vector and returns through `RTI`.
- [ ] `INT 1`: control reaches the correct vector and returns through `RTI`.
- [ ] `RTI`: return address and saved condition flags are restored as specified.
- [ ] External `INTR`: pulse the testbench interrupt input; verify interrupt entry and return.
- [ ] `RET`: return to the instruction after `CALL`; coordinate the `CALL` test with Hesham.
- [ ] `CMP`: destination register is unchanged and comparison flags are correct.
- [ ] `ADD`: destination and carry/other specified flags are correct.
- [ ] `SUB`: destination and borrow/carry/other specified flags follow the ISA definition.
- [ ] Check interrupt timing while an instruction is in flight and near a multiword instruction.
- [ ] Save the short test program, expected results, observed results, and waveform/transcript evidence.

## Omar checklist — Memory

- [ ] `PUSH`: value is written to the expected stack location and `SP` updates correctly.
- [ ] `POP`: value is restored to the destination and `SP` updates correctly.
- [ ] `LDM`: the immediate value is loaded correctly, including representative boundary values.
- [ ] `LDD`: value is read from the expected effective address.
- [ ] `STD`: value is written to the expected effective address.
- [ ] `IADD`: immediate arithmetic result and specified flags are correct.
- [ ] `AND`: bitwise result and specified flags are correct.
- [ ] Test a memory instruction next to an instruction that uses its loaded value; check load-use handling.
- [ ] Check RAM/fetch contention and memory read timing in the waveform.
- [ ] Save the short test program, expected results, observed results, and waveform/transcript evidence.

## Hesham checklist — Pipeline Registers, Branches, and Dynamic Prediction

- [ ] `SHL`: test shift counts 0 and 31; check result and specified flags.
- [ ] `SHR`: test shift counts 0 and 31; check result and specified flags.
- [ ] `JMP`: target instruction executes and sequential path is skipped.
- [ ] `JZ`: test both taken and not-taken cases.
- [ ] `JN`: test both taken and not-taken cases.
- [ ] `JC`: test both taken and not-taken cases.
- [ ] `CALL`: target executes and the return address is saved correctly; coordinate `RET` with Hussien.
- [ ] Check pipeline-register stall, bubble, and flush behavior for representative cases.
- [ ] Run branch tests with prediction disabled and enabled; compare architectural results.
- [ ] Look for safe ways to reduce FPGA resource use, especially ALMs and total registers, without changing processor behavior.
- [ ] Record the Quartus Flow Summary before and after each optimization and compare the results.
- [ ] Re-run the relevant processor tests after an optimization; keep it only if behavior still passes and resource use improves.
- [ ] Save the short test program, expected results, observed results, and waveform/transcript evidence.

## Shared integration checklist

- [ ] Agree on the expected final register, memory, output, stack-pointer, and flag values before running.
- [ ] Assemble each custom program and use its `.hex` file for ModelSim simulation.
- [ ] For ModelSim, run from the repository root: `do sim/wave.do build/<program_name>.hex`.
- [ ] Confirm reset starts execution from the configured reset vector.
- [ ] Combine each member's instruction group into at least one full-processor program.
- [ ] Test immediate data dependencies and confirm forwarding gives the correct results.
- [ ] Test load-use behavior, a memory/fetch conflict, a taken branch, and an untaken branch.
- [ ] Test stack/call-return and interrupt entry-return together without corrupting state.
- [ ] Run the integrated regression with branch prediction both disabled and enabled, if both configurations are part of the submission.
- [ ] For Quartus/FPGA loading, use the generated `.mif`; the `.hex` is for the documented ModelSim flow.
- [ ] Keep the waveform focused on `R0–R7`, `PC`, `SP`, flags, clock, reset, interrupt, input port, and output port.
- [ ] Record all failures, the fix, and the rerun result; retain final waveform/transcript evidence.

## Per-test result record

Copy this block for each test:

```text
Owner:
Instruction/scenario:
Assembly program:
Expected result:
Observed result:
Pass / Fail:
Waveform or transcript evidence:
Notes / follow-up:
```
