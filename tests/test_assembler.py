from pathlib import Path
import re
import unittest

from tools.assembler import AssemblyError, INSTRUCTIONS, assemble, format_hex, format_mif


ROOT = Path(__file__).resolve().parents[1]


class AssemblerTests(unittest.TestCase):
    def test_bundled_program_matches_reference_image_and_covers_isa(self):
        source = (ROOT / "sim/processor_program.asm").read_text(encoding="ascii")
        reference = (ROOT / "sim/processor_program.hex").read_text(encoding="ascii")
        expected = [line.split()[0] for line in reference.splitlines() if line.strip()]
        words = assemble(source)
        self.assertEqual(format_hex(words).splitlines(), expected)

        package = (ROOT / "src/cpu_pkg.vhd").read_text(encoding="ascii")
        opcodes = {
            mnemonic: int(bits, 2)
            for mnemonic, bits in re.findall(
                r'constant OP_(\w+)\s*:\s*std_logic_vector\(5 downto 0\)\s*:=\s*"([01]{6})"',
                package,
            )
        }
        self.assertEqual({name: spec[0] for name, spec in INSTRUCTIONS.items()}, opcodes)
        self.assertEqual(set(opcodes.values()), self.bundled_opcodes(words, 0x010))

    @staticmethod
    def bundled_opcodes(words, address):
        codes = set()
        while address < len(words):
            opcode = words[address] >> 26
            codes.add(opcode)
            address += 1 + (opcode >> 5)
        return codes

    def test_labels_offsets_and_word_addresses(self):
        words = assemble("""
            .ORG 0
            .WORD Start
            .ORG 008h
        start:
            JMP Done
            STD r7, FFFFh (r6)
            LDD R1, -32768(R2)
        done: HLT
        """)
        self.assertEqual(
            words,
            [8, *([0] * 7), 0xE0000000, 14, 0xC46E0000, 0xFFFF, 0xA4A00000, 0x8000, 0x04000000],
        )

    def test_mif_fills_remaining_addresses(self):
        words = assemble(".WORD start\nstart: HLT")
        self.assertIn("DEPTH=4096;", format_mif(words))
        self.assertIn("001 : 04000000;", format_mif(words))
        self.assertIn("[002..FFF] : 00000000;", format_mif(words))

        full_memory = assemble(".WORD last\n.ORG 0xFFF\nlast: HLT")
        self.assertEqual(len(full_memory), 4096)
        self.assertTrue(format_mif(full_memory).endswith("    FFF : 04000000;\nEND;\n"))

    def test_rejects_invalid_programs(self):
        cases = (
            (".ORG 0x010\nHLT", "missing reset vector"),
            (".WORD 4096\nHLT", "line 1: reset vector"),
            (".WORD 1\nIN R8", "line 2: invalid register"),
            (".WORD 1\nMOV R1", "line 2: MOV expects 2"),
            (".WORD 1\nNOP R1", "line 2: NOP expects 0"),
            (".WORD 1\nXYZ", "line 2: unknown instruction"),
            (".WORD 1\nJMP missing", "line 2: undefined label"),
            (".WORD 1\nLoop: NOP\nloop: HLT", "line 3: duplicate label"),
            (".WORD 1\nLDM R0, 65536", "line 2: immediate"),
            (".WORD 1\nIADD R0, R1, -32769", "line 2: signed immediate"),
            (".WORD 1\nJN 0x1000", "line 2: branch target"),
            (".WORD 1\nSHR R2, 32", "line 2: shift count"),
            (".WORD 1\nINT 2", "line 2: interrupt index"),
            (".WORD 1\nLDD R0, 2(R1", "line 2: invalid memory operand"),
            (".WORD 1\n.ORG 2\nJMP 0\n.ORG 3\nHLT", "line 5: address 003h already written"),
            (".WORD 1\n.ORG 0xFFF\nLDM R1, 1", "line 3: last word address"),
        )
        for source, message in cases:
            with self.subTest(source=source), self.assertRaisesRegex(AssemblyError, message):
                assemble(source)


if __name__ == "__main__":
    unittest.main()
