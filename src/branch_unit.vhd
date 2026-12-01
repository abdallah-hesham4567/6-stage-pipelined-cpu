--------------------------------------------------------------------------------
-- Entity: branch_unit
-- Description: Execute-2 (E2) Branch Resolution & Flag-Clear Unit.
--   * Purely combinational (0 FFs, ~2 ALMs on Cyclone V).
--   * Evaluates unconditional (JMP/CALL) and conditional (JZ/JN/JC) branches
--     against CCR (bit 0 = Z, bit 1 = N, bit 2 = C).
--   * Asserts flag_clr(2:0) for the tested flag only when a conditional branch
--     is taken (as required by the ISA specification).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity branch_unit is
    port (
        is_branch    : in  std_logic;
        branch_cond  : in  std_logic_vector(1 downto 0);
        ccr          : in  std_logic_vector(FLAG_WIDTH - 1 downto 0); -- 0:Z, 1:N, 2:C
        branch_taken : out std_logic;
        flag_clr     : out std_logic_vector(FLAG_WIDTH - 1 downto 0)  -- 0:clr Z, 1:clr N, 2:clr C
    );
end entity branch_unit;

architecture rtl of branch_unit is
    signal cond_hit : std_logic;
    signal taken_i  : std_logic;
begin
    -- 4:1 condition multiplexer on CCR
    with branch_cond select
        cond_hit <= '1'    when COND_UNCOND, -- 00: JMP / CALL
                    ccr(0) when COND_Z,      -- 01: JZ
                    ccr(1) when COND_N,      -- 10: JN
                    ccr(2) when others;      -- 11: JC

    taken_i      <= is_branch and cond_hit;
    branch_taken <= taken_i;

    -- Clear the tested flag only when conditional branch is taken
    flag_clr(0) <= taken_i when branch_cond = COND_Z else '0';
    flag_clr(1) <= taken_i when branch_cond = COND_N else '0';
    flag_clr(2) <= taken_i when branch_cond = COND_C else '0';
end architecture rtl;
