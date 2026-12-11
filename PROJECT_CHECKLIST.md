# Project Files Checklist


## is CCR std_logic or std_logic_vector (2 downto 0)

## `src/`
- [x] `src/cpu_pkg.vhd`
- [x] `src/fetch_stage.vhd`
- [x] `src/interrupt_fsm.vhd`
- [x] `src/control_unit.vhd`
- [x] `src/swap_fsm.vhd`
- [x] `src/decode_stage.vhd`
- [x] `src/hazard_unit.vhd`
- [x] `src/register_file.vhd`
- [x] `src/alu.vhd`
- [x] `src/ccr.vhd`
- [x] `src/forwarding_unit.vhd`
- [ ] `src/ex1_stage.vhd`
- [x] `src/branch_unit.vhd`
- [x] `src/sp_unit.vhd`
- [x] `src/ex2_stage.vhd`
- [x] `src/ram_memory.vhd`
- [x] `src/mem_stage.vhd`
- [x] `src/wb_stage.vhd` (ALU/RAM selection and register-file write interface)
- [ ] `src/pipeline_regs.vhd`
- [ ] `src/processor_top.vhd`
- [ ] `NOP for cpu_pkg`

## `tb/` & `sim/`
- [x] `tb/fetch_stage_tb.vhd`
- [x] `sim/fetch_test.do`
- [x] `tb/branch_unit_tb.vhd`
- [x] `sim/branch_unit_test.do`
- [x] `tb/ex2_stage_tb.vhd`
- [x] `sim/ex2_stage_test.do`
- [x] `tb/ccr_tb.vhd`
- [x] `sim/ccr_test.do`
- [x] `tb/sp_unit_tb.vhd`
- [x] `sim/sp_unit_test.do`
- [x] `tb/ram_memory_tb.vhd`
- [x] `sim/ram_memory_test.do`
- [x] `tb/register_file_tb.vhd`
- [x] `sim/register_file_test.do`
- [x] `tb/alu_tb.vhd`
- [x] `sim/alu_test.do`
- [x] `tb/control_unit_tb.vhd`
- [x] `sim/control_unit_test.do`
- [x] `tb/forwarding_unit_tb.vhd`
- [x] `sim/forwarding_test.do`
- [x] `tb/hazard_unit_tb.vhd`
- [x] `sim/hazard_test.do`
- [x] `tb/swap_fsm_tb.vhd`
- [x] `sim/swap_test.do`
- [x] `tb/decode_stage_tb.vhd`
- [x] `sim/decode_test.do`
- [ ] `tb/ex1_stage_tb.vhd`
- [ ] `sim/ex1_test.do`
- [x] `tb/ex2_mem_wb_tb.vhd`
- [x] `sim/mem_flow_test.do`
- [x] `tb/wb_stage_tb.vhd`
- [x] `sim/wb_stage_test.do`
- [ ] `tb/processor_tb.vhd`
- [ ] `sim/wave.do`

## `tools/`
- [x] `tools/resource_tracker.py`
- [ ] `tools/assembler.py`
