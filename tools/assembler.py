#!/usr/bin/env python3
"""Assemble programs for the 6-stage CPU into ModelSim HEX and Quartus MIF."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import re


DEPTH = 4096
WORD_MASK = 0xFFFFFFFF
IMM_MASK = 0xFFFF

# The opcode and register field positions match cpu_pkg.vhd and processor_top.vhd.
# Integer operand descriptors are register field shifts in the first word.
INSTRUCTIONS = {
    "NOP": (0, ()),
    "HLT": (1, ()),
    "SETC": (2, ()),
    "OUT": (3, (23,)),
    "NOT": (4, (23,)),
    "INC": (5, (23,)),
    "MOV": (8, (23, 20)),
    "ADD": (9, (23, 20, 17)),
    "SUB": (10, (23, 20, 17)),
    "AND": (11, (23, 20, 17)),
    "IN": (16, (23,)),
    "CMP": (18, (23, 20)),
    "SWAP": (24, (23, 20)),
    "PUSH": (25, (23,)),
    "POP": (26, (23,)),
    "RET": (27, ()),
    "RTI": (28, ()),
    "INT": (29, ("vector",)),
    "IADD": (33, (23, 20, "signed")),
    "SHL": (38, (23, "shift")),
    "SHR": (39, (23, "shift")),
    "LDM": (40, (23, "unsigned")),
    "LDD": (41, (23, "memory")),
    # STD names the value register first, but encodes the base in Rsrc1.
    "STD": (49, (17, "memory")),
    "JMP": (56, ("address",)),
    "JZ": (57, ("address",)),
    "JN": (58, ("address",)),
    "JC": (59, ("address",)),
    "CALL": (60, ("address",)),
}

IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
NUMBER = re.compile(
    r"([+-]?)(0[xX][0-9A-Fa-f]+|[0-9A-Fa-f]+[hH]|0[bB][01]+|[0-9]+)"
)
COMMENT = re.compile(r"--|//|[;#]")
MEMORY_OPERAND = re.compile(r"([^()]+)\(\s*([^()]+?)\s*\)")


class AssemblyError(ValueError):
    """An assembly program could not be encoded."""


@dataclass(frozen=True)
class Statement:
    line: int
    address: int
    mnemonic: str
    operands: tuple[str, ...]


def parse_number(token: str) -> int | None:
    match = NUMBER.fullmatch(token)
    if match is None:
        return None
    sign, digits = match.groups()
    digits = digits.lower()
    if digits.endswith("h"):
        value = int(digits[:-1], 16)
    elif digits.startswith(("0x", "0b")):
        value = int(digits, 0)
    else:
        value = int(digits, 10)
    return -value if sign == "-" else value


def operand_value(token: str, labels: dict[str, int]) -> int:
    value = parse_number(token)
    if value is not None:
        return value
    if IDENTIFIER.fullmatch(token):
        if token.upper() in labels:
            return labels[token.upper()]
        raise AssemblyError(f"undefined label '{token}'")
    raise AssemblyError(f"invalid number or label '{token}'")


def bounded(value: int, low: int, high: int, description: str) -> int:
    if not low <= value <= high:
        raise AssemblyError(f"{description} {value} is out of range ({low}..{high})")
    return value


def register(token: str) -> int:
    if not re.fullmatch(r"R[0-7]", token, re.IGNORECASE):
        raise AssemblyError(f"invalid register '{token}'; expected R0 through R7")
    return int(token[1])


def signed_immediate(token: str, labels: dict[str, int]) -> int:
    # Explicit hex and binary literals may give the raw 16-bit pattern.
    literal = token.removeprefix("+").lower()
    raw_bits = literal.startswith(("0x", "0b")) or literal.endswith("h")
    upper = IMM_MASK if raw_bits and not token.startswith("-") else 32767
    return bounded(operand_value(token, labels), -32768, upper, "signed immediate") & IMM_MASK


def parse_source(source: str) -> tuple[list[Statement], dict[str, int]]:
    address = 0
    labels: dict[str, int] = {}
    occupied: dict[int, int] = {}
    statements = []
    for line_number, raw_line in enumerate(source.splitlines(), start=1):
        try:
            line = COMMENT.split(raw_line, maxsplit=1)[0].strip()
            if ":" in line:
                label, line = (part.strip() for part in line.split(":", 1))
                if not IDENTIFIER.fullmatch(label) or parse_number(label) is not None:
                    raise AssemblyError(f"invalid label '{label}'")
                key = label.upper()
                if key in labels:
                    raise AssemblyError(f"duplicate label '{label}'")
                labels[key] = bounded(address, 0, DEPTH - 1, "label address")
            if not line:
                continue

            fields = line.split(maxsplit=1)
            mnemonic = fields[0].upper()
            operands = tuple(part.strip() for part in fields[1].split(",")) if len(fields) == 2 else ()
            if mnemonic in (".ORG", ".WORD"):
                expected, size = 1, 1
            elif mnemonic in INSTRUCTIONS:
                opcode, descriptors = INSTRUCTIONS[mnemonic]
                expected, size = len(descriptors), 1 + (opcode >> 5)
            else:
                raise AssemblyError(f"unknown instruction or directive '{fields[0]}'")
            if len(operands) != expected or any(not operand for operand in operands):
                raise AssemblyError(f"{mnemonic} expects {expected} operand(s)")

            if mnemonic == ".ORG":
                origin = parse_number(operands[0])
                if origin is None:
                    raise AssemblyError(".ORG requires a numeric word address")
                address = bounded(origin, 0, DEPTH - 1, "origin")
                continue

            bounded(address + size - 1, 0, DEPTH - 1, "last word address")
            for word_address in range(address, address + size):
                if word_address in occupied:
                    raise AssemblyError(
                        f"address {word_address:03X}h already written on line {occupied[word_address]}"
                    )
                occupied[word_address] = line_number
            statements.append(Statement(line_number, address, mnemonic, operands))
            address += size
        except ValueError as error:
            raise AssemblyError(f"line {line_number}: {error}") from error
    return statements, labels


def encode(statement: Statement, labels: dict[str, int]) -> tuple[int, ...]:
    mnemonic, operands = statement.mnemonic, statement.operands
    if mnemonic == ".WORD":
        value = operand_value(operands[0], labels)
        return (bounded(value, -(1 << 31), WORD_MASK, "data word") & WORD_MASK,)

    opcode, descriptors = INSTRUCTIONS[mnemonic]
    first_word = opcode << 26
    second_word = 0
    for token, descriptor in zip(operands, descriptors):
        if isinstance(descriptor, int):
            first_word |= register(token) << descriptor
        elif descriptor == "memory":
            memory = MEMORY_OPERAND.fullmatch(token)
            if memory is None:
                raise AssemblyError(f"invalid memory operand '{token}'; expected offset(Rn)")
            offset, base = (part.strip() for part in memory.groups())
            first_word |= register(base) << 20
            second_word = signed_immediate(offset, labels)
        elif descriptor == "signed":
            second_word = signed_immediate(token, labels)
        elif descriptor in ("shift", "vector"):
            value = operand_value(token, {})
            if descriptor == "shift":
                second_word = bounded(value, 0, 31, "shift count")
            else:
                first_word |= bounded(value, 0, 1, "interrupt index")
        elif descriptor == "address":
            second_word = bounded(operand_value(token, labels), 0, DEPTH - 1, "branch target")
        else:
            second_word = bounded(operand_value(token, labels), 0, IMM_MASK, "immediate")
    return (first_word, second_word) if opcode >> 5 else (first_word,)


def assemble(source: str) -> list[int]:
    """Return words from address zero through the last emitted address."""
    statements, labels = parse_source(source)
    words: dict[int, int] = {}
    for statement in statements:
        try:
            for offset, word in enumerate(encode(statement, labels)):
                if statement.address + offset == 0:
                    bounded(word, 0, DEPTH - 1, "reset vector at address 000h")
                words[statement.address + offset] = word
        except ValueError as error:
            raise AssemblyError(f"line {statement.line}: {error}") from error
    if 0 not in words:
        raise AssemblyError("missing reset vector; place a .WORD at address 000h")
    return [words.get(address, 0) for address in range(max(words) + 1)]


def format_hex(words: list[int]) -> str:
    return "".join(f"{word:08X}\n" for word in words)


def format_mif(words: list[int]) -> str:
    lines = ["WIDTH=32;", f"DEPTH={DEPTH};", "ADDRESS_RADIX=HEX;", "DATA_RADIX=HEX;", "CONTENT BEGIN"]
    lines.extend(f"    {address:03X} : {word:08X};" for address, word in enumerate(words))
    if len(words) < DEPTH:
        lines.append(f"    [{len(words):03X}..{DEPTH - 1:03X}] : 00000000;")
    lines.append("END;")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="assembly source file")
    parser.add_argument("-o", "--output", type=Path, help="output prefix without .hex or .mif")
    args = parser.parse_args()
    prefix = args.output if args.output is not None else args.source.with_suffix("")
    hex_path = prefix.parent / f"{prefix.name}.hex"
    mif_path = prefix.parent / f"{prefix.name}.mif"
    try:
        if args.source.resolve() in (hex_path.resolve(), mif_path.resolve()):
            raise AssemblyError("output would overwrite the assembly source; use -o to set another prefix")
        words = assemble(args.source.read_text(encoding="utf-8-sig"))
        prefix.parent.mkdir(parents=True, exist_ok=True)
        hex_path.write_text(format_hex(words), encoding="ascii")
        mif_path.write_text(format_mif(words), encoding="ascii")
    except (AssemblyError, OSError, UnicodeError) as error:
        parser.exit(1, f"{args.source}: {error}\n")
    print(f"Assembled {len(words)} words into {hex_path} and {mif_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
