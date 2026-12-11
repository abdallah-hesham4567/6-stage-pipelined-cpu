--------------------------------------------------------------------------------
-- Entity: control_unit
-- Description: Combinational Decode Control Unit for all 29 ISA instructions.
--   * Purely combinational (0 FFs, ALM-optimized).
--   * Exploits opcode bit encoding from Phase 1 Design Report:
--       - opcode(5)   -> is_two_word
--       - opcode(2:0) -> alu_op directly for ALU/Memory/One-Op instructions
--       - opcode(1:0) -> branch_cond directly for Branch/CALL instructions
--   * Expands SWAP into 2 micro-ops based on swap_phase ('0' / '1').
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity control_unit is
    port (
        opcode            : in  std_logic_vector(OPCODE_WIDTH - 1 downto 0);
        swap_phase        : in  std_logic;
        ctrl              : out control_signals_t;
        is_two_word       : out std_logic;
        is_swap           : out std_logic;
        decode_stop_fetch : out std_logic;
        br_in_id          : out std_logic
    );
end entity control_unit;

architecture rtl of control_unit is
begin
    is_two_word <= opcode(5);
    is_swap     <= '1' when opcode = OP_SWAP else '0';

    process(opcode, swap_phase)
        variable c : control_signals_t;
    begin
        -- Safe defaults (prevents any inferred latches)
        c                 := NOP_CTRL;
        decode_stop_fetch <= '0';
        br_in_id          <= '0';

        case opcode is
            when OP_NOP =>
                null;

            when OP_HLT =>
                c.halt            := '1';
                decode_stop_fetch <= '1';

            when OP_SETC =>
                c.flag_ctl := FLAG_SETC;

            when OP_OUT =>
                c.alu_op := ALU_PASS;
                c.b_sel  := BSEL_R2;
                c.out_en := '1';

            when OP_NOT =>
                c.alu_op    := opcode(2 downto 0); -- ALU_NOT
                c.flag_ctl  := FLAG_ZN;
                c.reg_write := '1';

            when OP_INC =>
                c.alu_op    := opcode(2 downto 0); -- ALU_INC
                c.flag_ctl  := FLAG_ZNC;
                c.reg_write := '1';

            when OP_MOV =>
                c.alu_op    := opcode(2 downto 0); -- ALU_PASS
                c.b_sel     := BSEL_R2;
                c.reg_write := '1';

            when OP_ADD | OP_SUB =>
                c.alu_op    := opcode(2 downto 0);
                c.b_sel     := BSEL_R2;
                c.flag_ctl  := FLAG_ZNC;
                c.reg_write := '1';

            when OP_AND =>
                c.alu_op    := opcode(2 downto 0); -- ALU_AND
                c.b_sel     := BSEL_R2;
                c.flag_ctl  := FLAG_ZN;
                c.reg_write := '1';

            when OP_IN =>
                c.alu_op    := opcode(2 downto 0); -- ALU_PASS
                c.b_sel     := BSEL_IN;
                c.reg_write := '1';

            when OP_CMP =>
                c.alu_op   := opcode(2 downto 0); -- ALU_SUB
                c.b_sel    := BSEL_R2;
                c.flag_ctl := FLAG_ZNC;

            when OP_SWAP =>
                c.alu_op    := ALU_PASS;
                c.reg_write := '1';
                if swap_phase = '0' then
                    c.t_write := '1';
                    c.b_sel   := BSEL_R2;
                else
                    c.t_write := '0';
                    c.b_sel   := BSEL_TEMP;
                end if;

            when OP_PUSH =>
                c.mem_write := '1';
                c.stack_op  := STACK_PUSH;

            when OP_POP =>
                c.mem_read  := '1';
                c.reg_write := '1';
                c.wb_sel    := '1';
                c.stack_op  := STACK_POP;

            when OP_RET =>
                c.mem_read        := '1';
                c.stack_op        := STACK_POP;
                decode_stop_fetch <= '1';
                br_in_id          <= '1';

            when OP_RTI =>
                c.mem_read        := '1';
                c.stack_op        := STACK_POP;
                c.int_ctl         := INT_RTI;
                decode_stop_fetch <= '1';
                br_in_id          <= '1';

            when OP_INT =>
                c.mem_write       := '1';
                c.SelPcn          := '1';
                c.stack_op        := STACK_PUSH;
                c.int_ctl         := INT_SW;
                decode_stop_fetch <= '1';
                br_in_id          <= '1';

            when OP_IADD | OP_SHL =>
                c.alu_op    := opcode(2 downto 0);
                c.b_sel     := BSEL_IMM;
                c.flag_ctl  := FLAG_ZNC;
                c.reg_write := '1';

            when OP_SHR =>
                c.alu_op    := opcode(2 downto 0); -- ALU_SHR
                c.b_sel     := BSEL_IMM;
                c.flag_ctl  := FLAG_ZN;
                c.reg_write := '1';

            when OP_LDM =>
                c.alu_op    := opcode(2 downto 0); -- ALU_PASS
                c.b_sel     := BSEL_IMM;
                c.reg_write := '1';

            when OP_LDD =>
                c.alu_op    := opcode(2 downto 0); -- ALU_ADD (Rsrc1 + offset)
                c.b_sel     := BSEL_IMM;
                c.mem_read  := '1';
                c.reg_write := '1';
                c.wb_sel    := '1';

            when OP_STD =>
                c.alu_op    := opcode(2 downto 0); -- ALU_ADD (Rsrc2 + offset)
                c.b_sel     := BSEL_IMM;
                c.mem_write := '1';

            when OP_JMP | OP_JZ | OP_JN | OP_JC =>
                c.alu_op      := ALU_PASS;
                c.b_sel       := BSEL_IMM;
                c.is_branch   := '1';
                c.branch_cond := opcode(1 downto 0);
                br_in_id      <= '1';

            when OP_CALL =>
                c.alu_op      := ALU_PASS;
                c.b_sel       := BSEL_IMM;
                c.is_branch   := '1';
                c.branch_cond := opcode(1 downto 0); -- COND_UNCOND
                c.mem_write   := '1';
                c.SelPcn      := '1';
                c.stack_op    := STACK_PUSH;
                br_in_id      <= '1';

            when others =>
                null;
        end case;

        ctrl <= c;
    end process;
end architecture rtl;
