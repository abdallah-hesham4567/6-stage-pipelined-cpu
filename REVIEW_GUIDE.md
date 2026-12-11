# دليل المراجعة السريع — كل اللي اتعمل لحد دلوقتي (ملف مؤقت للمراجعة)

> الملف ده ملخص مرتب لكل اللي بنيناه سوا على برانش `main` عشان نمشي عليه **واحدة واحدة** ونربط كل كود بمكانه في الـ Schematic والـ Report، وبعد ما نخلص فهم كل جزء نمسحه.

---

## 1. خريطة الملفات اللي اتعملت (9 موديولز RTL + 9 Testbenches & `.do` + Tools)

| الترتيب | الموديول (`src/`) | الفكرة الأساسية / بيعمل إيه | الـ `.do` File | FFs / Est. ALMs |
| :---: | :--- | :--- | :--- | :---: |
| 1 | `cpu_pkg.vhd` | الثوابت (32-bit data, 12-bit addr)، الـ **29 Opcode**، و`control_signals_t` | — | — |
| 2 | `fetch_stage.vhd` | `PC` (12-bit)، `+1/-1/-2`، `PC MUX`، `MemAddr MUX`، و`IF/ID` (7 cycles) | `sim/fetch_test.do` | 60 FFs / ~43 ALMs |
| 3 | `interrupt_fsm.vhd` | FSM موحدة للـ Reset (`M[0]`) + Hardware `INTR.IN` (`M[1]`) | `sim/fetch_test.do` | 7 FFs / ~11 ALMs |
| 4 | `control_unit.vhd` | فك الـ 29 تعليمة + تقسيم `SWAP` على مرحلتين (`swap_phase = 0/1`) | `sim/control_unit_test.do` | 0 FFs / ~16 ALMs |
| 5 | `swap_fsm.vhd` | 1-FF `swap_phase` لـ `SWAP` (يثبت مع `stall` ويتصفر مع `FLUSH`) | `sim/swap_test.do` | 1 FF / ~2 ALMs |
| 6 | `hazard_unit.vhd` | `STALL/REPLAY`، `swap_hold`، `BUBBLE`، `FLUSH`، `busy` (مطابق لتـاب `HDU`) | `sim/hazard_test.do` | 0 FFs / ~2 ALMs |
| 7 | `forwarding_unit.vhd` | 6 مقارنات (`E2 > M > WB > RF`) ومنع التوجيه من `LDD/POP` | `sim/forwarding_test.do` | 0 FFs / ~4 ALMs |
| 8 | `alu.vhd` | 8 عمليات بـ Adder واحد 33-bit وShifter واحد 33-bit (`SHL` بـ bit-reverse) | `sim/alu_test.do` | 0 FFs / ~30 ALMs |
| 9 | `ccr.vhd` | `CCR` (3 FFs: Z,N,C) + `Shadow CCR` (3 FFs) + `flag_clr` + `SETC` | `sim/ccr_test.do` | 6 FFs / ~10 ALMs |
| 10 | `branch_unit.vhd` | تقييم `JMP/CALL/JZ/JN/JC` وتوليد `branch_taken` + `flag_clr` | `sim/branch_unit_test.do` | 0 FFs / ~5 ALMs |
| 11 | `sp_unit.vhd` | `SP` (12-bit, reset=`4095`) بـ Adder واحد `+1/-1` و`sp_en` | `sim/sp_unit_test.do` | 12 FFs / ~14 ALMs |
| * | `ram_memory.vhd` | (موجود بالريبو) 4096×32 M10K Synchronous RAM | `sim/ram_memory_test.do` | 32 FFs / ~16 ALMs |
| * | `tools/resource_tracker.py` | سكريبت بيحسب الـ FFs والـ ALMs ويحدث `RESOURCE_REPORT.md` | — | الإجمالي: 118 FFs / ~153 ALMs |

---

## 2. خطة المراجعة واحدة واحدة (بالربط مع الرسمة)

1. **المحطة 1 (`cpu_pkg.vhd`):** فهم الـ 29 Opcode وتقسيمة الـ bits (`5` = 2-word، `4:3` = Group، `2:0` = ALU/Cond).
2. **المحطة 2 (`fetch_stage.vhd` + `interrupt_fsm.vhd`):** ربط بلوكات الـ Fetch في الرسمة (`PC`, `+1/-1`, `AddrSel MUX`, `IF/ID`, وتاب `Interrupt`).
3. **المحطة 3 (`control_unit.vhd` + `swap_fsm.vhd`):** إزاي Decode بتطلع الـ 14 إشارة وإزاي `SWAP` بتشتغل بـ 1 FF.
4. **المحطة 4 (`hazard_unit.vhd`):** مراجعة تاب `HDU` و`load use` وإزاي كل إشارة بتأثر على الـ Fetch والـ `E1/E2`.
5. **المحطة 5 (`forwarding_unit.vhd` + `alu.vhd` + `ccr.vhd`):** رحلة الداتا جوه `E1` + تاب `CCR + Shadow CCR`.
6. **المحطة 6 (`branch_unit.vhd` + `sp_unit.vhd`):** قرار القفز وتصفير الـ Flag + حركة الـ Stack في `E2`.
7. **المحطة 7 (الاختبارات وملف الـ Resources):** إزاي بنشغل أي `.do` file ونحسب الـ ALMs.
