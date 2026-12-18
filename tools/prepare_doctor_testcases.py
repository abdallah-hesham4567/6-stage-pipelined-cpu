#!/usr/bin/env python3
"""Normalize the instructor's hexadecimal test cases and assemble them.

The supplied files use bare hexadecimal literals and a bare reset/vector word.
The project assembler uses explicit 0x prefixes and .WORD directives, so this
adapter creates normalized copies without modifying the supplied originals.
"""

from __future__ import annotations

from pathlib import Path
import re
import sys

TOOLS_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS_DIR))
import assembler  # noqa: E402

ROOT = TOOLS_DIR.parent
OUTPUT_DIR = ROOT / "build" / "doctor_testcases"
CASE_NAMES = ("OneOperand", "TwoOperand", "Memory", "Branch", "BranchPrediction")
SOURCE_DIR_CANDIDATES = (ROOT / "TestCases" / "TestCases", ROOT / "tb")

# Match a complete bare hexadecimal token, but never a piece of a register or
# identifier (for example, the 1 in R1). Mnemonics are explicitly excluded.
HEX_TOKEN = re.compile(r"(?<![A-Za-z0-9_])([+-]?)([0-9A-Fa-f]+)(?![A-Za-z0-9_])")
BARE_WORD = re.compile(r"[0-9A-Fa-f]+\Z")


def normalize(source: str) -> str:
    normalized_lines: list[str] = []
    for raw_line in source.splitlines():
        parts = assembler.COMMENT.split(raw_line, maxsplit=1)
        code = parts[0]
        comment = raw_line[len(code) :]
        stripped = code.strip()

        # The instructor uses a bare word immediately after .ORG for reset
        # and interrupt vectors. Convert that data word to the assembler form.
        if BARE_WORD.fullmatch(stripped):
            code = code[: len(code) - len(code.lstrip())] + ".WORD 0x" + stripped
        else:
            def prefix_hex(match: re.Match[str]) -> str:
                sign, digits = match.groups()
                if digits.upper() in assembler.INSTRUCTIONS or digits.upper() in {"ORG", "WORD"}:
                    return match.group(0)
                return f"{sign}0x{digits}"

            code = HEX_TOKEN.sub(prefix_hex, code)

        normalized_lines.append(code + comment)
    return "\n".join(normalized_lines) + "\n"


def main() -> int:
    source_dir = next(
        (candidate for candidate in SOURCE_DIR_CANDIDATES
         if all((candidate / f"{name}.asm").is_file() for name in CASE_NAMES)),
        None,
    )
    if source_dir is None:
        expected = ", ".join(f"{name}.asm" for name in CASE_NAMES)
        raise FileNotFoundError(f"Could not find all instructor test cases ({expected})")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for name in CASE_NAMES:
        source_path = source_dir / f"{name}.asm"
        normalized_source = normalize(source_path.read_text(encoding="utf-8-sig"))
        words = assembler.assemble(normalized_source)

        asm_path = OUTPUT_DIR / f"{name}.asm"
        hex_path = OUTPUT_DIR / f"{name}.hex"
        mif_path = OUTPUT_DIR / f"{name}.mif"
        asm_path.write_text(normalized_source, encoding="utf-8")
        hex_path.write_text(assembler.format_hex(words), encoding="ascii")
        mif_path.write_text(assembler.format_mif(words), encoding="ascii")
        print(f"{name}: assembled {len(words)} words -> {hex_path.relative_to(ROOT)}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
