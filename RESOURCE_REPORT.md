# FPGA Resource Utilization Tracker (Cyclone V: `5CSEMA5F31C6`)

*Resource estimate snapshot reviewed on 2026-12-11 using the `resource_tracker.py` heuristic; register-file storage is counted as flip-flops because it has asynchronous reset and read ports. Quartus fitter values are not available yet.*

> [!NOTE]
> **Total Flip-Flops (Registers)** count clocked scalar/vector registers; declared RAM arrays are reported separately as inferred RAM bits.
> **Estimated ALMs** are a Cyclone V packing heuristic (final ranking ALMs come from Quartus Prime Lite 16.1 Flow Summary).

## Summary by Module

| Module (`src/`) | Entity | Exact Registers (FFs) | Estimated ALMs | Inferred RAM Bits | Notes |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `alu.vhd` | `alu` | **0** | ~30 | 0 | ~32b arith + 0 FFs + 20 mux/ctrl branches |
| `branch_unit.vhd` | `branch_unit` | **0** | ~5 | 0 | ~0b arith + 0 FFs + 7 mux/ctrl branches |
| `ccr.vhd` | `ccr` | **6** | ~10 | 0 | ~0b arith + 6 FFs + 12 mux/ctrl branches |
| `control_unit.vhd` | `control_unit` | **0** | ~16 | 0 | ~0b arith + 0 FFs + 26 mux/ctrl branches |
| `decode_stage.vhd` | `decode_stage` | **0** | ~1 | 0 | ~0b arith + 0 FFs + 0 mux/ctrl branches |
| `ex2_stage.vhd` | `ex2_stage` | **0** | ~30 | 0 | ~44b arith + 0 FFs + 9 mux/ctrl branches; excludes separately listed branch_unit and sp_unit instances |
| `fetch_stage.vhd` | `fetch_stage` | **60** | ~43 | 0 | ~12b arith + 60 FFs + 15 mux/ctrl branches |
| `forwarding_unit.vhd` | `forwarding_unit` | **0** | ~4 | 0 | ~0b arith + 0 FFs + 6 mux/ctrl branches |
| `hazard_unit.vhd` | `hazard_unit` | **0** | ~2 | 0 | ~0b arith + 0 FFs + 2 mux/ctrl branches |
| `interrupt_fsm.vhd` | `interrupt_fsm` | **7** | ~11 | 0 | ~0b arith + 7 FFs + 13 mux/ctrl branches |
| `mem_stage.vhd` | `mem_stage` | **0** | ~1 | 0 | ~0b arith + 0 FFs + 1 mux/ctrl branch |
| `ram_memory.vhd` | `ram_memory` | **32** | ~16 | 131,072 | ~0b arith + 32 FFs + 2 mux/ctrl branches; 131,072 inferred RAM bits (array excluded from FFs/ALMs) |
| `register_file.vhd` | `register_file` | **256** | ~116 | 0 | ~0b arith + 256 FFs + 0 mux/ctrl branches |
| `sp_unit.vhd` | `sp_unit` | **12** | ~14 | 0 | ~12b arith + 12 FFs + 3 mux/ctrl branches |
| `swap_fsm.vhd` | `swap_fsm` | **1** | ~2 | 0 | ~0b arith + 1 FFs + 2 mux/ctrl branches |
| `wb_stage.vhd` | `wb_stage` | **0** | ~1 | 0 | ~0b arith + 0 FFs + 1 mux/ctrl branch |
| **TOTAL (Current RTL)** | **16 modules** | **374** | **~302** | **131,072** | Cumulative across implemented stages |

## Quartus Prime Fitter Results
- Not compiled in Quartus yet. Once compiled, re-run `python tools/resource_tracker.py` to auto-import `output_files/*.fit.summary`.

## Detailed Register Breakdown

### `alu` (`alu.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `branch_unit` (`branch_unit.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `ccr` (`ccr.vhd` — 6 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `ccr_reg` | 3 |
| `shadow_ccr_reg` | 3 |

### `control_unit` (`control_unit.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `decode_stage` (`decode_stage.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `ex2_stage` (`ex2_stage.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `fetch_stage` (`fetch_stage.vhd` — 60 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `if_id_inst_reg` | 32 |
| `if_id_pcn_reg` | 12 |
| `pc_reg` | 12 |
| `fdvalid_ram_reg` | 1 |
| `halted_reg` | 1 |
| `if_id_fdvalid_reg` | 1 |
| `sw_stop_fetch_reg` | 1 |

### `forwarding_unit` (`forwarding_unit.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `hazard_unit` (`hazard_unit.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `interrupt_fsm` (`interrupt_fsm.vhd` — 7 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `state_reg` | 3 |
| `in_isr_reg` | 1 |
| `pending_reg` | 1 |
| `sync1_reg` | 1 |
| `sync2_reg` | 1 |

### `mem_stage` (`mem_stage.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |

### `ram_memory` (`ram_memory.vhd` — 32 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `q_reg` | 32 |

### `register_file` (`register_file.vhd` — 256 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `registers` | 256 |

### `sp_unit` (`sp_unit.vhd` — 12 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `sp_reg` | 12 |

### `swap_fsm` (`swap_fsm.vhd` — 1 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
| `swap_phase_reg` | 1 |

### `wb_stage` (`wb_stage.vhd` — 0 FFs)
| Register Signal | Width (FFs) |
| :--- | :---: |
