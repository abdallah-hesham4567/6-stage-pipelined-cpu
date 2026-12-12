#!/usr/bin/env python3
"""
Resource Tracker for 6-Stage Pipelined Processor (Cyclone V: 5CSEMA5F31C6)
==========================================================================
Scans all VHDL RTL modules in `src/` to compute:
  1. Exact Flip-Flop (Register) count per module and per signal (parsed from
     assignments inside `rising_edge(clk)` blocks).
  2. Estimated Cyclone V ALMs (based on arithmetic chains, mux/control LUTs,
     and register packing; note that Quartus Prime Lite 16.1 Fitter gives the
     authoritative final ALM number).
  3. Optional Quartus `.fit.summary` / `.flow.rpt` parser if compiled.

Re-run this script after adding or modifying any stage in `src/`:
    python tools/resource_tracker.py
It automatically updates `RESOURCE_REPORT.md` in the repository root.
"""

from __future__ import annotations
import math
import re
from pathlib import Path
from datetime import datetime

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "src"
REPORT_PATH = ROOT / "RESOURCE_REPORT.md"

# Fallback/known package constants resolved from cpu_pkg.vhd
DEFAULT_CONSTANTS = {
    "DATA_WIDTH": 32,
    "ADDR_WIDTH": 12,
    "REG_ADDR_W": 3,
    "OPCODE_WIDTH": 6,
    "IMM_WIDTH": 16,
    "FLAG_WIDTH": 3,
}


def load_pkg_constants(pkg_path: Path) -> dict[str, int]:
    consts = dict(DEFAULT_CONSTANTS)
    if not pkg_path.exists():
        return consts
    text = pkg_path.read_text(encoding="utf-8", errors="ignore")
    for m in re.finditer(r"constant\s+(\w+)\s*:\s*(?:natural|integer|positive)\s*:=\s*(\d+)\s*;", text, re.I):
        consts[m.group(1)] = int(m.group(2))
    return consts


def eval_width_expr(expr: str, consts: dict[str, int]) -> int:
    expr = expr.strip()
    for k, v in consts.items():
        expr = re.sub(rf"\b{re.escape(k)}\b", str(v), expr)
    m = re.match(r"^(.+?)\s+downto\s+(.+?)$", expr, re.I)
    if m:
        hi = int(eval(m.group(1), {"__builtins__": {}}, {}))
        lo = int(eval(m.group(2), {"__builtins__": {}}, {}))
        return abs(hi - lo) + 1
    m2 = re.match(r"^(.+?)\s+to\s+(.+?)$", expr, re.I)
    if m2:
        lo = int(eval(m2.group(1), {"__builtins__": {}}, {}))
        hi = int(eval(m2.group(2), {"__builtins__": {}}, {}))
        return abs(hi - lo) + 1
    return 1


def strip_comments(vhdl: str) -> str:
    return re.sub(r"--.*", "", vhdl)


def parse_signal_widths(clean_vhdl: str, consts: dict[str, int]) -> dict[str, int]:
    widths: dict[str, int] = {}

    # Parse enum types: type fsm_state_t is (A, B, C);
    enum_widths: dict[str, int] = {}
    for m in re.finditer(r"type\s+(\w+)\s+is\s*\(([^)]+)\)\s*;", clean_vhdl, re.I | re.S):
        tname = m.group(1)
        items = [x.strip() for x in m.group(2).split(",") if x.strip()]
        enum_widths[tname.lower()] = max(1, math.ceil(math.log2(max(2, len(items)))))

    # Parse constants inside architecture
    local_consts = dict(consts)
    for m in re.finditer(r"constant\s+(\w+)\s*:\s*(?:natural|integer|positive)\s*:=\s*(\d+)\s*;", clean_vhdl, re.I):
        local_consts[m.group(1)] = int(m.group(2))

    # Parse signal declarations: signal a, b : std_logic_vector(...);
    for m in re.finditer(r"signal\s+([^:;]+?)\s*:\s*([^;:=]+?)(?:\s*:=[^;]+)?;", clean_vhdl, re.I | re.S):
        names = [n.strip() for n in m.group(1).split(",") if n.strip()]
        typ = m.group(2).strip()
        tl = typ.lower()
        w = 1
        if tl == "std_logic" or tl == "boolean":
            w = 1
        elif "std_logic_vector" in tl or "unsigned" in tl or "signed" in tl:
            inner = re.search(r"\((.+)\)", typ)
            w = eval_width_expr(inner.group(1), local_consts) if inner else 1
        elif tl in enum_widths:
            w = enum_widths[tl]
        for n in names:
            widths[n.lower()] = w

    return widths


