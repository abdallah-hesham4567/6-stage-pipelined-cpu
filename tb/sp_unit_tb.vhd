--------------------------------------------------------------------------------
-- Testbench: sp_unit_tb
-- Description: Self-checking testbench for sp_unit.
--   Tests Reset (0xFFF), PUSH sequence (post-decrement), HOLD (STACK_NONE),
--   POP sequence (pre-increment via sp_plus1_out), and Reset recovery.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity sp_unit_tb is
end entity sp_unit_tb;

architecture sim of sp_unit_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '0';
    signal stack_op     : std_logic_vector(1 downto 0) := STACK_NONE;
    signal sp_out       : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal sp_plus1_out : std_logic_vector(ADDR_WIDTH - 1 downto 0);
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

    dut : entity work.sp_unit
        port map (
            clk          => clk,
            reset_in     => reset_in,
            stack_op     => stack_op,
            sp_out       => sp_out,
            sp_plus1_out => sp_plus1_out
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
        report "=== TEST 1: Reset -> SP = 0xFFF (4095) ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        assert sp_out = x"FFF" report "FAIL T1: SP must reset to 0xFFF" severity error;

        report "=== TEST 2: 3x PUSH (Write addr = SP, then SP <- SP - 1) ===" severity note;
        stack_op <= STACK_PUSH;
        wait for 1 ns;
        assert sp_out = x"FFF" report "FAIL T2a: 1st PUSH addr should be 0xFFF" severity error;
        step(1); -- SP -> 0xFFE
        assert sp_out = x"FFE" report "FAIL T2b: After 1st PUSH SP should be 0xFFE" severity error;
        step(1); -- SP -> 0xFFD
        assert sp_out = x"FFD" report "FAIL T2c: After 2nd PUSH SP should be 0xFFD" severity error;
        step(1); -- SP -> 0xFFC
        assert sp_out = x"FFC" report "FAIL T2d: After 3rd PUSH SP should be 0xFFC" severity error;

        report "=== TEST 3: HOLD (STACK_NONE) ===" severity note;
        stack_op <= STACK_NONE;
        step(2);
        assert sp_out = x"FFC" report "FAIL T3: SP must hold at 0xFFC" severity error;

        report "=== TEST 4: 3x POP (Read addr = SP + 1, then SP <- SP + 1) ===" severity note;
        stack_op <= STACK_POP;
        wait for 1 ns;
        assert sp_plus1_out = x"FFD" report "FAIL T4a: 1st POP read addr should be 0xFFD" severity error;
        step(1); -- SP -> 0xFFD
        assert sp_out = x"FFD" and sp_plus1_out = x"FFE"
            report "FAIL T4b: After 1st POP SP=0xFFD, next POP addr=0xFFE" severity error;
        step(1); -- SP -> 0xFFE
        assert sp_out = x"FFE" and sp_plus1_out = x"FFF"
            report "FAIL T4c: After 2nd POP SP=0xFFE, next POP addr=0xFFF" severity error;
        step(1); -- SP -> 0xFFF
        assert sp_out = x"FFF" report "FAIL T4d: After 3rd POP SP should be back to 0xFFF" severity error;

        report "=== TEST 5: Reset Recovery from Arbitrary SP ===" severity note;
        stack_op <= STACK_PUSH;
        step(2); -- SP -> 0xFFD
        stack_op <= STACK_NONE;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        assert sp_out = x"FFF" report "FAIL T5: Reset must restore SP to 0xFFF" severity error;

        report "=== TEST 6: Boundary Protection (No 0xFFF/0x000 Wrap) ===" severity note;
        stack_op <= STACK_POP;
        step(1);
        assert sp_out = x"FFF"
            report "FAIL T6a: POP at 0xFFF must not wrap to 0x000" severity error;

        stack_op <= STACK_PUSH;
        step(4095);
        assert sp_out = x"000"
            report "FAIL T6b: PUSH sequence must reach 0x000" severity error;

        stack_op <= STACK_PUSH;
        step(1);
        assert sp_out = x"000"
            report "FAIL T6c: PUSH at 0x000 must be blocked" severity error;

        stack_op <= STACK_NONE;
        reset_in <= '1';
        step(1);
        reset_in <= '0';

        report "=== ALL SP UNIT TESTS PASSED SUCCESSFULLY! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
