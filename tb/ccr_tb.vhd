--------------------------------------------------------------------------------
-- Testbench: ccr_tb
-- Description: Comprehensive self-checking testbench for ccr + branch_unit.
--   Covers reset, every flag control mode, taken/not-taken branches,
--   unconditional branches, flag-clear/RTI priority, shadow save timing,
--   and interrupt/RTI behavior.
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

        procedure check_ccr(expected : std_logic_vector(2 downto 0); test_name : string) is
        begin
            assert ccr_out = expected
                report "FAIL " & test_name & ": CCR value mismatch"
                severity error;
        end procedure;

        procedure check_shadow(expected : std_logic_vector(2 downto 0); test_name : string) is
        begin
            assert shadow_out = expected
                report "FAIL " & test_name & ": Shadow CCR value mismatch"
                severity error;
        end procedure;

        procedure check_branch(
            taken_expected : std_logic;
            clr_expected   : std_logic_vector(2 downto 0);
            test_name      : string
        ) is
        begin
            assert branch_taken = taken_expected
                report "FAIL " & test_name & ": unexpected branch_taken"
                severity error;
            assert flag_clr = clr_expected
                report "FAIL " & test_name & ": flag_clr mismatch"
                severity error;
        end procedure;
    begin
        report "=== TEST 1: Reset -> CCR = 000, Shadow = 000 ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        check_ccr("000", "T1");
        check_shadow("000", "T1");

        report "=== TEST 2: FLAG_NONE ignores ALU flags ===" severity note;
        alu_flags <= "110";
        flag_ctl  <= FLAG_NONE;
        step(1);
        check_ccr("000", "T2");

        report "=== TEST 3: SETC sets C and preserves Z/N ===" severity note;
        alu_flags <= "111";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl <= FLAG_NONE;
        check_ccr("111", "T3a");

        flag_ctl <= FLAG_SETC;
        step(1);
        flag_ctl <= FLAG_NONE;
        check_ccr("111", "T3b");

        reset_in <= '1';
        step(1);
        reset_in <= '0';
        alu_flags <= "001";
        flag_ctl  <= FLAG_ZN;
        step(1);
        flag_ctl  <= FLAG_NONE;
        check_ccr("001", "T3c");
        alu_flags <= "100";
        flag_ctl  <= FLAG_SETC;
        step(1);
        flag_ctl <= FLAG_NONE;
        check_ccr("101", "T3d");

        report "=== TEST 4: FLAG_ZN updates Z/N and preserves C ===" severity note;
        alu_flags <= "010";
        flag_ctl  <= FLAG_ZN;
        step(1);
        flag_ctl <= FLAG_NONE;
        check_ccr("110", "T4");

        report "=== TEST 5: FLAG_ZNC updates Z/N/C ===" severity note;
        alu_flags <= "111";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl  <= FLAG_NONE;
        check_ccr("111", "T5");

        report "=== TEST 6: Taken conditional branches clear tested flags ===" severity note;
        -- JZ taken -> clears Z (111 -> 110)
        is_branch   <= '1';
        branch_cond <= COND_Z;
        wait for 1 ns;
        check_branch('1', "001", "T6a-JZ");
        step(1);
        check_ccr("110", "T6a-JZ");

        -- JN taken -> clears N (110 -> 100)
        branch_cond <= COND_N;
        wait for 1 ns;
        check_branch('1', "010", "T6b-JN");
        step(1);
        check_ccr("100", "T6b-JN");

        -- JC taken -> clears C (100 -> 000)
        branch_cond <= COND_C;
        wait for 1 ns;
        check_branch('1', "100", "T6c-JC");
        step(1);
        check_ccr("000", "T6c-JC");
        is_branch <= '0';

        report "=== TEST 7: Not-taken branches do not clear flags ===" severity note;
        -- JZ is not taken while Z = 0.
        is_branch   <= '1';
        branch_cond <= COND_Z;
        wait for 1 ns;
        check_branch('0', "000", "T7a-JZ-not-taken");
        step(1);
        check_ccr("000", "T7a-JZ-not-taken");

        -- JN is not taken while N = 0.
        branch_cond <= COND_N;
        wait for 1 ns;
        check_branch('0', "000", "T7b-JN-not-taken");
        step(1);

        -- JC is not taken while C = 0.
        branch_cond <= COND_C;
        wait for 1 ns;
        check_branch('0', "000", "T7c-JC-not-taken");
        step(1);
        is_branch <= '0';

        report "=== TEST 8: Unconditional branch is taken without clearing ===" severity note;
        alu_flags <= "101";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl <= FLAG_NONE;

        is_branch   <= '1';
        branch_cond <= COND_UNCOND;
        wait for 1 ns;
        check_branch('1', "000", "T8");
        step(1);
        check_ccr("101", "T8");
        is_branch <= '0';

        report "=== TEST 9: Interrupt Save_Flags & RTI Restore ===" severity note;
        -- Set CCR = 101 (C=1, N=0, Z=1)
        check_ccr("101", "T9-pre-INT");

        -- Save flags on INT/INTR
        save_flags <= '1';
        step(1);
        save_flags <= '0';
        check_shadow("101", "T9-save");

        -- Inside ISR: ALU overwrites CCR to 010
        alu_flags <= "010";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl  <= FLAG_NONE;
        check_ccr("010", "T9-ISR");
        check_shadow("101", "T9-ISR-shadow");

        -- RTI restores Shadow_CCR -> CCR = 101
        rti_e2 <= '1';
        step(1);
        rti_e2 <= '0';
        check_ccr("101", "T9-RTI");
        check_shadow("101", "T9-RTI-shadow");

        report "=== TEST 10: Save captures old CCR on same clock edge ===" severity note;
        alu_flags  <= "011";
        flag_ctl   <= FLAG_ZNC;
        save_flags <= '1';
        step(1);
        save_flags <= '0';
        flag_ctl   <= FLAG_NONE;
        check_ccr("011", "T10-CCR");
        check_shadow("101", "T10-shadow-old-CCR");

        report "=== TEST 11: RTI has priority over ALU and branch clear ===" severity note;
        rti_e2      <= '1';
        alu_flags   <= "111";
        flag_ctl    <= FLAG_ZNC;
        is_branch   <= '1';
        branch_cond <= COND_Z;
        wait for 1 ns;
        check_branch('1', "001", "T11-RTI-branch");
        step(1);
        rti_e2    <= '0';
        flag_ctl  <= FLAG_NONE;
        is_branch <= '0';
        check_ccr("101", "T11-RTI-priority");

        report "=== TEST 12: Reset also clears saved shadow CCR ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        check_ccr("000", "T12-reset-CCR");
        check_shadow("000", "T12-reset-shadow");

        report "=== TEST 13: is_branch=0 suppresses all branch clears ===" severity note;
        alu_flags <= "111";
        flag_ctl  <= FLAG_ZNC;
        step(1);
        flag_ctl    <= FLAG_NONE;
        is_branch   <= '0';
        branch_cond <= COND_C;
        wait for 1 ns;
        check_branch('0', "000", "T13");
        step(1);
        check_ccr("111", "T13");

        report "=== ALL 13 CCR + BRANCH TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
