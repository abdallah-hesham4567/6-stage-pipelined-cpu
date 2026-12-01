--------------------------------------------------------------------------------
-- Testbench: ccr_tb
-- Description: Integrated self-checking testbench for ccr + branch_unit.
--   Tests Reset, Z/N-only updates (preserving C), Z/N/C updates, SETC,
--   dynamic flag clearing via branch_unit (JZ/JN/JC), and INT/RTI Shadow_CCR.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity ccr_tb is
end entity ccr_tb;

architecture sim of ccr_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '0';
    signal alu_flags    : std_logic_vector(FLAG_WIDTH - 1 downto 0) := "000";
    signal flag_ctl     : std_logic_vector(1 downto 0) := FLAG_NONE;
    signal save_flags   : std_logic := '0';
    signal rti_e2       : std_logic := '0';

    signal is_branch    : std_logic := '0';
    signal branch_cond  : std_logic_vector(1 downto 0) := COND_UNCOND;
    signal branch_taken : std_logic;
    signal flag_clr     : std_logic_vector(FLAG_WIDTH - 1 downto 0);

    signal ccr_out      : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal shadow_out   : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal sim_done     : boolean := false;
begin
    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    u_ccr : entity work.ccr
        port map (
            clk        => clk,
            reset_in   => reset_in,
            alu_flags  => alu_flags,
            flag_ctl   => flag_ctl,
            flag_clr   => flag_clr,
            save_flags => save_flags,
            rti_e2     => rti_e2,
            ccr_out    => ccr_out,
            shadow_out => shadow_out
        );

    u_branch : entity work.branch_unit
        port map (
            is_branch    => is_branch,
            branch_cond  => branch_cond,
            ccr          => ccr_out,
            branch_taken => branch_taken,
            flag_clr     => flag_clr
        );

    stim_proc : process
        procedure step(cycles : integer := 1) is
        begin
            for i in 1 to cycles loop
                wait until rising_edge(clk);
                wait for 1 ns;
            end loop;
        end procedure;
    begin
        report "=== TEST 1: Reset -> CCR = 000, Shadow = 000 ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        assert ccr_out = "000" and shadow_out = "000"
            report "FAIL T1: Reset must clear CCR and Shadow_CCR" severity error;

        report "=== TEST 2: SETC (flag_ctl = 11) -> C=1, Z/N preserved ===" severity note;
        flag_ctl <= FLAG_SETC;
        step(1);
        flag_ctl <= FLAG_NONE;
        assert ccr_out = "100" report "FAIL T2: SETC should set C=1 (100)" severity error;

        report "=== TEST 3: FLAG_ZN (01) -> Z=1, N=0, C preserved (=1) ===" severity note;
        alu_flags <= "001"; -- ALU C=0, N=0, Z=1
        flag_ctl  <= FLAG_ZN;
        step(1);
        flag_ctl  <= FLAG_NONE;
        assert ccr_out = "101" report "FAIL T3: FLAG_ZN must preserve C=1 -> expected 101" severity error;

        report "=== TEST 4: FLAG_ZNC (10) -> Z=1, N=1, C=1 ===" severity note;
        alu_flags <= "111";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl  <= FLAG_NONE;
        assert ccr_out = "111" report "FAIL T4: FLAG_ZNC should set 111" severity error;

        report "=== TEST 5: Dynamic Branch Clearing (JZ -> JN -> JC) ===" severity note;
        -- JZ taken -> clears Z (111 -> 110)
        is_branch   <= '1';
        branch_cond <= COND_Z;
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "001" report "FAIL T5a: JZ should be taken" severity error;
        step(1);
        assert ccr_out = "110" report "FAIL T5a: JZ must clear Z -> expected 110" severity error;

        -- JN taken -> clears N (110 -> 100)
        branch_cond <= COND_N;
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "010" report "FAIL T5b: JN should be taken" severity error;
        step(1);
        assert ccr_out = "100" report "FAIL T5b: JN must clear N -> expected 100" severity error;

        -- JC taken -> clears C (100 -> 000)
        branch_cond <= COND_C;
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "100" report "FAIL T5c: JC should be taken" severity error;
        step(1);
        assert ccr_out = "000" report "FAIL T5c: JC must clear C -> expected 000" severity error;
        is_branch <= '0';

        report "=== TEST 6: Interrupt Save_Flags & RTI Restore ===" severity note;
        -- Set CCR = 101 (C=1, N=0, Z=1)
        alu_flags <= "101";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl  <= FLAG_NONE;
        assert ccr_out = "101" report "FAIL T6: Pre-INT CCR should be 101" severity error;

        -- Save flags on INT/INTR
        save_flags <= '1';
        step(1);
        save_flags <= '0';
        assert shadow_out = "101" report "FAIL T6: Shadow_CCR must capture 101" severity error;

        -- Inside ISR: ALU overwrites CCR to 010
        alu_flags <= "010";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl  <= FLAG_NONE;
        assert ccr_out = "010" and shadow_out = "101"
            report "FAIL T6: ISR changed CCR to 010 while Shadow stays 101" severity error;

        -- RTI restores Shadow_CCR -> CCR = 101
        rti_e2 <= '1';
        step(1);
        rti_e2 <= '0';
        assert ccr_out = "101" report "FAIL T6: RTI must restore CCR to 101" severity error;

        report "=== ALL CCR + BRANCH INTEGRATION TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