def extract_clocked_signals(clean_vhdl: str) -> set[str]:
    """Find signal targets assigned inside rising_edge(clk) / falling_edge(clk) blocks."""
    clocked: set[str] = set()
    # Locate processes and scan inside rising_edge/falling_edge branches
    for pm in re.finditer(r"process\s*\([^)]*\).*?end\s+process\s*;", clean_vhdl, re.I | re.S):
        proc = pm.group(0)
        if not re.search(r"(rising_edge|falling_edge)\s*\(", proc, re.I):
            continue
        # Capture all signal assignments after rising_edge/falling_edge up to end process
        edge_pos = re.search(r"(rising_edge|falling_edge)\s*\([^)]+\)\s*then", proc, re.I)
        if not edge_pos:
            continue
        body = proc[edge_pos.end():]
        for am in re.finditer(r"\b(\w+)\s*(?:\([^)]+\))?\s*<=", body):
            clocked.add(am.group(1).lower())
    return clocked


def eval_int_expr(expr: str, consts: dict[str, int]) -> int:
    """Evaluate the small integer expressions used in VHDL array bounds."""
    for name, value in consts.items():
        expr = re.sub(rf"\b{re.escape(name)}\b", str(value), expr, flags=re.I)
    return int(eval(expr.strip(), {"__builtins__": {}}, {}))


def parse_inferred_memories(clean_vhdl: str, consts: dict[str, int]) -> tuple[set[str], int]:
    """Return signal names and capacity for declared std_logic_vector arrays."""
    array_types: dict[str, int] = {}
    for match in re.finditer(
        r"type\s+(\w+)\s+is\s+array\s*\((.*)\)\s+of\s+std_logic_vector\s*\(([^;]+)\)\s*;",
        clean_vhdl,
        re.I | re.S,
    ):
        type_name, bounds, element_bounds = match.groups()
        range_match = re.match(r"\s*(.+?)\s+(to|downto)\s+(.+?)\s*$", bounds, re.I)
        if not range_match:
            continue
        first, _, last = range_match.groups()
        depth = abs(eval_int_expr(last, consts) - eval_int_expr(first, consts)) + 1
        width = eval_width_expr(element_bounds, consts)
        array_types[type_name.lower()] = depth * width

    memory_signals: set[str] = set()
    memory_bits = 0
    for match in re.finditer(r"signal\s+([^:;]+?)\s*:\s*(\w+)\s*;", clean_vhdl, re.I):
        names, type_name = match.groups()
        bits = array_types.get(type_name.lower())
        if bits is None:
            continue
        for name in names.split(","):
            memory_signals.add(name.strip().lower())
            memory_bits += bits
    return memory_signals, memory_bits


def estimate_alMs(clean_vhdl: str, reg_details: list[tuple[str, int]]) -> tuple[int, str]:
    """
    Heuristic Cyclone V ALM estimate (1 ALM = 2 adaptive 6-LUTs + 4 FFs):
      - Arithmetic chains (+/-): ~0.5 ALM per bit
      - Registered bits pack up to 4 FFs/ALM (or 2 FFs/ALM with distinct enables/muxes)
      - Muxes & combinational control logic
    """
    total_ffs = sum(w for _, w in reg_details)

    # Count unique +/- vector widths roughly
    arith_bits = 0
    if re.search(r"unsigned\s*\([^)]+\)\s*[+-]", clean_vhdl, re.I):
        # Count bit width of primary adder signal if 12 or 32
        if "ADDR_WIDTH" in clean_vhdl or "11 downto 0" in clean_vhdl:
            arith_bits += 12
        if "alu" in clean_vhdl.lower() and ("31 downto 0" in clean_vhdl or "DATA_WIDTH" in clean_vhdl):
            arith_bits += 32

    # Combinational assignments & mux select branches ('when ... else' or 'case')
    when_count = len(re.findall(r"\bwhen\b", clean_vhdl, re.I))
    elsif_count = len(re.findall(r"\belsif\b", clean_vhdl, re.I))

    # For fetch/control modules: ~1.1 ALMs per 2-bit arith + ~0.45 ALMs per FF (mux+FF packing) + control LUTs
    est = math.ceil(arith_bits * 0.55 + total_ffs * 0.45 + (when_count + elsif_count) * 0.6)
    note = f"~{arith_bits}b arith + {total_ffs} FFs + {when_count + elsif_count} mux/ctrl branches"
    return max(1, est), note


def parse_quartus_summary() -> dict[str, str] | None:
    for p in list(ROOT.glob("*.fit.summary")) + list((ROOT / "output_files").glob("*.fit.summary")):
        txt = p.read_text(encoding="utf-8", errors="ignore")
        info = {"file": str(p.relative_to(ROOT))}
        for key in ["Logic utilization (in ALMs)", "Total registers", "Total block memory bits"]:
            m = re.search(rf"{re.escape(key)}\s*:\s*(.+)", txt)
            if m:
                info[key] = m.group(1).strip()
        return info
    return None


