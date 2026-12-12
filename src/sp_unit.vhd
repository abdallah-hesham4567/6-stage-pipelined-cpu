--------------------------------------------------------------------------------
-- Entity: sp_unit
-- Description: Execute-2 (E2) 12-bit Stack Pointer (SP) Unit.
--   * Reset value: 4095 (0xFFF, top of 4096-word RAM).
--   * ALM Optimization: Uses ONE shared 12-bit +1/-1 adder for both next-SP and
--     sp_plus1_out, plus dedicated FF clock-enable (sp_en) instead of hold mux.
--   * STACK_PUSH ("01"): sp_out = SP (write address), SP <= SP - 1 (post-dec).
--   * STACK_POP  ("10"): sp_plus1_out = SP + 1 (read address), SP <= SP + 1.
--   * STACK_NONE ("00"): SP holds.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity sp_unit is
    port (
        clk          : in  std_logic;
        reset_in     : in  std_logic;
        stack_op     : in  std_logic_vector(1 downto 0); -- 00:none, 01:push, 10:pop
        sp_out       : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        sp_plus1_out : out std_logic_vector(ADDR_WIDTH - 1 downto 0)
    );
end entity sp_unit;

architecture rtl of sp_unit is
    constant SP_INIT : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '1'); -- 4095 (0xFFF)
    constant SP_ZERO : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    constant SP_FULL : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '1');

    signal sp_reg       : std_logic_vector(ADDR_WIDTH - 1 downto 0) := SP_INIT;
    signal sp_delta     : signed(ADDR_WIDTH - 1 downto 0);
    signal sp_adder_out : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal sp_en        : std_logic;
begin
    -- Single shared 12-bit +1 / -1 adder:
    --   -1 (0xFFF) when STACK_PUSH, +1 (0x001) when STACK_POP or idle
    sp_delta     <= to_signed(-1, ADDR_WIDTH) when stack_op = STACK_PUSH else to_signed(1, ADDR_WIDTH);
    sp_adder_out <= std_logic_vector(unsigned(sp_reg) + unsigned(sp_delta));

    -- Block operations that would cross the 4096-word RAM boundaries.
    -- PUSH cannot proceed below address 0x000.
    -- POP cannot proceed above the reset stack position 0xFFF.
    sp_en <= '1' when
             (stack_op = STACK_PUSH and sp_reg /= SP_ZERO) or
             (stack_op = STACK_POP and sp_reg /= SP_FULL)
             else '0';

    process(clk, reset_in)
    begin
        if reset_in = '1' then
            sp_reg <= SP_INIT;
        elsif rising_edge(clk) then
            if sp_en = '1' then
                sp_reg <= sp_adder_out;
            end if;
        end if;
    end process;

    sp_out       <= sp_reg;
    sp_plus1_out <= sp_adder_out;
end architecture rtl;
