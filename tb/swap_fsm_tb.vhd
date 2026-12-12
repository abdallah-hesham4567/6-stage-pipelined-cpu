--------------------------------------------------------------------------------
-- Testbench: swap_fsm_tb
-- Description: Integrated Front-End testbench wiring:
--              fetch_stage <-> control_unit <-> swap_fsm <-> hazard_unit.
--   Verifies hardware 2-micro-op SWAP sequencing, swap_hold/swap_busy,
--   stall_in holding swap_phase, and flush_in resetting swap_phase to '0'.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity swap_fsm_tb is
end entity swap_fsm_tb;

architecture sim of swap_fsm_tb is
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

    -- Control + SWAP FSM + Hazard
    signal swap_phase   : std_logic;
    signal ctrl_id      : control_signals_t;
    signal is_two_word  : std_logic;
    signal is_swap_id   : std_logic;
    signal dec_stop     : std_logic;
    signal br_in_id     : std_logic;

    signal e1_rsrc1     : std_logic_vector(2 downto 0) := "000";
    signal e1_rsrc2     : std_logic_vector(2 downto 0) := "000";
    signal e1_valid     : std_logic := '0';
    signal e2_rdst      : std_logic_vector(2 downto 0) := "000";
    signal e2_mem_read  : std_logic := '0';
    signal e2_reg_write : std_logic := '0';
    signal branch_taken : std_logic := '0';

    signal stall_out    : std_logic;
    signal swap_hold_out: std_logic;
    signal bubble_e1_e2 : std_logic;
    signal flush_out    : std_logic;
    signal swap_busy_out: std_logic;
    signal busy_out     : std_logic;

    signal sim_done     : boolean := false;

    type ram_t is array (0 to 31) of std_logic_vector(31 downto 0);
    shared variable mem : ram_t := (
        0  => x"00000002", -- Reset -> 0x002
        2  => OP_NOP  & "000" & "000" & "000" & x"0000" & '0',
        3  => OP_SWAP & "001" & "010" & "000" & x"0000" & '0', -- SWAP R1, R2
        4  => OP_ADD  & "011" & "001" & "010" & x"0000" & '0', -- ADD after SWAP
        5  => OP_SWAP & "100" & "101" & "000" & x"0000" & '0', -- 2nd SWAP (for stall/flush tests)
        6  => OP_SUB  & "110" & "100" & "101" & x"0000" & '0',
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
            addr_i := to_integer(unsigned(mem_addr_out(4 downto 0)));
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
            wait_in           => '0',
            decode_stop_fetch => dec_stop,
            br_in_flight      => br_in_id,
            branch_redirect   => branch_taken,
            redirect_target   => x"002",
            halt_e2           => '0',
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

    u_swap : entity work.swap_fsm
        port map (
            clk            => clk,
            reset_in       => reset_in,
            is_swap        => is_swap_id,
            fd_valid       => if_id_fdvalid,
            stall_in       => stall_out,
            flush_in       => flush_out,
            swap_phase_out => swap_phase
        );

    u_hdu : entity work.hazard_unit
        port map (
            e1_rsrc1      => e1_rsrc1,
            e1_rsrc2      => e1_rsrc2,
            e1_wait       => '0',
            e1_valid      => e1_valid,
            e2_rdst       => e2_rdst,
            e2_mem_read   => e2_mem_read,
            e2_reg_write  => e2_reg_write,
            m_rdst        => "000",
            m_mem_read    => '0',
            m_reg_write   => '0',
            is_swap_id    => is_swap_id,
            fd_valid_id   => if_id_fdvalid,
            swap_phase    => swap_phase,
            wait_id       => '0',
            branch_redirect => branch_taken,
            rti_e2        => '0',
            halt_e2       => '0',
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
        report "=== TEST 1: Reset & Normal NOP -> SWAP (2 micro-ops) -> ADD ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        step(4); -- NOP in IF/ID
        assert if_id_inst(31 downto 26) = OP_NOP and swap_phase = '0'
            report "FAIL T1a: Expected NOP with swap_phase=0" severity error;

        step(1); -- SWAP arrives in IF/ID (Phase 0!)
        assert if_id_inst(31 downto 26) = OP_SWAP and swap_phase = '0'
            report "FAIL T1b: Expected SWAP phase 0" severity error;
        assert ctrl_id.t_write = '1' and ctrl_id.b_sel = BSEL_R2 and swap_hold_out = '1' and swap_busy_out = '1'
            report "FAIL T1c: Phase 0 must assert t_write, BSEL_R2, swap_hold, swap_busy" severity error;

        step(1); -- SWAP stays in IF/ID, swap_phase toggles 0 -> 1!
        assert if_id_inst(31 downto 26) = OP_SWAP and swap_phase = '1'
            report "FAIL T1d: Expected SWAP phase 1 in IF/ID" severity error;
        assert ctrl_id.t_write = '0' and ctrl_id.b_sel = BSEL_TEMP and swap_hold_out = '0' and swap_busy_out = '0'
            report "FAIL T1e: Phase 1 must assert BSEL_TEMP and release swap_hold" severity error;

        step(2); -- Fetch bubble clears, then ADD arrives in IF/ID with swap_phase = 0!
        assert if_id_inst(31 downto 26) = OP_ADD and swap_phase = '0'
            report "FAIL T1f: Expected ADD after SWAP with swap_phase=0" severity error;

        report "=== TEST 2: Load-Use Stall Holds swap_phase, Then Completes ===" severity note;
        step(1); -- 2nd SWAP arrives in IF/ID (phase 0)
        assert if_id_inst(31 downto 26) = OP_SWAP and swap_phase = '0'
            report "FAIL T2a: Expected 2nd SWAP phase 0" severity error;

        -- Assert Load-Use stall while SWAP is at phase 0 -> swap_phase must stay '0'!
        e1_valid <= '1'; e1_rsrc1 <= "001"; e2_rdst <= "001"; e2_mem_read <= '1'; e2_reg_write <= '1';
        wait for 1 ns;
        assert stall_out = '1' report "FAIL T2b: Expected stall_out=1" severity error;
        step(1);
        assert swap_phase = '0' report "FAIL T2c: swap_phase must hold at 0 during stall" severity error;

        -- Release stall -> SWAP advances phase 0 -> 1!
        e1_valid <= '0'; e2_mem_read <= '0';
        step(1);
        assert swap_phase = '1' report "FAIL T2d: swap_phase should advance to 1 after stall" severity error;

        report "=== TEST 3: FLUSH Resets swap_phase to 0 ===" severity note;
        -- Right now SWAP is in phase 1 (or test flush from phase 0): assert branch_taken=1
        branch_taken <= '1';
        wait for 1 ns;
        assert flush_out = '1' report "FAIL T3a: Expected flush_out=1" severity error;
        step(1);
        branch_taken <= '0';
        assert swap_phase = '0' and if_id_fdvalid = '0'
            report "FAIL T3b: flush_in must reset swap_phase to 0 and flush IF/ID" severity error;

        report "=== ALL SWAP FSM + FRONT-END TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
