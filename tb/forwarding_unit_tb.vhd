--------------------------------------------------------------------------------
-- Testbench: forwarding_unit_tb
-- Description: Verifies forwarding priority (E2 > M > WB > RF), mem_read
--              blocking, reg_write gating, AND integrates:
--              control_unit -> forwarding_unit -> 4:1 muxes -> alu -> ccr -> branch_unit.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity forwarding_unit_tb is
end entity forwarding_unit_tb;

architecture sim of forwarding_unit_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '0';

    -- Forwarding Unit signals
    signal e1_rsrc1     : std_logic_vector(2 downto 0) := "000";
    signal e1_rsrc2     : std_logic_vector(2 downto 0) := "000";
    signal e2_rdst      : std_logic_vector(2 downto 0) := "000";
    signal e2_reg_write : std_logic := '0';
    signal e2_mem_read  : std_logic := '0';
    signal m_rdst       : std_logic_vector(2 downto 0) := "000";
    signal m_reg_write  : std_logic := '0';
    signal m_mem_read   : std_logic := '0';
    signal wb_rdst      : std_logic_vector(2 downto 0) := "000";
    signal wb_reg_write : std_logic := '0';
    signal fwd_a_sel    : std_logic_vector(1 downto 0);
    signal fwd_b_sel    : std_logic_vector(1 downto 0);

    -- Simulated Register File & Stage Values
    signal rf_a         : std_logic_vector(31 downto 0) := x"00000001";
    signal rf_b         : std_logic_vector(31 downto 0) := x"00000002";
    signal e2_val       : std_logic_vector(31 downto 0) := x"00000010";
    signal m_val        : std_logic_vector(31 downto 0) := x"00000020";
    signal wb_val       : std_logic_vector(31 downto 0) := x"00000030";
    signal mux_a_out    : std_logic_vector(31 downto 0);
    signal mux_b_out    : std_logic_vector(31 downto 0);

    -- Integrated Control + ALU + CCR + Branch
    signal opcode       : std_logic_vector(5 downto 0) := OP_NOP;
    signal ctrl         : control_signals_t;
    signal is_2w, is_sw, stop_f, br_id : std_logic;
    signal alu_res      : std_logic_vector(31 downto 0);
    signal alu_flags    : std_logic_vector(2 downto 0);
    signal ccr_out      : std_logic_vector(2 downto 0);
    signal shadow_out   : std_logic_vector(2 downto 0);
    signal branch_taken : std_logic;
    signal flag_clr     : std_logic_vector(2 downto 0);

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

    u_fwd : entity work.forwarding_unit
        port map (
            e1_rsrc1     => e1_rsrc1,
            e1_rsrc2     => e1_rsrc2,
            e2_rdst      => e2_rdst,
            e2_reg_write => e2_reg_write,
            e2_mem_read  => e2_mem_read,
            m_rdst       => m_rdst,
            m_reg_write  => m_reg_write,
            m_mem_read   => m_mem_read,
            wb_rdst      => wb_rdst,
            wb_reg_write => wb_reg_write,
            fwd_a_sel    => fwd_a_sel,
            fwd_b_sel    => fwd_b_sel
        );

    -- 4:1 Operand Forwarding Muxes
    with fwd_a_sel select
        mux_a_out <= e2_val when "01",
                     m_val  when "10",
                     wb_val when "11",
                     rf_a   when others;

    with fwd_b_sel select
        mux_b_out <= e2_val when "01",
                     m_val  when "10",
                     wb_val when "11",
                     rf_b   when others;

    u_ctrl : entity work.control_unit
        port map (
            opcode            => opcode,
            swap_phase        => '0',
            ctrl              => ctrl,
            is_two_word       => is_2w,
            is_swap           => is_sw,
            decode_stop_fetch => stop_f,
            br_in_id          => br_id
        );

    u_alu : entity work.alu
        port map (
            op_a      => mux_a_out,
            op_b      => mux_b_out,
            alu_op    => ctrl.alu_op,
            result    => alu_res,
            alu_flags => alu_flags
        );

    u_ccr : entity work.ccr
        port map (
            clk        => clk,
            reset_in   => reset_in,
            alu_flags  => alu_flags,
            flag_ctl   => ctrl.flag_ctl,
            flag_clr   => flag_clr,
            save_flags => '0',
            rti_e2     => '0',
            ccr_out    => ccr_out,
            shadow_out => shadow_out
        );

    u_branch : entity work.branch_unit
        port map (
            is_branch    => ctrl.is_branch,
            branch_cond  => ctrl.branch_cond,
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
        report "=== TEST 1: Reset & No Hazard (Select RF = 00) ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';

        e1_rsrc1 <= "001"; -- R1
        e1_rsrc2 <= "010"; -- R2
        opcode   <= OP_ADD;
        wait for 1 ns;
        assert fwd_a_sel = "00" and fwd_b_sel = "00" and alu_res = x"00000003"
            report "FAIL T1: Expected RF (00) and 1+2=3" severity error;

        report "=== TEST 2: Priority Test (E2 > M > WB) ===" severity note;
        -- All 3 stages produce R1! Youngest (E2 = 01) must win for A; WB (11) for R2
        e2_rdst <= "001"; e2_reg_write <= '1'; e2_mem_read <= '0';
        m_rdst  <= "001"; m_reg_write  <= '1'; m_mem_read  <= '0';
        wb_rdst <= "010"; wb_reg_write <= '1';
        wait for 1 ns;
        assert fwd_a_sel = "01" and fwd_b_sel = "11" and alu_res = x"00000040" -- 0x10 + 0x30 = 0x40
            report "FAIL T2a: Expected E2(01) for A and WB(11) for B -> 0x40" severity error;

        -- Turn off E2 -> M (10) must win for A
        e2_reg_write <= '0';
        wait for 1 ns;
        assert fwd_a_sel = "10" and alu_res = x"00000050" -- 0x20 + 0x30 = 0x50
            report "FAIL T2b: Expected M(10) when E2 inactive -> 0x50" severity error;

        report "=== TEST 3: Load Blocking (mem_read = 1 in E2/M must NOT forward) ===" severity note;
        -- E2 is a Load to R1 (mem_read=1) -> must NOT forward E2, falls through to M (or WB/RF)
        e2_reg_write <= '1'; e2_mem_read <= '1';
        m_reg_write  <= '1'; m_mem_read  <= '1'; -- M is also a Load to R1
        wb_rdst <= "001"; wb_reg_write <= '1';   -- WB has R1 (load finished!)
        wait for 1 ns;
        assert fwd_a_sel = "11"
            report "FAIL T3: Must skip E2/M loads and forward from WB (11)" severity error;

        report "=== TEST 4: Live SUB Using Forwarded Operands -> Triggers JZ ===" severity note;
        -- Forwarded E2 (0x25) - Forwarded M (0x25) = 0 -> sets Z=1 -> JZ taken!
        e2_mem_read <= '0'; e2_rdst <= "001"; e2_val <= x"00000025";
        m_mem_read  <= '0'; m_rdst  <= "010"; m_val  <= x"00000025";
        wb_reg_write <= '0';
        opcode <= OP_SUB;
        step(1); -- CCR latches Z=1, C=1
        assert alu_res = x"00000000" and ccr_out = "101"
            report "FAIL T4a: Forwarded SUB should give 0 and CCR=101" severity error;

        opcode <= OP_JZ;
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "001"
            report "FAIL T4b: JZ should be taken after forwarded SUB=0" severity error;
        step(1);
        assert ccr_out = "100" report "FAIL T4c: Z should clear after JZ" severity error;

        report "=== ALL FORWARDING UNIT + INTEGRATED TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
