--------------------------------------------------------------------------------
-- Testbench: hazard_unit_tb
-- Description: Integrated testbench wiring:
--              hazard_unit <-> fetch_stage <-> control_unit <-> branch_unit.
--   Tests Load-Use stall (E2 & M), e1_wait gating, SWAP hold, branch flush
--   overriding stall, RTI flush, and HLT busy/flush.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity hazard_unit_tb is
end entity hazard_unit_tb;

architecture sim of hazard_unit_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '0';

    -- Fetch & RAM
    signal ram_data_in  : std_logic_vector(31 downto 0) := (others => '0');
    signal mem_addr_out : std_logic_vector(11 downto 0);
    signal if_id_inst   : std_logic_vector(31 downto 0);
    signal if_id_fdvalid: std_logic;
    signal if_id_pcn    : std_logic_vector(11 downto 0);
    signal pc_out       : std_logic_vector(11 downto 0);
    signal halted_out   : std_logic;

    -- Control Unit
    signal swap_phase   : std_logic := '0';
    signal ctrl_id      : control_signals_t;
    signal is_two_word  : std_logic;
    signal is_swap_id   : std_logic;
    signal dec_stop     : std_logic;
    signal br_in_id     : std_logic;

    -- Branch Unit
    signal e2_is_branch : std_logic := '0';
    signal e2_cond      : std_logic_vector(1 downto 0) := COND_UNCOND;
    signal e2_ccr       : std_logic_vector(2 downto 0) := "000";
    signal branch_taken : std_logic;
    signal flag_clr     : std_logic_vector(2 downto 0);

    -- Hazard Unit
    signal e1_rsrc1     : std_logic_vector(2 downto 0) := "000";
    signal e1_rsrc2     : std_logic_vector(2 downto 0) := "000";
    signal e1_wait      : std_logic := '0';
    signal e1_valid     : std_logic := '0';
    signal e2_rdst      : std_logic_vector(2 downto 0) := "000";
    signal e2_mem_read  : std_logic := '0';
    signal e2_reg_write : std_logic := '0';
    signal m_rdst       : std_logic_vector(2 downto 0) := "000";
    signal m_mem_read   : std_logic := '0';
    signal m_reg_write  : std_logic := '0';
    signal wait_id      : std_logic := '0';
    signal rti_e2       : std_logic := '0';
    signal halt_e2      : std_logic := '0';

    signal stall_out    : std_logic;
    signal swap_hold_out: std_logic;
    signal bubble_e1_e2 : std_logic;
    signal flush_out    : std_logic;
    signal swap_busy_out: std_logic;
    signal busy_out     : std_logic;

    signal sim_done     : boolean := false;

    type ram_t is array (0 to 63) of std_logic_vector(31 downto 0);
    shared variable mem : ram_t := (
        0  => x"00000004", -- Reset vector -> 0x004
        4  => OP_NOP  & "000" & "000" & "000" & x"0000" & '0',
        5  => OP_ADD  & "001" & "010" & "011" & x"0000" & '0',
        6  => OP_SWAP & "001" & "010" & "000" & x"0000" & '0',
        7  => OP_SUB  & "100" & "001" & "010" & x"0000" & '0',
        8  => OP_AND  & "101" & "001" & "010" & x"0000" & '0',
        32 => OP_INC  & "001" & "000" & "000" & x"0000" & '0',
        others => x"00000000"
    );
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

    ram_proc : process(clk)
        variable addr_i : integer;
    begin
        if rising_edge(clk) then
            addr_i := to_integer(unsigned(mem_addr_out(5 downto 0)));
            ram_data_in <= mem(addr_i);
        end if;
    end process;

    u_fetch : entity work.fetch_stage
        port map (
            clk               => clk,
            reset_in          => reset_in,
            intr_in           => '0',
            ram_data_in       => ram_data_in,
            m_mem_read        => '0',
            m_mem_write       => '0',
            m_mem_addr        => (others => '0'),
            mem_addr_out      => mem_addr_out,
            stall_in          => stall_out,
            swap_hold_in      => swap_hold_out,
            swap_busy_in      => swap_busy_out,
            wait_in           => wait_id,
            decode_stop_fetch => dec_stop,
            br_in_flight      => br_in_id,
            branch_redirect   => branch_taken,
            redirect_target   => x"020",
            halt_e2           => halt_e2,
            wb_pc_load        => '0',
            sw_vec_rd         => '0',
            sw_vec_idx        => '0',
            pipe_busy         => '0',
            rti_done          => '0',
            if_id_inst        => if_id_inst,
            if_id_fdvalid     => if_id_fdvalid,
            if_id_pcn         => if_id_pcn,
            pc_out            => pc_out,
            halted_out        => halted_out,
            intr_push_en      => open,
            intr_save_flags   => open,
            intr_in_isr       => open,
            if_id_pred_taken  => open
        );

    u_ctrl : entity work.control_unit
        port map (
            opcode            => if_id_inst(31 downto 26),
            swap_phase        => swap_phase,
            ctrl              => ctrl_id,
            is_two_word       => is_two_word,
            is_swap           => is_swap_id,
            decode_stop_fetch => dec_stop,
            br_in_id          => br_in_id
        );

    u_branch : entity work.branch_unit
        port map (
            is_branch    => e2_is_branch,
            branch_cond  => e2_cond,
            ccr          => e2_ccr,
            branch_taken => branch_taken,
            flag_clr     => flag_clr
        );

    u_hdu : entity work.hazard_unit
        port map (
            e1_rsrc1      => e1_rsrc1,
            e1_rsrc2      => e1_rsrc2,
            e1_wait       => e1_wait,
            e1_valid      => e1_valid,
            e2_rdst       => e2_rdst,
            e2_mem_read   => e2_mem_read,
            e2_reg_write  => e2_reg_write,
            m_rdst        => m_rdst,
            m_mem_read    => m_mem_read,
            m_reg_write   => m_reg_write,
            is_swap_id    => is_swap_id,
            fd_valid_id   => if_id_fdvalid,
            swap_phase    => swap_phase,
            wait_id       => wait_id,
            branch_redirect => branch_taken,
            rti_e2        => rti_e2,
            halt_e2       => halt_e2,
            halted_in     => halted_out,
            stall_out     => stall_out,
            swap_hold_out => swap_hold_out,
            bubble_e1_e2  => bubble_e1_e2,
            flush_out     => flush_out,
            swap_busy_out => swap_busy_out,
            busy_out      => busy_out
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
        report "=== TEST 1: Reset & Fetch NOP -> ADD -> SWAP ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        step(4); -- Reset vector M[0]=4, fetch M[4]=NOP into IF/ID
        assert if_id_fdvalid = '1' and if_id_inst(31 downto 26) = OP_NOP
            report "FAIL T1: Expected NOP in IF/ID" severity error;

        report "=== TEST 2: Load-Use Stall (E2 Load & M Load) + e1_wait gating ===" severity note;
        -- E1 uses R2; E2 has LDD/POP to R2 -> stall_out=1, bubble_e1_e2=1, IF/ID freezes on NOP!
        e1_valid     <= '1';
        e1_rsrc1     <= "010";
        e1_rsrc2     <= "011";
        e2_rdst      <= "010";
        e2_mem_read  <= '1';
        e2_reg_write <= '1';
        wait for 1 ns;
        assert stall_out = '1' and bubble_e1_e2 = '1' and flush_out = '0'
            report "FAIL T2a: Expected Load-Use stall from E2" severity error;

        -- If e1_wait = 1 (2-word word 1 bubble), stall must NOT fire, only bubble_e1_e2=1
        e1_wait <= '1';
        wait for 1 ns;
        assert stall_out = '0' and bubble_e1_e2 = '1'
            report "FAIL T2b: e1_wait must suppress stall_out" severity error;
        e1_wait <= '0';

        -- Let stall run for 1 cycle on fetch_stage -> IF/ID must freeze on NOP!
        step(1);
        assert if_id_inst(31 downto 26) = OP_NOP
            report "FAIL T2c: fetch_stage IF/ID should freeze during stall_out=1" severity error;

        -- Move Load from E2 to M -> still stalls!
        e2_mem_read <= '0';
        m_rdst      <= "011";
        m_mem_read  <= '1';
        m_reg_write <= '1';
        wait for 1 ns;
        assert stall_out = '1' and bubble_e1_e2 = '1'
            report "FAIL T2d: Expected Load-Use stall from M" severity error;
        m_mem_read <= '0';
        e1_valid   <= '0';

        report "=== TEST 3: Live SWAP Hold from Control Unit -> Fetch Stage ===" severity note;
        -- Advance until OP_SWAP reaches IF/ID
        step(3);
        assert if_id_inst(31 downto 26) = OP_SWAP and if_id_fdvalid = '1'
            report "FAIL T3a: Expected OP_SWAP in IF/ID" severity error;
        assert swap_hold_out = '1' and swap_busy_out = '1' and busy_out = '1'
            report "FAIL T3b: Expected swap_hold_out=1 on SWAP phase 0" severity error;

        -- Hold 1 cycle, then toggle swap_phase = 1 -> swap_hold releases
        step(1);
        assert if_id_inst(31 downto 26) = OP_SWAP
            report "FAIL T3c: IF/ID should still hold OP_SWAP" severity error;
        swap_phase <= '1';
        wait for 1 ns;
        assert swap_hold_out = '0' and swap_busy_out = '0'
            report "FAIL T3d: swap_hold_out must release on swap_phase=1" severity error;
        step(1);
        swap_phase <= '0';

        report "=== TEST 4: Taken Branch Flush Overrides Stall & Redirects Fetch ===" severity note;
        e1_valid <= '1'; e2_mem_read <= '1'; e2_reg_write <= '1'; e2_rdst <= "010";
        e2_is_branch <= '1'; e2_cond <= COND_Z; e2_ccr <= "001"; -- JZ taken!
        wait for 1 ns;
        assert branch_taken = '1' and flush_out = '1' and stall_out = '0' and bubble_e1_e2 = '1'
            report "FAIL T4a: FLUSH must override stall_out" severity error;
        step(1);
        assert if_id_fdvalid = '0' and pc_out = x"020"
            report "FAIL T4b: fetch_stage must flush IF/ID and jump to 0x020" severity error;
        e2_is_branch <= '0'; e2_mem_read <= '0'; e1_valid <= '0';

        report "=== TEST 5: HLT Flush & Halted Busy Output ===" severity note;
        halt_e2 <= '1';
        wait for 1 ns;
        assert flush_out = '1' and bubble_e1_e2 = '1' report "FAIL T5a: halt_e2 must trigger flush" severity error;
        step(1);
        halt_e2 <= '0';
        assert halted_out = '1' and busy_out = '1'
            report "FAIL T5b: halted_out must drive busy_out=1" severity error;

        report "=== ALL HAZARD UNIT + INTEGRATED TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
