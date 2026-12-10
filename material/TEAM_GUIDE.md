# 6-Stage Pipelined Von Neumann Processor — Team Execution Guide
**Course:** CMPS 301 - Computer Architecture (Fall 2026) — Cairo University  
**Project:** 6-Stage Pipelined 32-bit Von Neumann Processor in VHDL  
**Target FPGA:** Intel Cyclone V (5CSEMA5F31C6) / Quartus Prime Lite 16.1 / ModelSim  

---

## 1. Team Roster & Core Responsibilities

| Member | Primary Role | Domain / Subsystems | Key Deliverables |
| :--- | :--- | :--- | :--- |
| **Ahmed** | **Front-End & Hazard Coordination Lead** | Fetch Stage, Control Unit, Hazard Unit, Interrupts | `fetch_stage.vhd`, `control_unit.vhd`, `hazard_unit.vhd`, `swap_fsm.vhd`, `interrupt_fsm.vhd` |
| **Hussien** | **Execution Datapath & Forwarding Lead** | Execute-1 Stage, ALU, Register File, CCR, Forwarding | `register_file.vhd`, `alu.vhd`, `ccr.vhd`, `forwarding_unit.vhd`, `ex1_stage.vhd` |
| **Omar** | **Memory Hierarchy & Control Flow Lead** | Execute-2 Stage, Memory Stage, Stack, Branching, WB | `branch_unit.vhd`, `sp_unit.vhd`, `ex2_stage.vhd`, `ram_memory.vhd`, `mem_stage.vhd`, `wb_stage.vhd` |
| **Hesham** | **Top Integration, Tooling & Synthesis Lead** | Top-level wiring, Pipeline Registers, Assembler, Simulation & Quartus | `pipeline_regs.vhd`, `processor_top.vhd`, `assembler.py`, `processor_tb.vhd`, `.do` wave scripts, Quartus synthesis |

---

## 2. Detailed Work Breakdown by Member

### 👤 Ahmed — Front-End, Control & Hazard Coordination
* **Fetch Stage (`fetch_stage.vhd`):**
  * 12-bit Program Counter (`PC`) with incrementer (`PC + 1`) and decrementer (`PC - 1` for replay).
  * `PC` Multiplexer (sources: `PC + 1`, `PC - 1`, Hold, Branch Target from E2, RAM data from WB / Vector).
  * RAM Address Arbiter / Multiplexer (Memory Stage access > Interrupt Vector > Fetch PC).
  * Generates `FDvalid` (valid instruction fetched flag).
* **Decode Stage & Control Unit (`control_unit.vhd`):**
  * Decodes 6-bit opcode into the 14 pipelined control signals (as specified in Phase 1 Report Section 7).
  * Multi-word instruction handler: Bit 5 of opcode signals 2-word instruction. Controls 2-cycle decode and immediate capture without stalling later stages.
  * SWAP micro-operation FSM (`swap_fsm.vhd`): Sequencer to split `SWAP` into 2 issue slots using temporary register `T`.
* **Hazard Detection & Bubble Generator (`hazard_unit.vhd`):**
  * **Structural Hazards:** Detects when Memory stage requires RAM (`MemRead` or `MemWrite`). Priority given to Memory; inserts 1-cycle stall in Fetch (`FDvalid = 0`, PC holds).
  * **Load-Use Hazards:** Detects when an instruction in E1 depends on a load/pop instruction currently in E2 or MEM. Inserts stalls/bubbles in `D/E1` and holds `IF/ID`.
  * **Branch Flush:** On taken branch in E2, flushes younger instructions (`IF/ID`, `D/E1`, and the instruction currently in E1).
  * **StopFetch Control:** Halts fetch upon decoding `RET`/`RTI`/`HLT` until resolved.
* **Interrupt & Reset FSM (`interrupt_fsm.vhd`):**
  * Synchronizes and latches `INTR.IN` and `RESET.IN`.
  * Allows instructions in flight to finish, stops fetch, drops half-decoded instruction, decrements PC, and forces vector address read (`M[1]` for hardware interrupt, `M[index + 2]` for software `INT`).

---

