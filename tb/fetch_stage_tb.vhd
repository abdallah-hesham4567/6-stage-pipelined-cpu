--------------------------------------------------------------------------------
-- Testbench: fetch_stage_tb
-- Description: Self-checking testbench for fetch_stage + interrupt_fsm with
--              a synchronous 1-cycle latency M10K-style RAM model.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity fetch_stage_tb is
end entity fetch_stage_tb;

architecture sim of fetch_stage_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk               : std_logic := '0';
    signal reset_in          : std_logic := '0';
    signal intr_in           : std_logic := '0';

    signal ram_data_in       : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal m_mem_read        : std_logic := '0';
    signal m_mem_write       : std_logic := '0';
    signal m_mem_addr        : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal mem_addr_out      : std_logic_vector(ADDR_WIDTH - 1 downto 0);

    signal stall_in          : std_logic := '0';
    signal swap_hold_in      : std_logic := '0';
    signal swap_busy_in      : std_logic := '0';
    signal wait_in           : std_logic := '0';
    signal decode_stop_fetch : std_logic := '0';
    signal br_in_flight      : std_logic := '0';
    signal branch_taken      : std_logic := '0';
    signal branch_target     : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal halt_e2           : std_logic := '0';
    signal wb_pc_load        : std_logic := '0';
    signal sw_vec_rd         : std_logic := '0';
    signal sw_vec_idx        : std_logic := '0';
    signal pipe_busy         : std_logic := '0';
    signal rti_done          : std_logic := '0';

    signal if_id_inst        : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal if_id_fdvalid     : std_logic;
    signal if_id_pcn         : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal pc_out            : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal halted_out        : std_logic;
    signal intr_push_en      : std_logic;
    signal intr_save_flags   : std_logic;
    signal intr_in_isr       : std_logic;

    signal sim_done          : boolean := false;

    -- Small 256-word behavioral synchronous RAM slice representing 4096-word M10K
    type ram_t is array (0 to 255) of std_logic_vector(DATA_WIDTH - 1 downto 0);
    shared variable mem : ram_t := (
        0   => x"00000010", -- Reset Vector -> 0x010
        1   => x"00000050", -- HW INTR Vector -> 0x050
        2   => x"00000060", -- SW INT 0 Vector -> 0x060
        3   => x"00000070", -- SW INT 1 Vector -> 0x070
        -- Program starting at 0x010
        16  => x"00000010", -- M[0x10] -> tag 0x10 (1-word)
        17  => x"00000011", -- M[0x11]
        18  => x"00000012", -- M[0x12]
        19  => x"00000013", -- M[0x13]
        20  => x"00000014", -- M[0x14]
        21  => x"00000015", -- M[0x15]
        22  => x"00000016", -- M[0x16]
        23  => x"00000017", -- M[0x17]
        24  => x"00000018", -- M[0x18]
        -- Branch target at 0x030
        48  => x"00000030", -- M[0x30]
        49  => x"00000031", -- M[0x31]
        50  => x"00000032", -- M[0x32]
        -- Return target at 0x040
        64  => x"00000040", -- M[0x40]
        65  => x"00000041", -- M[0x41]
        66  => x"00000042", -- M[0x42]
        67  => x"00000043", -- M[0x43]
        68  => x"00000044", -- M[0x44]
        -- ISR at 0x050
        80  => x"00000050", -- M[0x50]
        81  => x"00000051", -- M[0x51]
        -- Data locations for M-stage tests
        128 => x"CAFEBABE", -- M[0x80] Data read
        129 => x"00000040", -- M[0x81] Return PC on stack for RET
        others => x"00000000"
    );
