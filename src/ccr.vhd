--------------------------------------------------------------------------------
-- Entity: ccr
-- Description: Condition Code Register (CCR: Z, N, C) + Shadow CCR (for INT/RTI).
--   * Total: 6 Flip-Flops (3 ccr_reg + 3 shadow_ccr_reg).
--   * Flag bits: 0 = Z, 1 = N, 2 = C.
--   * Supports per-bit updates from E1 (flag_ctl), flag clearing from E2
--     branch_unit (flag_clr), Shadow save (save_flags), and restore (rti_e2).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity ccr is
    port (
        clk        : in  std_logic;
        reset_in   : in  std_logic;
        alu_flags  : in  std_logic_vector(FLAG_WIDTH - 1 downto 0); -- 0:Z, 1:N, 2:C
        flag_ctl   : in  std_logic_vector(1 downto 0);              -- 00:none, 01:ZN, 10:ZNC, 11:SETC
        flag_clr   : in  std_logic_vector(FLAG_WIDTH - 1 downto 0); -- From branch_unit in E2
        save_flags : in  std_logic;                                 -- Save CCR -> Shadow_CCR (INT/INTR)
        rti_e2     : in  std_logic;                                 -- Restore Shadow_CCR -> CCR (RTI)
        ccr_out    : out std_logic_vector(FLAG_WIDTH - 1 downto 0);
        shadow_out : out std_logic_vector(FLAG_WIDTH - 1 downto 0)
    );
end entity ccr;

architecture rtl of ccr is
    signal ccr_reg        : std_logic_vector(FLAG_WIDTH - 1 downto 0) := (others => '0');
    signal shadow_ccr_reg : std_logic_vector(FLAG_WIDTH - 1 downto 0) := (others => '0');

    signal flag_en        : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal set_c          : std_logic;
    signal wr_en          : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal next_ccr       : std_logic_vector(FLAG_WIDTH - 1 downto 0);
begin
    -- Decode flag_ctl (already gated by instruction validity in E1)
    with flag_ctl select
        flag_en <= "011" when FLAG_ZN,   -- Z, N only (preserve C)
                   "111" when FLAG_ZNC,  -- Z, N, C
                   "000" when others;    -- NONE or SETC

    set_c <= '1' when flag_ctl = FLAG_SETC else '0';

    -- Per-bit write enable
    wr_en(0) <= flag_en(0) or flag_clr(0) or rti_e2;
    wr_en(1) <= flag_en(1) or flag_clr(1) or rti_e2;
    wr_en(2) <= flag_en(2) or set_c or flag_clr(2) or rti_e2;

    -- Next-flag priority mux (matching schematic)
    next_ccr(0) <= shadow_ccr_reg(0) when rti_e2 = '1' else
                   '0'               when flag_clr(0) = '1' else
                   alu_flags(0);

    next_ccr(1) <= shadow_ccr_reg(1) when rti_e2 = '1' else
                   '0'               when flag_clr(1) = '1' else
                   alu_flags(1);

    next_ccr(2) <= shadow_ccr_reg(2) when rti_e2 = '1' else
                   '1'               when set_c = '1' else
                   '0'               when flag_clr(2) = '1' else
                   alu_flags(2);

    -- Sequential registers
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            ccr_reg        <= (others => '0');
            shadow_ccr_reg <= (others => '0');
        elsif rising_edge(clk) then
            for i in 0 to FLAG_WIDTH - 1 loop
                if wr_en(i) = '1' then
                    ccr_reg(i) <= next_ccr(i);
                end if;
            end loop;

            if save_flags = '1' then
                shadow_ccr_reg <= ccr_reg;
            end if;
        end if;
    end process;

    ccr_out    <= ccr_reg;
    shadow_out <= shadow_ccr_reg;
end architecture rtl;