def main() -> None:
    consts = load_pkg_constants(SRC_DIR / "cpu_pkg.vhd")
    vhd_files = sorted(SRC_DIR.glob("*.vhd"))

    modules = []
    total_ffs = 0
    total_est_alms = 0
    total_memory_bits = 0

    for vf in vhd_files:
        raw = vf.read_text(encoding="utf-8", errors="ignore")
        clean = strip_comments(raw)
        if not re.search(r"\bentity\s+\w+\s+is\b", clean, re.I):
            continue  # Skip package-only files

        ent_m = re.search(r"\bentity\s+(\w+)\s+is\b", clean, re.I)
        ent_name = ent_m.group(1) if ent_m else vf.stem

        widths = parse_signal_widths(clean, consts)
        clocked = extract_clocked_signals(clean)
        memory_signals, memory_bits = parse_inferred_memories(clean, consts)
        # The register file array has asynchronous reset and two asynchronous
        # read ports, so it is implemented in logic registers rather than M10K.
        # Count its full storage width as FFs instead of inferred RAM bits.
        if vf.stem.lower() == "register_file":
            memory_signals.clear()
            memory_bits = 0
            widths["registers"] = (2 ** consts["REG_ADDR_W"]) * consts["DATA_WIDTH"]
        # Array storage maps to embedded RAM, not individual fabric flip-flops.
        clocked -= memory_signals
        reg_details = sorted([(sig, widths.get(sig, 1)) for sig in clocked], key=lambda x: (-x[1], x[0]))
        ff_count = sum(w for _, w in reg_details)
        est_alms, note = estimate_alMs(clean, reg_details)
        if memory_bits:
            note += f"; {memory_bits:,} inferred RAM bits (array excluded from FFs/ALMs)"

        total_ffs += ff_count
        total_est_alms += est_alms
        total_memory_bits += memory_bits
        modules.append({
            "file": vf.name,
            "entity": ent_name,
            "ffs": ff_count,
            "est_alms": est_alms,
            "regs": reg_details,
            "note": note,
            "memory_bits": memory_bits,
        })

    quartus = parse_quartus_summary()

    lines = [
        "# FPGA Resource Utilization Tracker (Cyclone V: `5CSEMA5F31C6`)",
        "",
        f"*Auto-generated by [resource_tracker.py](file:///{(ROOT / 'tools' / 'resource_tracker.py').as_posix()}) on {datetime.now().strftime('%Y-%m-%d %H:%M')}*",
        "",
        "> [!NOTE]",
        "> **Total Flip-Flops (Registers)** count clocked scalar/vector registers; declared RAM arrays are reported separately as inferred RAM bits.",
        "> **Estimated ALMs** are a Cyclone V packing heuristic (final ranking ALMs come from Quartus Prime Lite 16.1 Flow Summary).",
        "",
        "## Summary by Module",
        "",
        "| Module (`src/`) | Entity | Exact Registers (FFs) | Estimated ALMs | Inferred RAM Bits | Notes |",
        "| :--- | :--- | :---: | :---: | :---: | :--- |",
    ]

    for m in modules:
        lines.append(f"| `{m['file']}` | `{m['entity']}` | **{m['ffs']}** | ~{m['est_alms']} | {m['memory_bits']:,} | {m['note']} |")

    lines.append(f"| **TOTAL (Current RTL)** | **{len(modules)} modules** | **{total_ffs}** | **~{total_est_alms}** | **{total_memory_bits:,}** | Cumulative across implemented stages |")
    lines.append("")

    if quartus:
        lines.extend([
            "## Quartus Prime Fitter Results",
            f"Source: `{quartus['file']}`",
            "",
            "| Metric | Value |",
            "| :--- | :--- |",
        ])
        for k, v in quartus.items():
            if k != "file":
                lines.append(f"| {k} | **{v}** |")
        lines.append("")
    else:
        lines.extend([
            "## Quartus Prime Fitter Results",
            "- Not compiled in Quartus yet. Once compiled, re-run `python tools/resource_tracker.py` to auto-import `output_files/*.fit.summary`.",
            "",
        ])

    lines.append("## Detailed Register Breakdown")
    lines.append("")
    for m in modules:
        lines.append(f"### `{m['entity']}` (`{m['file']}` — {m['ffs']} FFs)")
        lines.append("| Register Signal | Width (FFs) |")
        lines.append("| :--- | :---: |")
        for sig, w in m["regs"]:
            lines.append(f"| `{sig}` | {w} |")
        lines.append("")

    REPORT_PATH.write_text("\n".join(lines), encoding="utf-8")

    print(f"Resource Tracker Updated: {REPORT_PATH.name}")
    print(f"{'Entity':<20} {'FFs':>6} {'Est ALMs':>10}")
    print("-" * 40)
    for m in modules:
        print(f"{m['entity']:<20} {m['ffs']:>6} {('~' + str(m['est_alms'])):>10}")
    print("-" * 40)
    print(f"{'TOTAL':<20} {total_ffs:>6} {('~' + str(total_est_alms)):>10}")


if __name__ == "__main__":
    main()
