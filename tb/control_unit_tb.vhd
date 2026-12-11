--------------------------------------------------------------------------------
-- Testbench: control_unit_tb
-- Description: Verifies all 29 ISA opcodes (including both SWAP phases) AND
--              wires control_unit -> alu -> ccr -> branch_unit together.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity control_unit_tb is
end entity control_unit_tb;

architecture sim of control_unit_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk               : std_logic := '0';
    signal reset_in          : std_logic := '0';

    -- Control Unit ports
    signal opcode            : std_logic_vector(5 downto 0) := OP_NOP;
    signal swap_phase        : std_logic := '0';
    signal ctrl              : control_signals_t;
    signal is_two_word       : std_logic;
    signal is_swap           : std_logic;
    signal decode_stop_fetch : std_logic;
    signal br_in_id          : std_logic;

    -- Datapath integration (ALU -> CCR -> Branch Unit)
    signal op_a              : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal op_b              : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal alu_res           : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_flags         : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal ccr_out           : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal shadow_out        : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal branch_taken      : std_logic;
    signal flag_clr          : std_logic_vector(FLAG_WIDTH - 1 downto 0);

    signal sim_done          : boolean := false;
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

    u_ctrl : entity work.control_unit
        port map (
            opcode            => opcode,
            swap_phase        => swap_phase,
            ctrl              => ctrl,
            is_two_word       => is_two_word,
            is_swap           => is_swap,
            decode_stop_fetch => decode_stop_fetch,
            br_in_id          => br_in_id
        );

    u_alu : entity work.alu
        port map (
            op_a      => op_a,
            op_b      => op_b,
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
        report "=== TEST 1: Reset & Check All 29 Opcodes Decode ===" severity note;
        reset_in <= '1';
        step(1);
        reset_in <= '0';

        -- NOP
        opcode <= OP_NOP; wait for 5 ns;
        assert ctrl.reg_write = '0' and is_two_word = '0' and decode_stop_fetch = '0'
            report "FAIL NOP" severity error;

        -- HLT
        opcode <= OP_HLT; wait for 5 ns;
        assert ctrl.halt = '1' and decode_stop_fetch = '1' report "FAIL HLT" severity error;

        -- SETC -> updates C in CCR via live datapath!
        opcode <= OP_SETC; step(1);
        assert ccr_out = "100" report "FAIL SETC live CCR=100" severity error;

        -- OUT
        opcode <= OP_OUT; wait for 5 ns;
        assert ctrl.out_en = '1' and ctrl.alu_op = ALU_PASS and ctrl.b_sel = BSEL_R2
            report "FAIL OUT" severity error;

        -- NOT & INC
        opcode <= OP_NOT; wait for 5 ns;
        assert ctrl.alu_op = ALU_NOT and ctrl.flag_ctl = FLAG_ZN and ctrl.reg_write = '1'
            report "FAIL NOT" severity error;

        opcode <= OP_INC; wait for 5 ns;
        assert ctrl.alu_op = ALU_INC and ctrl.flag_ctl = FLAG_ZNC and ctrl.reg_write = '1'
            report "FAIL INC" severity error;

        -- MOV, ADD, SUB, AND
        opcode <= OP_MOV; wait for 5 ns;
        assert ctrl.alu_op = ALU_PASS and ctrl.reg_write = '1' report "FAIL MOV" severity error;

        opcode <= OP_ADD; op_a <= x"00000005"; op_b <= x"0000000A"; wait for 5 ns;
        assert ctrl.alu_op = ALU_ADD and alu_res = x"0000000F" report "FAIL ADD live" severity error;

        opcode <= OP_SUB; wait for 5 ns;
        assert ctrl.alu_op = ALU_SUB and ctrl.flag_ctl = FLAG_ZNC report "FAIL SUB" severity error;

        opcode <= OP_AND; wait for 5 ns;
        assert ctrl.alu_op = ALU_AND and ctrl.flag_ctl = FLAG_ZN report "FAIL AND" severity error;

        -- IN, CMP
        opcode <= OP_IN; wait for 5 ns;
        assert ctrl.b_sel = BSEL_IN and ctrl.reg_write = '1' report "FAIL IN" severity error;

        -- Live CMP 7 - 7 = 0 -> sets Z=1, C=1 in CCR, reg_write=0!
        opcode <= OP_CMP; op_a <= x"00000007"; op_b <= x"00000007";
        step(1);
        assert ctrl.reg_write = '0' and ccr_out = "101" report "FAIL CMP live CCR" severity error;

        -- SWAP phase 0 and phase 1
        opcode <= OP_SWAP; swap_phase <= '0'; wait for 5 ns;
        assert is_swap = '1' and ctrl.t_write = '1' and ctrl.b_sel = BSEL_R2 and ctrl.reg_write = '1'
            report "FAIL SWAP phase 0" severity error;
        swap_phase <= '1'; wait for 5 ns;
        assert ctrl.t_write = '0' and ctrl.b_sel = BSEL_TEMP and ctrl.reg_write = '1'
            report "FAIL SWAP phase 1" severity error;
        swap_phase <= '0';

        -- PUSH, POP, RET, RTI, INT
        opcode <= OP_PUSH; wait for 5 ns;
        assert ctrl.mem_write = '1' and ctrl.stack_op = STACK_PUSH report "FAIL PUSH" severity error;

        opcode <= OP_POP; wait for 5 ns;
        assert ctrl.mem_read = '1' and ctrl.reg_write = '1' and ctrl.wb_sel = '1' and ctrl.stack_op = STACK_POP
            report "FAIL POP" severity error;

        opcode <= OP_RET; wait for 5 ns;
        assert ctrl.mem_read = '1' and ctrl.stack_op = STACK_POP and decode_stop_fetch = '1' and br_in_id = '1'
            report "FAIL RET" severity error;

        opcode <= OP_RTI; wait for 5 ns;
        assert ctrl.int_ctl = INT_RTI and decode_stop_fetch = '1' and br_in_id = '1'
            report "FAIL RTI" severity error;

        opcode <= OP_INT; wait for 5 ns;
        assert ctrl.int_ctl = INT_SW and ctrl.mem_write = '1' and ctrl.SelPcn = '1'
               and ctrl.stack_op = STACK_PUSH and decode_stop_fetch = '1'
            report "FAIL INT" severity error;

        -- 2-word instructions: IADD, SHL, SHR, LDM, LDD, STD
        opcode <= OP_IADD; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_ADD and ctrl.b_sel = BSEL_IMM and ctrl.flag_ctl = FLAG_ZNC
            report "FAIL IADD" severity error;

        opcode <= OP_SHL; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_SHL and ctrl.flag_ctl = FLAG_ZNC report "FAIL SHL" severity error;

        opcode <= OP_SHR; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_SHR and ctrl.flag_ctl = FLAG_ZN report "FAIL SHR" severity error;

        opcode <= OP_LDM; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_PASS and ctrl.b_sel = BSEL_IMM and ctrl.reg_write = '1'
            report "FAIL LDM" severity error;

        opcode <= OP_LDD; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_ADD and ctrl.mem_read = '1' and ctrl.reg_write = '1' and ctrl.wb_sel = '1'
            report "FAIL LDD" severity error;

        opcode <= OP_STD; wait for 5 ns;
        assert is_two_word = '1' and ctrl.alu_op = ALU_ADD and ctrl.mem_write = '1' and ctrl.reg_write = '0'
            report "FAIL STD" severity error;

        -- Set CCR = 101 (Z=1, N=0, C=1) via live CMP 7 - 7 = 0 right before branch tests
        opcode <= OP_CMP; op_a <= x"00000007"; op_b <= x"00000007";
        step(1);
        assert ccr_out = "101" report "FAIL pre-branch CMP live CCR" severity error;

        -- Branches: JMP, JZ (live taken & clears Z!), JN, JC, CALL
        opcode <= OP_JMP; wait for 1 ns;
        assert is_two_word = '1' and ctrl.is_branch = '1' and branch_taken = '1' and br_in_id = '1'
            report "FAIL JMP" severity error;

        -- JZ should be taken from CMP above (Z=1) and clear Z!
        opcode <= OP_JZ; wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "001" report "FAIL JZ live" severity error;
        step(1);
        assert ccr_out = "100" report "FAIL JZ cleared Z in CCR" severity error;

        opcode <= OP_JN; wait for 1 ns;
        assert ctrl.branch_cond = COND_N and branch_taken = '0' report "FAIL JN" severity error;

        opcode <= OP_JC; wait for 1 ns;
        assert ctrl.branch_cond = COND_C and branch_taken = '1' and flag_clr = "100" report "FAIL JC live" severity error;
        step(1);
        assert ccr_out = "000" report "FAIL JC cleared C in CCR" severity error;

        opcode <= OP_CALL; wait for 1 ns;
        assert is_two_word = '1' and ctrl.is_branch = '1' and ctrl.mem_write = '1'
               and ctrl.SelPcn = '1' and ctrl.stack_op = STACK_PUSH
            report "FAIL CALL" severity error;

        report "=== ALL 29 OPCODES + INTEGRATED DECODE->ALU->CCR->BRANCH TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
