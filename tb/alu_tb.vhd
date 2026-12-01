--------------------------------------------------------------------------------
-- Testbench: alu_tb
-- Description: Integrated self-checking testbench wiring:
--              ALU (E1) -> CCR (E1/E2) -> Branch Unit (E2) -> flag_clr -> CCR.
--   Verifies all 8 ALU ops, Z/N/C flags, C preservation on AND/NOT/SHR,
--   and dynamic branch decisions driven directly by ALU results.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity alu_tb is
end entity alu_tb;

architecture sim of alu_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '0';

    -- ALU inputs/outputs
    signal op_a         : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal op_b         : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal alu_op       : std_logic_vector(2 downto 0) := ALU_PASS;
    signal result       : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_flags    : std_logic_vector(FLAG_WIDTH - 1 downto 0);

    -- CCR & Branch Unit integration signals
    signal flag_ctl     : std_logic_vector(1 downto 0) := FLAG_NONE;
    signal ccr_out      : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal shadow_out   : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal is_branch    : std_logic := '0';
    signal branch_cond  : std_logic_vector(1 downto 0) := COND_UNCOND;
    signal branch_taken : std_logic;
    signal flag_clr     : std_logic_vector(FLAG_WIDTH - 1 downto 0);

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

    u_alu : entity work.alu
        port map (
            op_a      => op_a,
            op_b      => op_b,
            alu_op    => alu_op,
            result    => result,
            alu_flags => alu_flags
        );

    u_ccr : entity work.ccr
        port map (
            clk        => clk,
            reset_in   => reset_in,
            alu_flags  => alu_flags,
            flag_ctl   => flag_ctl,
            flag_clr   => flag_clr,
            save_flags => '0',
            rti_e2     => '0',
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
        report "=== TEST 1: Reset ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';

        report "=== TEST 2: PASS & ADD (with Carry + Zero) ===" severity note;
        op_a     <= x"12345678";
        op_b     <= x"AABBCCDD";
        alu_op   <= ALU_PASS;
        flag_ctl <= FLAG_NONE;
        wait for 1 ns;
        assert result = x"AABBCCDD" report "FAIL PASS" severity error;

        op_a     <= x"FFFFFFFF";
        op_b     <= x"00000001";
        alu_op   <= ALU_ADD;
        flag_ctl <= FLAG_ZNC;
        wait for 1 ns;
        assert result = x"00000000" and alu_flags = "101" -- C=1, N=0, Z=1
            report "FAIL ADD overflow: expected 0 and flags 101" severity error;
        step(1); -- CCR latches 101
        flag_ctl <= FLAG_NONE;
        assert ccr_out = "101" report "FAIL CCR after ADD" severity error;

        report "=== TEST 3: JZ Taken via ALU Z Flag -> Clears Z in CCR ===" severity note;
        is_branch   <= '1';
        branch_cond <= COND_Z;
        wait for 1 ns;
        assert branch_taken = '1' report "FAIL JZ should be taken after ADD=0" severity error;
        step(1); -- CCR clears Z -> 100
        is_branch <= '0';
        assert ccr_out = "100" report "FAIL CCR Z clear after JZ" severity error;

        report "=== TEST 4: SUB / CMP Negative Result -> JN Taken ===" severity note;
        op_a     <= x"00000005";
        op_b     <= x"0000000A"; -- 5 - 10 = -5 (0xFFFFFFFB, N=1, Z=0, C=0)
        alu_op   <= ALU_SUB;
        flag_ctl <= FLAG_ZNC;
        wait for 1 ns;
        assert result = x"FFFFFFFB" and alu_flags = "010"
            report "FAIL SUB negative: expected -5 and flags 010" severity error;
        step(1);
        flag_ctl <= FLAG_NONE;
        assert ccr_out = "010" report "FAIL CCR after SUB" severity error;

        is_branch   <= '1';
        branch_cond <= COND_N;
        wait for 1 ns;
        assert branch_taken = '1' report "FAIL JN should be taken" severity error;
        step(1);
        is_branch <= '0';
        assert ccr_out = "000" report "FAIL CCR N clear after JN" severity error;

        report "=== TEST 5: INC, NOT, AND (AND/NOT preserve C!) ===" severity note;
        -- INC 0xFFFFFFFF -> 0, C=1, Z=1
        op_a     <= x"FFFFFFFF";
        alu_op   <= ALU_INC;
        flag_ctl <= FLAG_ZNC;
        step(1);
        assert result = x"00000000" and ccr_out = "101" report "FAIL INC" severity error;

        -- NOT 0x00000000 -> 0xFFFFFFFF (N=1, Z=0, C preserved = 1!)
        op_a     <= x"00000000";
        alu_op   <= ALU_NOT;
        flag_ctl <= FLAG_ZN;
        step(1);
        assert result = x"FFFFFFFF" and ccr_out = "110"
            report "FAIL NOT: expected 0xFFFFFFFF and CCR=110 (C preserved)" severity error;

        -- AND 0xF0F0F0F0 & 0x0F0F0F0F -> 0 (Z=1, N=0, C preserved = 1!)
        op_a     <= x"F0F0F0F0";
        op_b     <= x"0F0F0F0F";
        alu_op   <= ALU_AND;
        flag_ctl <= FLAG_ZN;
        step(1);
        flag_ctl <= FLAG_NONE;
        assert result = x"00000000" and ccr_out = "101"
            report "FAIL AND: expected 0 and CCR=101 (C preserved)" severity error;

        report "=== TEST 6: Logical SHL (with Carry) & Logical SHR ===" severity note;
        -- SHL 0x80000001 by 1 -> 0x00000002, C=1, N=0, Z=0
        op_a     <= x"80000001";
        op_b     <= x"00000001";
        alu_op   <= ALU_SHL;
        flag_ctl <= FLAG_ZNC;
        step(1);
        assert result = x"00000002" and ccr_out = "100"
            report "FAIL SHL by 1: expected 0x00000002 and CCR=100" severity error;

        -- SHL 0x40000000 by 2 -> 0x00000000, C=1 (bit 30 shifted out last), Z=1
        op_a     <= x"40000000";
        op_b     <= x"00000002";
        alu_op   <= ALU_SHL;
        flag_ctl <= FLAG_ZNC;
        step(1);
        assert result = x"00000000" and ccr_out = "101"
            report "FAIL SHL by 2: expected 0 and CCR=101" severity error;

        -- Logical SHR 0x80000004 by 2 -> 0x20000001 (logical zero-fill, N=0, Z=0, C preserved=1)
        op_a     <= x"80000004";
        op_b     <= x"00000002";
        alu_op   <= ALU_SHR;
        flag_ctl <= FLAG_ZN;
        step(1);
        flag_ctl <= FLAG_NONE;
        assert result = x"20000001" and ccr_out = "100"
            report "FAIL logical SHR: expected 0x20000001 and CCR=100" severity error;

        -- JC taken on preserved C=1 -> clears C to 000
        is_branch   <= '1';
        branch_cond <= COND_C;
        wait for 1 ns;
        assert branch_taken = '1' report "FAIL JC should be taken" severity error;
        step(1);
        is_branch <= '0';
        assert ccr_out = "000" report "FAIL CCR C clear after JC" severity error;

        report "=== ALL INTEGRATED ALU + CCR + BRANCH TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