### 👤 Hussien — Execution Datapath, ALU & Forwarding
* **General Purpose Register File (`register_file.vhd`):**
  * 8 general-purpose 32-bit registers (`R0` – `R7`).
  * 2 asynchronous read ports (`Rsrc1`, `Rsrc2`) and 1 rising-edge synchronous write port (`Rdst`, `WriteData`, `RegWrite`).
  * Active-high reset initializes all registers to zero; `R0` is a writable general-purpose register.
* **32-Bit Arithmetic Logic Unit (`alu.vhd`):**
  * Implements all 8 operations mapped directly by opcode bits `2:0`:
    * `000`: `PASS` (passes operand B)
    * `001`: `ADD`
    * `010`: `SUB`
    * `011`: `AND`
    * `100`: `NOT` (1's complement)
    * `101`: `INC` (operand + 1)
    * `110`: `SHL` (shift left by `Imm[4:0]`)
    * `111`: `SHR` (shift right by `Imm[4:0]`)
  * Computes result and flags: Zero (`Z`), Negative (`N`), Carry (`C`).
* **Condition Code Register (`ccr.vhd`):**
  * 3 flip-flops (`Z`, `N`, `C`).
  * Flag update masking based on `FlagCtl`:
    * `00`: No update.
    * `01`: Updates `Z` and `N` only (e.g., `AND`, `NOT`, `SHR`).
    * `10`: Updates `Z`, `N`, and `C` (e.g., `ADD`, `SUB`, `INC`, `CMP`, `IADD`, `SHL`).
    * `11`: Set Carry `C = 1` (`SETC`).
  * Gated by instruction validity (never update flags on squashed/bubble instructions).
* **Data Forwarding Unit (`forwarding_unit.vhd`):**
  * Forwarding comparators comparing E1 source registers (`Rsrc1`, `Rsrc2`) with destination registers in `E1/E2`, `E2/M`, and `M/WB`.
  * Priority logic: youngest producer wins (`E2` > `M` > `WB`).
  * Controls 4-to-1 multiplexers for Operand A and Operand B.
  * Handles B-input multiplexer (Register operand B, Immediate, `IN.PORT`, or Temp register `T`).
* **Execute-1 Stage Wrapper (`ex1_stage.vhd`):**
  * Integrates Register File, ALU, CCR, Forwarding Unit, `OUT.PORT` register, and Temporary Register `T`.

---

### 👤 Omar — Memory Hierarchy, Stack & Branch Resolution
* **Execute-2 Stage & Branch Unit (`branch_unit.vhd`, `ex2_stage.vhd`):**
  * Evaluates conditional jump conditions based on CCR:
    * `00`: Unconditional (`JMP`, `CALL`).
    * `01`: `JZ` (Jump if $Z = 1$).
    * `10`: `JN` (Jump if $N = 1$).
    * `11`: `JC` (Jump if $C = 1$).
  * Clears the tested flag in CCR if conditional branch is taken (as required by the ISA spec).
  * Generates `BranchTaken` signal and branch target address (`Result[11:0]`).
  * Manages `Shadow_CCR` (3-bit register saving CCR on `INT`/interrupt, restoring on `RTI`).
* **Stack Pointer Unit (`sp_unit.vhd`):**
  * 12-bit Stack Pointer (`SP`) initialized upon Reset to `4095` ($2^{12}-1$).
  * Implements pre-decrement / post-decrement / pre-increment / post-increment logic according to operation:
    * `PUSH`, `CALL`, `INT`: write to `M[SP]`, then `SP <- SP - 1`.
    * `POP`, `RET`, `RTI`: `SP <- SP + 1`, then read from `M[SP]`.
* **Memory Address Calculation:**
  * Computes effective address for `LDD` / `STD`: $\text{Address} = R_{src} + \text{offset}$.
  * Muxes memory address between `SP`, `SP + 1`, and `Result[11:0]` (ALU effective address).
* **Memory Stage & M10K RAM Block (`ram_memory.vhd`, `mem_stage.vhd`):**
  * Shared 4096 × 32-bit single-port synchronous RAM using Intel FPGA on-chip M10K block template.
  * Ensures synchronous read behavior (read data available 1 cycle after address).
  * Executes data reads/writes (`MemRead`, `MemWrite`) with StoreData passed from E2.
* **Write-Back Stage (`wb_stage.vhd`):**
  * 2-to-1 Write-back multiplexer: selects ALU result vs RAM output data (for load instructions and `POP`).
  * Routes PC restore data to Fetch stage on `RET` and `RTI`.
  * Outputs `RegWrite`, `WriteData`, and `WriteRegister` to the Register File.

---

### 👤 Hesham — Top Integration, Tooling, Simulation & Synthesis
* **Pipeline Registers (`pipeline_regs.vhd`):**
  * Implements all pipeline stage registers according to Phase 1 Report Section 9:
    * `IF/ID` (Instruction word + `FDvalid`, stall enable).
    * `ID/EX1` (61 bits: Control signals, `Rdst`, `Rsrc1`, `Rsrc2`, `Imm`, `PCn`, `VecAddr`, `Wait`).
    * `EX1/EX2` (80 bits: Control signals, `Rdst`, `Result`, `StoreData`, `VecAddr`).
    * `EX2/MEM` (70 bits: Control signals, `Rdst`, `Result`, `StoreData`).
    * `MEM/WB` (37 bits: Control signals, `Rdst`, `Result`).
  * Features synchronous synchronous reset / flush capabilities (`bubble` injection).
* **Top-Level Integration (`processor_top.vhd`):**
  * Instantiates and connects all stages, pipeline registers, RAM, hazard unit, and top-level I/O ports (`CLK`, `RESET.IN`, `INTR.IN`, `IN.PORT`, `OUT.PORT`).
* **Custom Two-Pass Assembler (`assembler.py`):**
  * Parses assembly syntax (mnemonics, registers, labels, immediate values).
  * Translates instructions into 32-bit machine code words matching the exact Phase 1 Opcode table.
  * Handles 1-word vs 2-word instructions (automatically splitting immediate/offset into Word 2).
  * Outputs memory initialization files in `.mem` / `.mif` / `.hex` format.
* **Verification & Testbenches (`processor_tb.vhd`, ModelSim `.do` scripts):**
  * Comprehensive testbench loading program memory from file, pulsing reset, applying clock, injecting test input data and hardware interrupts.
  * ModelSim waveform script (`wave.do`) displaying **only the primary evaluation signals** requested by the course staff:
    * `CLK`, `RESET.IN`, `INTR.IN`, `PC`, `SP`, `CCR` (Flags), `R0`–`R7`, `IN.PORT`, `OUT.PORT`.
* **Quartus Prime Lite Synthesis & Resource Optimization:**
  * Compiles project in Quartus Prime Lite 16.1 targeting Cyclone V `5CSEMA5F31C6`.
  * Verifies that Flow Summary has non-zero "Total block memory bits" (M10K verification).
  * Optimizes ALMs and total register count for resource ranking.
  * Eliminates any accidental latches.

---

## 3. Standard Interface Contracts (Cross-Module Signals)

To allow parallel development without merge conflicts, all team members must follow these exact signal types and widths:

### A. Global Control & Data Widths
* Data Bus: `std_logic_vector(31 downto 0)`
* Address Bus: `std_logic_vector(11 downto 0)` (4096 words)
* Register Addresses: `std_logic_vector(2 downto 0)` (`R0` through `R7`)
* Opcode: `std_logic_vector(5 downto 0)`
* Immediate / Offset: `std_logic_vector(15 downto 0)`
* Flags: `std_logic_vector(2 downto 0)` (`0` = Z, `1` = N, `2` = C)

### B. Control Signals Record (Decoded in ID, carried across stages)
```vhdl
type control_signals_t is record
    alu_op      : std_logic_vector(2 downto 0); -- PASS, ADD, SUB, AND, NOT, INC, SHL, SHR
    b_sel       : std_logic_vector(1 downto 0); -- 00: R2, 01: Imm, 10: IN.PORT, 11: Temp T
    flag_ctl    : std_logic_vector(1 downto 0); -- 00: None, 01: Z/N, 10: Z/N/C, 11: Set C
    reg_write   : std_logic;                    -- 1 = writes to register in WB
    mem_read    : std_logic;                    -- 1 = reads memory in MEM
    mem_write   : std_logic;                    -- 1 = writes memory in MEM
    stack_op    : std_logic_vector(1 downto 0); -- 00: None, 01: Post-dec, 10: Pre-inc
    is_branch   : std_logic;                    -- 1 = branch/jump instruction
    branch_cond : std_logic_vector(1 downto 0); -- 00: Uncond, 01: Z, 10: N, 11: C
    out_en      : std_logic;                    -- 1 = update OUT.PORT
    int_ctl     : std_logic_vector(1 downto 0); -- 00: None, 01: INT, 10: RTI
    halt        : std_logic;                    -- 1 = freeze CPU until reset
    t_write     : std_logic;                    -- 1 = latch operand A into Temp T (SWAP)
end record;
```

---

## 4. Phased Integration Roadmap

Follow the professor's advice: **build and verify incrementally**.

```mermaid
flowchart TD
    Step1["Step 1: One-Operand Core<br>(PC + Fetch + Single Word Decode + RegFile + ALU + WB)"]
    Step2["Step 2: Two-Operand ALU & Forwarding<br>(Forwarding Unit + Load-Use Hazard Detection)"]
    Step3["Step 3: Memory & Stack Operations<br>(M10K Single-Port RAM + LDM/LDD/STD + PUSH/POP)"]
    Step4["Step 4: Control Flow & Prediction<br>(Branch Unit + JZ/JN/JC/CALL/RET + Static Prediction)"]
    Step5["Step 5: Interrupts, SWAP & Full System Demo<br>(Hardware INTR + Software INT + RTI + Final Waveform)"]

    Step1 --> Step2 --> Step3 --> Step4 --> Step5
```

1. **Step 1 — One-Operand Core:**
   * Test instructions: `NOP`, `SETC`, `NOT`, `INC`, `MOV`, `OUT`, `IN`.
   * Verifies basic pipeline flow without hazards.
2. **Step 2 — Two-Operand ALU & Forwarding:**
   * Test instructions: `ADD`, `SUB`, `AND`, `CMP`, `IADD`, `SHL`, `SHR`.
   * Verifies RAW hazard detection and data forwarding from E2, MEM, and WB.
3. **Step 3 — Memory & Stack Operations:**
   * Test instructions: `LDM`, `LDD`, `STD`, `PUSH`, `POP`.
   * Verifies single-port RAM arbitration (Memory priority over Fetch), load-use stalls, and SP arithmetic.
4. **Step 4 — Control Flow & Branching:**
   * Test instructions: `JMP`, `JZ`, `JN`, `JC`, `CALL`, `RET`.
   * Verifies static branch prediction (not taken), branch resolution in E2, pipeline flushes (3 bubbles), and flag clears.
5. **Step 5 — Interrupts, Corner Cases & Synthesis:**
   * Test instructions: `SWAP` (2 micro-ops), `INT 0/1`, `RTI`, and external `INTR.IN`.
   * Final Quartus synthesis check targeting DE1-SoC (`5CSEMA5F31C6`).

---

## 5. Coding Standards & Hardware Rules

1. **No Inferred Latches:** Every `if` must have an `else`, and every `case` statement must have a `when others =>` covering all output assignments.
2. **Reset Discipline:** All registers, counters, and state machines must be explicitly reset asynchronously or synchronously on `RESET.IN`.
3. **No Uninitialized Signals ("U"):** Tie unused ports or constants to `'0'` or `'1'`, never leave them floating.
4. **Synchronous Memory:** Inferred RAM must have a clocked address input to map properly to M10K blocks.

---

## 6. Evaluation Criteria & Marks Checklist

| Rubric Item | Mark | Responsible | Verification Method |
| :--- | :--- | :--- | :--- |
| **All 29 Instructions Working** | 12 Marks | All Members | Test programs covering all ISA operations in ModelSim |
| **Resource Utilization Ranking** | 5 Marks | Hesham & Hussien | Quartus ALM and register minimization targeting Cyclone V |
| **Data Hazards (Forwarding & Load-Use)** | 1 Mark | Hussien & Ahmed | Waveform showing zero-stall forwarding & correct 2-cycle load-use stalls |
| **Structural Hazards (RAM & SWAP)** | 1 Mark | Ahmed & Omar | Waveform showing 1-cycle fetch pause during memory accesses & 2-step SWAP |
| **Control Hazards (Branches & Interrupts)** | 1 Mark | Omar & Ahmed | Waveform showing 3-cycle flush on taken branches & clean interrupt entry/exit |
| **Bonus: 2-bit Dynamic Branch Predictor** | +2 Marks | Omar & Ahmed | Generic switchable predictor (`PREDICTOR_ENABLED : boolean := false`) |
