--------------------------------------------------------------------------------
-- Entity: alu
-- Description: 32-bit Execute-1 (E1) Arithmetic Logic Unit (0 FFs, ALM-optimized).
--   * Single shared 33-bit adder/subtractor handles ADD, SUB, and INC.
--   * Single shared 33-bit logical right barrel-shifter handles both SHR and
--     SHL (via wire-only bit-reversal) with exact Carry-out on SHL.
--   * Computes Result(31:0) and Flags(2:0) = (C, N, Z).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity alu is
    port (
        op_a      : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        op_b      : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        alu_op    : in  std_logic_vector(2 downto 0);
        result    : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        alu_flags : out std_logic_vector(FLAG_WIDTH - 1 downto 0) -- 0:Z, 1:N, 2:C
    );
end entity alu;

architecture rtl of alu is
    function bit_reverse(v : std_logic_vector(DATA_WIDTH - 1 downto 0))
        return std_logic_vector is
        variable res : std_logic_vector(DATA_WIDTH - 1 downto 0);
    begin
        for i in 0 to DATA_WIDTH - 1 loop
            res(i) := v(DATA_WIDTH - 1 - i);
        end loop;
        return res;
    end function bit_reverse;

    signal add_op_b    : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal add_cin     : std_logic;
    signal add_sum     : unsigned(DATA_WIDTH + 1 downto 0);
    signal add_res     : std_logic_vector(DATA_WIDTH downto 0);

    signal sh_in       : std_logic_vector(DATA_WIDTH downto 0);
    signal sh_out      : std_logic_vector(DATA_WIDTH downto 0);
    signal sh_res_32   : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal sh_carry    : std_logic;

    signal result_i    : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal c_flag      : std_logic;
begin
    -- Shared 33-bit Adder / Subtractor (ADD, SUB, INC)
    add_op_b <= (not op_b)      when alu_op = ALU_SUB else
                (others => '0') when alu_op = ALU_INC else
                op_b;

    add_cin <= '1' when alu_op = ALU_SUB or alu_op = ALU_INC else '0';

    -- The extra low bit supplies carry-in to a single addition. Its sum bit
    -- is discarded, leaving the original 32-bit result and carry-out.
    add_sum <= unsigned('0' & op_a & '1') + unsigned('0' & add_op_b & add_cin);
    add_res <= std_logic_vector(add_sum(DATA_WIDTH + 1 downto 1));

    -- Shared 33-bit Logical Barrel Shifter (SHL via bit-reversal, SHR direct)
    sh_in     <= (bit_reverse(op_a) & '0') when alu_op = ALU_SHL else ('0' & op_a);
    sh_out    <= std_logic_vector(shift_right(unsigned(sh_in), to_integer(unsigned(op_b(4 downto 0)))));
    sh_res_32 <= bit_reverse(sh_out(DATA_WIDTH downto 1)) when alu_op = ALU_SHL else
                 sh_out(DATA_WIDTH - 1 downto 0);
    sh_carry  <= sh_out(0) when alu_op = ALU_SHL else '0';

    -- Result multiplexer
    with alu_op select
        result_i <= op_b                         when ALU_PASS,
                    add_res(DATA_WIDTH - 1 downto 0) when ALU_ADD,
                    add_res(DATA_WIDTH - 1 downto 0) when ALU_SUB,
                    (op_a and op_b)              when ALU_AND,
                    (not op_a)                   when ALU_NOT,
                    add_res(DATA_WIDTH - 1 downto 0) when ALU_INC,
                    sh_res_32                    when ALU_SHL,
                    sh_res_32                    when others; -- ALU_SHR

    -- Carry output mux
    with alu_op select
        c_flag <= add_res(DATA_WIDTH) when ALU_ADD,
                  add_res(DATA_WIDTH) when ALU_SUB,
                  add_res(DATA_WIDTH) when ALU_INC,
                  sh_carry            when ALU_SHL,
                  '0'                 when others;

    result <= result_i;

    -- Flags: 0 = Z, 1 = N, 2 = C
    alu_flags(0) <= '1' when result_i = x"00000000" else '0';
    alu_flags(1) <= result_i(DATA_WIDTH - 1);
    alu_flags(2) <= c_flag;
end architecture rtl;
