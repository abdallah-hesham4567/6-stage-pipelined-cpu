# Instructor Test Cases — Expected Results and Cycle Tracking

All literals below are hexadecimal. `CCR` is shown as `CZN` (bit 2 is Carry, bit 1 Negative, bit 0 Zero). `SP` resets to `FFF`.

## What to check by pipeline stage

| Stage | What to follow | Expected architectural change |
|---|---|---|
| F | `F_PC`, `F_RAM_Address`, `F_RAM_Valid`, `F_RAM_Data` | Fetch addresses words. A two-word instruction uses two RAM addresses. Synchronous RAM data is delayed by one clock from the address request. |
| D | `D_IFID_Valid`, `D_Instruction`, `D_PCn`, `D_Decode_Valid` | Valid instructions decode here. `PCn` tags the sequential address after the instruction. |
| E1 | `E1_Valid`, `E1_PCn`, `E1_Result` | `OUT.PORT` and ALU condition flags update here. |
| E2 | `E2_Valid`, `E2_PCn`, `E2_Result` | Branches resolve here; a taken branch redirects fetch and flushes younger instructions. |
| M | `M_Valid`, `M_PCn`, `M_Result` | Memory writes happen here. Loads use synchronous RAM and complete later in WB. |
| WB | `WB_Valid`, `WB_RegWrite`, `WB_Destination`, `WB_Data` | Register-file writes happen here. Compare destination and data with the final registers below. |

In a straight-line run without stalls, an instruction advances one stage per rising edge: F → D → E1 → E2 → M → WB. A `Valid=0` bubble does not represent an instruction. Multiword instructions, RAM conflicts, load-use stalls, branches, and interrupts change the cycle count; use the stage-valid signals and `PCn` tags to follow those cases instead of expecting fixed simulator timestamps.

## OneOperand

Inputs driven at the IN instructions: `IN R1 = 0000000E`, `IN R2 = 00000010`.

| Check | Expected |
|---|---|
| R0–R7 | `00000000`, `0000000F`, `FFFFFFEA`, `00000005`, `00000000`, `00000000`, `00000000`, `00000000` |
| CCR transitions | `000` → `010` after `NOT R1` → `101` after `INC R1` → `110` after `NOT R2` → `000` after the next `INC R1` → `100` after `SETC` → `110` after `SUB` |
| SP | `FFF` |
| OUT.PORT changes | `0000000F` after `OUT R1`, then `FFFFFFEA` after `OUT R2` |
| Memory | No data-memory writes expected |

## TwoOperand

Inputs driven at the IN instructions: `IN R1 = 00000006`, `IN R2 = 00000020`.

| Check | Expected |
|---|---|
| R0–R7 | `00000000`, `00000000`, `001E0000`, `00000000`, `0000F328`, `0000FFFE`, `00000003`, `00000000` |
| CCR | `100` after the final `SHL R2,1` |
| SP | `FFF` |
| OUT.PORT | `001E0000` |
| Memory | No data-memory writes expected |

## Memory

Inputs driven at the IN instructions: `R2=0010FE19`, `R3=0021FFFF`, `R4=00E5F320`, and later `R0=00000600`.

| Check | Expected |
|---|---|
| R0–R7 | `00000600`, `0010FE19`, `000007F5`, `0010FE19`, `000007F5`, `000007F5`, `00000000`, `00000000` |
| CCR | `000` |
| SP | `FFF` after both POP operations |
| OUT.PORT | `00000000` (no OUT instruction) |
| Memory | `M[FFF]=000007F5`, `M[FFE]=0010FE19`, `M[650]=000007F5`, `M[651]=0010FE19`, `M[7F5]=000007F5` at the end |

## Branch

Inputs, in instruction order: `R1=00000030`, `R2=00000050`, `R3=00000100`, `R4=00000300`, `R6=0000FFFF`, `R7=0000FFFF`, then `R6=00000400`.

| Check | Expected |
|---|---|
| R0–R7 | `00000000`, `00000080`, `00000050`, `00000100`, `00000300`, `00000000`, `00000401`, `0000FFFF` |
| CCR | `000` after the final `INC R6` |
| SP | `FFF` after POP, CALL/RET, and INT/RTI activity |
| OUT.PORT changes | `0000FFFF` in the INT 0 handler, then `00000080` in the INT 1 handler; final value `00000080` |
| Branch/flush checks | The initial JMP skips `INC R7`; the first JZ after INT 0 is taken; the JZ at `050` is not taken; the JZ at `055` is taken; CALL returns to its saved address; INT 1 returns through RTI. |
| Memory | `M[FFF]` is used by PUSH/CALL and ends with the CALL return address; inspect it in Memory List after completion. |

## BranchPrediction

Run `BranchPrediction.do` for dynamic prediction and `BranchPrediction_static.do` for predict-not-taken.

| Check | Expected in both modes |
|---|---|
| R0–R7 | `00000008`, `00000050`, `00000008`, `00000060`, `00000301`, `00000008`, `00000000`, `00000000` |
| CCR | `000` |
| SP | `FFF` |
| OUT.PORT sequence | First loop: `4, 8, 10, 20, 40, 80, 100, 200, 400, 800`; second loop: `6, C, 18, 30, 60, C0, 180, 300`; final `301` |
| Memory | No data-memory writes expected |

## Simulator startup note

The current RTL may print `NUMERIC_STD.TO_INTEGER: metavalue detected` warnings at time 0 before reset has propagated through all signals. Check the settled post-reset state and final values above; the current test runs completed without compile errors.
