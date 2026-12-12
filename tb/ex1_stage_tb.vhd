--------------------------------------------------------------------------------
-- Testbench: ex1_stage_tb
-- Description: Self-checking testbench for Execute-1 (EX1) Stage.
--   Verifies ALU operations, 16-to-32 sign extension, B-input muxes
--   (R2 / Imm / IN.PORT / Temp T), forwarding priority (E2 > M > WB > RF)
--   with load blocking, CCR updates & E2 feedback (flag_clr / INT / RTI),
--   OUT.PORT latching, 2-step SWAP via Temp T, and kill/invalid gating.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity ex1_stage_tb is
end entity ex1_stage_tb;

architecture sim of ex1_stage_tb is
    constant CLK_PERIOD : time := 20 ns;

    constant E1_E2_NOP : e1_e2_t := (
        reg_write   => '0',
        mem_read    => '0',
        mem_write   => '0',
        wb_sel      => '0',
        SelPcn      => '0',
        stack_op    => STACK_NONE,
        is_branch   => '0',
        branch_cond => COND_UNCOND,
        int_ctl     => INT_NONE,
        halt        => '0'
    );

    signal clk            : std_logic := '0';
    signal reset_in       : std_logic := '0';
    signal valid_in       : std_logic := '1';
    signal kill_in        : std_logic := '0';

    signal control_in     : id_e1_t := NOP_CTRL;
    signal rdst_in        : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal rsrc1_addr     : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal rsrc2_addr     : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal rsrc1_in       : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal rsrc2_in       : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal imm_in         : std_logic_vector(IMM_WIDTH - 1 downto 0) := (others => '0');
    signal pcn_in         : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');

    signal in_port        : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal out_port       : std_logic_vector(DATA_WIDTH - 1 downto 0);

    signal e2_rdst        : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal e2_reg_write   : std_logic := '0';
    signal e2_mem_read    : std_logic := '0';
    signal e2_result      : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');

    signal m_rdst         : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal m_reg_write    : std_logic := '0';
    signal m_mem_read     : std_logic := '0';
    signal m_result       : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');

    signal wb_rdst        : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal wb_reg_write   : std_logic := '0';
    signal wb_data        : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');

    signal flag_clr_in    : std_logic_vector(FLAG_WIDTH - 1 downto 0) := (others => '0');
    signal save_flags_in  : std_logic := '0';
    signal rti_e2_in      : std_logic := '0';

    signal control_out    : e1_e2_t;
    signal rdst_out       : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal rsrc1_out      : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal rsrc2_out      : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_result_out : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal imm_out        : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal pcn_out        : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal ccr_out        : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal shadow_ccr_out : std_logic_vector(FLAG_WIDTH - 1 downto 0);

    signal sim_done       : boolean := false;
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

    dut : entity work.ex1_stage
        port map (
            clk            => clk,
            reset_in       => reset_in,
            valid_in       => valid_in,
            kill_in        => kill_in,
            control_in     => control_in,
            rdst_in        => rdst_in,
            rsrc1_addr     => rsrc1_addr,
            rsrc2_addr     => rsrc2_addr,
            rsrc1_in       => rsrc1_in,
            rsrc2_in       => rsrc2_in,
            imm_in         => imm_in,
            pcn_in         => pcn_in,
            in_port        => in_port,
            out_port       => out_port,
            e2_rdst        => e2_rdst,
            e2_reg_write   => e2_reg_write,
            e2_mem_read    => e2_mem_read,
            e2_result      => e2_result,
            m_rdst         => m_rdst,
            m_reg_write    => m_reg_write,
            m_mem_read     => m_mem_read,
            m_result       => m_result,
            wb_rdst        => wb_rdst,
            wb_reg_write   => wb_reg_write,
            wb_data        => wb_data,
            flag_clr_in    => flag_clr_in,
            save_flags_in  => save_flags_in,
            rti_e2_in      => rti_e2_in,
            control_out    => control_out,
            rdst_out       => rdst_out,
            rsrc1_out      => rsrc1_out,
            rsrc2_out      => rsrc2_out,
            alu_result_out => alu_result_out,
            imm_out        => imm_out,
            pcn_out        => pcn_out,
            ccr_out        => ccr_out,
            shadow_ccr_out => shadow_ccr_out
        );

    stim_proc : process
        procedure step is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure clear_fwd is
        begin
            e2_reg_write <= '0';
            e2_mem_read  <= '0';
            m_reg_write  <= '0';
            m_mem_read   <= '0';
            wb_reg_write <= '0';
        end procedure;
    begin
        report "EX1 T1: Reset clears CCR, Shadow CCR, and OUT.PORT" severity note;
        reset_in <= '1';
        wait for 1 ns;
        assert ccr_out = "000" and shadow_ccr_out = "000" and out_port = x"00000000"
            report "FAIL T1: Reset state mismatch" severity failure;
        step;
        reset_in <= '0';
        wait for 1 ns;

        report "EX1 T2: ADD with carry/zero flags and AND preserving carry" severity note;
        clear_fwd;
        valid_in   <= '1';
        kill_in    <= '0';
        rsrc1_addr <= "001";
        rsrc2_addr <= "010";
        rdst_in    <= "011";
        rsrc1_in   <= x"FFFFFFFF";
        rsrc2_in   <= x"00000001";
        pcn_in     <= x"105";
        control_in <= (
            alu_op => ALU_ADD, b_sel => BSEL_R2, SelPcn => '0',
            flag_ctl => FLAG_ZNC, reg_write => '1', mem_read => '0',
            mem_write => '0', wb_sel => '0', stack_op => STACK_NONE,
            is_branch => '0', branch_cond => COND_UNCOND, out_en => '0',
            int_ctl => INT_NONE, halt => '0', t_write => '0'
        );
        wait for 1 ns;
        assert alu_result_out = x"00000000" and rdst_out = "011" and pcn_out = x"105"
            report "FAIL T2a: ADD combinational output mismatch" severity failure;
        assert control_out.reg_write = '1'
            report "FAIL T2a: control_out.reg_write should be 1" severity failure;
        step;
        -- Z=1, N=0, C=1 -> "101"
        assert ccr_out = "101"
            report "FAIL T2b: Expected CCR = 101 (Z=1, N=0, C=1)" severity failure;

        -- AND sets N=1, Z=0, preserves C=1 -> "110"
        rsrc1_in <= x"F000000F";
        rsrc2_in <= x"80000001";
        control_in.alu_op   <= ALU_AND;
        control_in.flag_ctl <= FLAG_ZN;
        wait for 1 ns;
        assert alu_result_out = x"80000001"
            report "FAIL T2c: AND result mismatch" severity failure;
        step;
        assert ccr_out = "110"
            report "FAIL T2d: AND should update Z/N and preserve C=1 (expected 110)" severity failure;

        report "EX1 T3: Sign-extended IADD, SHL carry, IN.PORT, and OUT.PORT" severity note;
        -- IADD R3, R1, -4 (0xFFFC -> 0xFFFFFFFC)
        rsrc1_in <= x"00000010";
        imm_in   <= x"FFFC";
        control_in.alu_op   <= ALU_ADD;
        control_in.b_sel    <= BSEL_IMM;
        control_in.flag_ctl <= FLAG_ZNC;
        wait for 1 ns;
        assert imm_out = x"FFFFFFFC" and alu_result_out = x"0000000C"
            report "FAIL T3a: Sign-extended IADD mismatch" severity failure;
        step;
        -- 0x00000010 + 0xFFFFFFFC = 0x1_0000000C -> C=1, N=0, Z=0 -> "100"
        assert ccr_out = "100"
            report "FAIL T3b: IADD flags mismatch" severity failure;

        -- SHL by 2: bit 30 shifted into Carry
        rsrc1_in <= x"40000001";
        imm_in   <= x"0002";
        control_in.alu_op <= ALU_SHL;
        wait for 1 ns;
        assert alu_result_out = x"00000004"
            report "FAIL T3c: SHL result mismatch" severity failure;
        step;
        assert ccr_out = "100"
            report "FAIL T3d: SHL carry/flags mismatch" severity failure;

        -- IN.PORT -> ALU_PASS
        in_port <= x"13572468";
        control_in.alu_op   <= ALU_PASS;
        control_in.b_sel    <= BSEL_IN;
        control_in.flag_ctl <= FLAG_NONE;
        wait for 1 ns;
        assert alu_result_out = x"13572468"
            report "FAIL T3e: IN.PORT B-mux mismatch" severity failure;
        step;
        assert ccr_out = "100"
            report "FAIL T3f: IN should not alter CCR" severity failure;

        -- OUT.PORT with forwarded value from E2
        rsrc2_addr   <= "101";
        rsrc2_in     <= x"11111111";
        e2_rdst      <= "101";
        e2_reg_write <= '1';
        e2_mem_read  <= '0';
        e2_result    <= x"BEEF4321";
        control_in.alu_op    <= ALU_PASS;
        control_in.b_sel     <= BSEL_R2;
        control_in.reg_write <= '0';
        control_in.out_en    <= '1';
        wait for 1 ns;
        assert rsrc2_out = x"BEEF4321" and alu_result_out = x"BEEF4321"
            report "FAIL T3g: Forwarded OUT value mismatch" severity failure;
        step;
        assert out_port = x"BEEF4321"
            report "FAIL T3h: OUT.PORT did not latch forwarded value" severity failure;
        control_in.out_en <= '0';

        report "EX1 T4: Forwarding priority (E2 > M > WB > RF) & load blocking" severity note;
        rsrc1_addr   <= "001";
        rsrc2_addr   <= "010";
        rsrc1_in     <= x"00000001";
        rsrc2_in     <= x"00000002";
        e2_rdst      <= "001";
        e2_reg_write <= '1';
        e2_mem_read  <= '0';
        e2_result    <= x"00000100";
        m_rdst       <= "001";
        m_reg_write  <= '1';
        m_mem_read   <= '0';
        m_result     <= x"00000200";
        wb_rdst      <= "001";
        wb_reg_write <= '1';
        wb_data      <= x"00000300";
        control_in.alu_op    <= ALU_ADD;
        control_in.b_sel     <= BSEL_R2;
        control_in.reg_write <= '1';
        wait for 1 ns;
        -- E2 wins for Rsrc1 (0x100); RF used for Rsrc2 (0x2)
        assert rsrc1_out = x"00000100" and rsrc2_out = x"00000002" and
               alu_result_out = x"00000102"
            report "FAIL T4a: E2 forwarding priority failed" severity failure;

        -- Load in E2 blocks E2 forwarding -> M wins
        e2_mem_read <= '1';
        wait for 1 ns;
        assert rsrc1_out = x"00000200" and alu_result_out = x"00000202"
            report "FAIL T4b: E2 load-blocking / M priority failed" severity failure;

        -- Load in M blocks M forwarding -> WB wins
        m_mem_read <= '1';
        wait for 1 ns;
        assert rsrc1_out = x"00000300" and alu_result_out = x"00000302"
            report "FAIL T4c: M load-blocking / WB priority failed" severity failure;

        -- WB disabled -> falls back to RF
        wb_reg_write <= '0';
        wait for 1 ns;
        assert rsrc1_out = x"00000001" and alu_result_out = x"00000003"
            report "FAIL T4d: RF fallback failed" severity failure;
        clear_fwd;

        report "EX1 T5: Two-step SWAP using Temp Register T" severity note;
        -- Phase 0: T <= fwd_a (0xAAAA0001), result <= fwd_b (0xBBBB0002)
        rsrc1_in <= x"AAAA0001";
        rsrc2_in <= x"BBBB0002";
        control_in <= (
            alu_op => ALU_PASS, b_sel => BSEL_R2, SelPcn => '0',
            flag_ctl => FLAG_NONE, reg_write => '1', mem_read => '0',
            mem_write => '0', wb_sel => '0', stack_op => STACK_NONE,
            is_branch => '0', branch_cond => COND_UNCOND, out_en => '0',
            int_ctl => INT_NONE, halt => '0', t_write => '1'
        );
        wait for 1 ns;
        assert alu_result_out = x"BBBB0002"
            report "FAIL T5a: SWAP phase 0 result mismatch" severity failure;
        step;

        -- Phase 1: result <= Temp T (0xAAAA0001)
        rsrc1_in <= x"00000000";
        rsrc2_in <= x"00000000";
        control_in.t_write <= '0';
        control_in.b_sel   <= BSEL_TEMP;
        wait for 1 ns;
        assert alu_result_out = x"AAAA0001"
            report "FAIL T5b: SWAP phase 1 Temp T readback mismatch" severity failure;
        step;

        report "EX1 T6: Kill / invalid gating suppresses CCR, Temp T, OUT.PORT, and E1/E2 controls" severity note;
        -- Establish known CCR via SETC? Let's check current CCR = "100"
        assert ccr_out = "100" report "FAIL T6 pre-check CCR mismatch" severity failure;
        rsrc1_in <= x"FFFFFFFF";
        rsrc2_in <= x"55555555";
        control_in <= (
            alu_op => ALU_PASS, b_sel => BSEL_R2, SelPcn => '0',
            flag_ctl => FLAG_ZNC, reg_write => '1', mem_read => '1',
            mem_write => '0', wb_sel => '1', stack_op => STACK_POP,
            is_branch => '1', branch_cond => COND_Z, out_en => '1',
            int_ctl => INT_SW, halt => '1', t_write => '1'
        );
        kill_in <= '1';
        wait for 1 ns;
        assert control_out = E1_E2_NOP
            report "FAIL T6a: kill_in=1 did not zero control_out" severity failure;
        step;
        assert ccr_out = "100" and out_port = x"BEEF4321"
            report "FAIL T6b: kill_in=1 allowed CCR or OUT.PORT corruption" severity failure;
        -- Verify Temp T still holds 0xAAAA0001 (was not overwritten by 0xFFFFFFFF)
        kill_in <= '0';
        control_in.b_sel <= BSEL_TEMP;
        wait for 1 ns;
        assert alu_result_out = x"AAAA0001"
            report "FAIL T6c: kill_in=1 corrupted Temp T" severity failure;

        -- valid_in = '0' must also suppress side effects and zero control_out
        valid_in <= '0';
        control_in.flag_ctl <= FLAG_ZNC;
        control_in.out_en   <= '1';
        control_in.b_sel    <= BSEL_R2;
        wait for 1 ns;
        assert control_out = E1_E2_NOP
            report "FAIL T6d: valid_in=0 did not zero control_out" severity failure;
        step;
        assert ccr_out = "100" and out_port = x"BEEF4321"
            report "FAIL T6e: valid_in=0 allowed CCR or OUT.PORT corruption" severity failure;

        report "EX1 T7: E2 CCR feedback (save_flags, flag_clr, rti_e2) works even while E1 is killed" severity note;
        valid_in      <= '1';
        kill_in       <= '1';
        save_flags_in <= '1';
        step;
        save_flags_in <= '0';
        assert shadow_ccr_out = "100"
            report "FAIL T7a: Shadow CCR did not save 100" severity failure;

        -- Clear C flag from E2 branch_unit while E1 is killed
        flag_clr_in <= "100";
        step;
        flag_clr_in <= "000";
        assert ccr_out = "000"
            report "FAIL T7b: flag_clr_in did not clear C flag" severity failure;

        -- Restore CCR from Shadow CCR on RTI
        rti_e2_in <= '1';
        step;
        rti_e2_in <= '0';
        assert ccr_out = "100"
            report "FAIL T7c: rti_e2_in did not restore Shadow CCR" severity failure;

        -- Also check SETC sets Carry while preserving Z and N
        kill_in <= '0';
        flag_clr_in <= "100";
        step;
        flag_clr_in <= "000";
        assert ccr_out = "000" report "FAIL T7d: pre-SETC clear failed" severity failure;
        control_in <= NOP_CTRL;
        control_in.flag_ctl <= FLAG_SETC;
        step;
        assert ccr_out = "100" report "FAIL T7e: SETC did not set Carry flag" severity failure;

        report "=== ALL EX1 STAGE TESTS PASSED ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