begin
    -- Clock generator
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

    -- Synchronous 1-cycle M10K-style RAM
    ram_proc : process(clk)
        variable addr_i : integer;
    begin
        if rising_edge(clk) then
            addr_i := to_integer(unsigned(mem_addr_out(7 downto 0)));
            ram_data_in <= mem(addr_i);
        end if;
    end process;

    -- DUT instantiation
    dut : entity work.fetch_stage
        port map (
            clk               => clk,
            reset_in          => reset_in,
            intr_in           => intr_in,
            ram_data_in       => ram_data_in,
            m_mem_read        => m_mem_read,
            m_mem_write       => m_mem_write,
            m_mem_addr        => m_mem_addr,
            mem_addr_out      => mem_addr_out,
            stall_in          => stall_in,
            swap_hold_in      => swap_hold_in,
            swap_busy_in      => swap_busy_in,
            wait_in           => wait_in,
            decode_stop_fetch => decode_stop_fetch,
            br_in_flight      => br_in_flight,
            branch_redirect   => branch_taken,
            redirect_target   => branch_target,
            if_id_pred_taken  => open,
            halt_e2           => halt_e2,
            wb_pc_load        => wb_pc_load,
            sw_vec_rd         => sw_vec_rd,
            sw_vec_idx        => sw_vec_idx,
            pipe_busy         => pipe_busy,
            rti_done          => rti_done,
            if_id_inst        => if_id_inst,
            if_id_fdvalid     => if_id_fdvalid,
            if_id_pcn         => if_id_pcn,
            pc_out            => pc_out,
            halted_out        => halted_out,
            intr_push_en      => intr_push_en,
            intr_save_flags   => intr_save_flags,
            intr_in_isr       => intr_in_isr
        );

    -- Stimulus & Self-Checking Process
    stim_proc : process
        procedure step(cycles : integer := 1) is
        begin
            for i in 1 to cycles loop
                wait until rising_edge(clk);
                wait for 1 ns;
            end loop;
        end procedure;
    begin
        report "=== TEST 1: 1-Cycle RESET.IN Pulse -> PC <= M[0] (0x010) ===" severity note;
        reset_in <= '1';
        step(1); -- Only 1 rising clock edge with RESET.IN = 1!
        reset_in <= '0';
        step(1); -- ST_RST_RD -> ST_RST_LD (RAM has M[0] = 0x10)
        assert if_id_fdvalid = '0' report "FAIL T1: FDvalid must be 0 during reset load" severity error;
        step(1); -- ST_RST_LD -> ST_IDLE (PC <= 0x010)
        assert pc_out = x"010" report "FAIL T1: PC did not load M[0]=0x010" severity error;

        step(1); -- Fetch puts 0x010 on MemAddr, PC <= 0x011
        step(1); -- RAM_out = M[0x010], next edge latches IF/ID
        assert if_id_fdvalid = '1' report "FAIL T1: First instruction should be valid" severity error;
        assert if_id_inst = x"00000010" report "FAIL T1: Expected M[0x010]=0x10 in IF/ID" severity error;
        assert if_id_pcn = x"011" report "FAIL T1: Expected IF_ID_PCn = 0x011" severity error;

        step(1);
        assert if_id_inst = x"00000011" and if_id_pcn = x"012" and if_id_fdvalid = '1'
            report "FAIL T1: Expected M[0x011]=0x11 and PCn=0x012" severity error;

        report "=== TEST 2: Structural Hazard (M-stage MemRead) ===" severity note;
        -- Right now IF/ID has 0x11, RAM_out has 0x12, PC = 0x013.
        -- Assert m_mem_read for 1 cycle before next rising edge:
        m_mem_read <= '1';
        m_mem_addr <= x"080";
        wait for 1 ns;
        assert mem_addr_out = x"080" report "FAIL T2: M-stage did not win RAM Addr Mux" severity error;
        step(1);
        -- Now IF/ID latched 0x12; PC held at 0x013; RAM latched 0x080 (CAFEBABE next)
        assert if_id_inst = x"00000012" and if_id_fdvalid = '1'
            report "FAIL T2: Expected 0x12 in IF/ID while M-stage reads" severity error;
        assert pc_out = x"013" report "FAIL T2: PC should hold at 0x013 during M-stage read" severity error;
        m_mem_read <= '0';
        step(1);
        -- RAM_out was data (CAFEBABE), so IF/ID must have fdvalid = '0' now, while Fetch read 0x013
        assert if_id_fdvalid = '0' report "FAIL T2: FDvalid must be 0 on M-stage bubble cycle" severity error;
        step(1);
        -- Next cycle: 0x013 arrives cleanly!
        assert if_id_inst = x"00000013" and if_id_fdvalid = '1' and if_id_pcn = x"014"
            report "FAIL T2: Expected M[0x013] after structural hazard" severity error;

        report "=== TEST 3: 2-Cycle Load-Use Stall (1-shot PC-1 replay) ===" severity note;
        -- Currently IF/ID = 0x13, RAM_out = 0x14, PC = 0x015
        stall_in <= '1';
        step(1); -- Cycle 1 of stall: IF/ID holds 0x13, PC replays 0x15 -> 0x14 (1-shot!)
        assert if_id_inst = x"00000013" and if_id_fdvalid = '1'
            report "FAIL T3: IF/ID must freeze on stall cycle 1" severity error;
        assert pc_out = x"014" report "FAIL T3: PC should replay once to 0x014" severity error;
        -- Cycle 2 of stall + M-stage reading data simultaneously!
        m_mem_read <= '1';
        m_mem_addr <= x"080";
        step(1);
        assert if_id_inst = x"00000013" and if_id_fdvalid = '1'
            report "FAIL T3: IF/ID must stay frozen on stall cycle 2" severity error;
        assert pc_out = x"014" report "FAIL T3: PC must NOT double-decrement on stall cycle 2" severity error;
        m_mem_read <= '0';
        stall_in   <= '0';
        step(1); -- 0x13 advances to E1; Fetch puts 0x14 on MemAddr; IF/ID gets 1 bubble from M-stage/replay
        step(1); -- 0x14 arrives in IF/ID!
        assert if_id_inst = x"00000014" and if_id_fdvalid = '1' and if_id_pcn = x"015"
            report "FAIL T3: Expected M[0x014] cleanly after 2-cycle stall" severity error;

        report "=== TEST 4: swap_hold (1-cycle hold) ===" severity note;
        -- Currently IF/ID = 0x14, RAM_out = 0x15, PC = 0x016
        swap_hold_in <= '1';
        swap_busy_in <= '1';
        step(1);
        assert if_id_inst = x"00000014" and pc_out = x"015"
            report "FAIL T4: SWAP hold should keep 0x14 and replay PC to 0x015" severity error;
        swap_hold_in <= '0';
        swap_busy_in <= '0';
        step(1); -- Fetch reads 0x015
        step(1); -- 0x15 arrives in IF/ID
        assert if_id_inst = x"00000015" and if_id_fdvalid = '1'
            report "FAIL T4: Expected M[0x015] after swap_hold" severity error;

        report "=== TEST 5: Taken Branch Flush -> PC <= 0x030 ===" severity note;
        branch_taken  <= '1';
        branch_target <= x"030";
        step(1);
        assert if_id_fdvalid = '0' report "FAIL T5: IF/ID must flush on branch_taken" severity error;
        assert pc_out = x"030" report "FAIL T5: PC must load branch_target 0x030" severity error;
        branch_taken  <= '0';
        step(1); -- MemAddr = 0x030, PC <= 0x031
        step(1); -- RAM_out = M[0x030] -> next edge
        assert if_id_inst = x"00000030" and if_id_fdvalid = '1' and if_id_pcn = x"031"
            report "FAIL T5: Expected M[0x030] after branch" severity error;

        report "=== TEST 6: StopFetch (RET) + wb_pc_load (0x040) ===" severity note;
        decode_stop_fetch <= '1';
        step(1); -- RET advances to E1, sw_stop_fetch_reg latches, IF/ID flushed
        decode_stop_fetch <= '0';
        assert if_id_fdvalid = '0' report "FAIL T6: Younger inst after RET must be squashed" severity error;
        step(2); -- RET travels through E2, M
        assert if_id_fdvalid = '0' report "FAIL T6: Fetch must stay stopped while RET in flight" severity error;
        -- In M-stage, RET read stack M[0x81] = 0x040; simulate ram_data_in = 0x040 during WB:
        m_mem_read <= '1';
        m_mem_addr <= x"081";
        step(1);
        m_mem_read <= '0';
        -- Now RAM_out = 0x00000040, WB asserts wb_pc_load = '1'
        wb_pc_load <= '1';
        step(1);
        wb_pc_load <= '0';
        assert pc_out = x"040" report "FAIL T6: PC should load 0x040 from RET" severity error;
        step(2);
        assert if_id_inst = x"00000040" and if_id_fdvalid = '1'
            report "FAIL T6: Expected M[0x040] after RET" severity error;

        report "=== TEST 7: Hardware INTR.IN (Blocked then Accepted -> DRAIN -> PUSH -> M[1]) ===" severity note;
        -- Let M[0x041] also enter pipeline; currently IF/ID=0x40, RAM_out=0x41, PC=0x042
        br_in_flight <= '1';
        intr_in      <= '1';
        step(1);
        intr_in      <= '0'; -- 1-cycle interrupt pulse!
        step(2); -- sync1 -> sync2 -> edge -> pending_reg = 1, still blocked by br_in_flight!
        assert intr_in_isr = '0' report "FAIL T7: Interrupt must stay blocked while br_in_flight=1" severity error;

        -- Release branch block while pipe_busy = 1 (older instructions draining in E1..MEM)
        -- After 3 cycles above (step(1)+step(2)), IF/ID holds 0x43, RAM_out holds 0x44, PC = 0x045
        br_in_flight <= '0';
        pipe_busy    <= '1';
        wait for 1 ns;
        step(1); -- Accept freezes new reads and allows the pending RAM word to drain.
        assert intr_in_isr = '1' report "FAIL T7: in_isr should be set on accept" severity error;
        assert if_id_fdvalid = '1' and if_id_inst = x"00000044"
            report "FAIL T7: Already fetched instruction must drain" severity error;
        assert pc_out = x"045" report "FAIL T7: PC should point to the first unfetched word" severity error;

        step(1); -- Still draining while pipe_busy = 1
        assert if_id_fdvalid = '0' report "FAIL T7: No new fetch while draining" severity error;
        assert intr_push_en = '0' report "FAIL T7: Should stay in DRAIN while pipe_busy=1" severity error;

        pipe_busy <= '0';
        step(1); -- DRAIN -> ST_PUSH
        wait for 1 ns;
        assert intr_push_en = '1' and intr_save_flags = '1'
            report "FAIL T7: Expected push_en & save_flags in ST_PUSH" severity error;

        step(1); -- ST_PUSH -> ST_VEC_RD (MemAddr = 0x001)
        wait for 1 ns;
        assert mem_addr_out = x"001" report "FAIL T7: Expected MemAddr = 0x001 in ST_VEC_RD" severity error;

        step(1); -- ST_VEC_RD -> ST_VEC_LD (RAM_out = M[1] = 0x050)
        step(1); -- ST_VEC_LD -> ST_IDLE (PC <= 0x050)
        assert pc_out = x"050" report "FAIL T7: Expected PC <= M[1] = 0x050" severity error;

        step(2); -- Fetch ISR instruction at 0x050
        assert if_id_inst = x"00000050" and if_id_fdvalid = '1'
            report "FAIL T7: Expected ISR M[0x050]" severity error;

        -- Complete ISR with rti_done
        rti_done <= '1';
        step(1);
        rti_done <= '0';
        assert intr_in_isr = '0' report "FAIL T7: in_isr should clear on rti_done" severity error;

        report "=== TEST 8: HLT + Ignored Interrupt + 1-Cycle Reset Recovery ===" severity note;
        halt_e2 <= '1';
        step(1);
        halt_e2 <= '0';
        assert halted_out = '1' report "FAIL T8: halted_out must be 1" severity error;
        intr_in <= '1';
        step(1);
        intr_in <= '0';
        step(3);
        assert halted_out = '1' and intr_in_isr = '0'
            report "FAIL T8: Interrupt must be ignored during HLT" severity error;

        -- 1-cycle reset recovers from HLT
        reset_in <= '1';
        step(1);
        reset_in <= '0';
        step(2);
        assert halted_out = '0' and pc_out = x"010"
            report "FAIL T8: 1-cycle reset must recover PC=0x010 and clear halt" severity error;

        report "=== TEST 9: Branch Taken + Pending Interrupt Corner Case (Saved PC = Target) ===" severity note;
        -- Start fetching from 0x010, trigger intr_in while br_in_flight=1, then resolve branch_taken=1 -> 0x030
        br_in_flight <= '1';
        intr_in      <= '1';
        step(1);
        intr_in      <= '0';
        step(2); -- pending_reg = 1, still blocked by br_in_flight
        branch_taken  <= '1';
        branch_target <= x"030";
        br_in_flight  <= '0';
        step(1); -- Branch taken! PC <= 0x030, IF/ID flushed, FDvalid_ram <= 0
        branch_taken  <= '0';
        wait for 1 ns;
        assert pc_out = x"030" report "FAIL T9: PC should be branch_target 0x030" severity error;
        step(1); -- Now intr_accept fires with (if_id_fdvalid=0, fdvalid_ram=0) -> 0 rewind! PC stays 0x030!
        assert intr_in_isr = '1' report "FAIL T9: Interrupt should be accepted right after branch resolves" severity error;
        assert pc_out = x"030" report "FAIL T9: Saved return PC MUST stay branch_target 0x030 (no rewind)" severity error;
        step(4); -- DRAIN -> PUSH -> VEC_RD -> VEC_LD (M[1] = 0x050)
        assert pc_out = x"050" report "FAIL T9: Expected PC <= M[1] = 0x050" severity error;
        rti_done <= '1';
        step(1);
        rti_done <= '0';

        report "=== ALL FETCH & PC TESTS PASSED SUCCESSFULLY! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
