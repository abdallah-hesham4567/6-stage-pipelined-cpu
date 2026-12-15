--------------------------------------------------------------------------------
-- Testbench: decode_stage_tb
-- Verifies instruction-field extraction, control decode, register reads,
-- write-back, two-word detection, SWAP sequencing, and control-flow outputs.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity decode_stage_tb is
end entity decode_stage_tb;

architecture sim of decode_stage_tb is
    signal clk          : std_logic := '0';
    signal reset_in     : std_logic := '1';
    signal stall_in     : std_logic := '0';
    signal flush_in     : std_logic := '0';
    signal fd_valid_in  : std_logic := '1';
    signal instruction  : std_logic_vector(31 downto 0) :=
        OP_NOP & "000" & "000" & "000" & x"0000" & '0';
    signal pcn_in       : std_logic_vector(11 downto 0) := x"123";
    signal wb_reg_write : std_logic := '0';
    signal wb_rdst      : std_logic_vector(2 downto 0) := "000";
    signal wb_data      : std_logic_vector(31 downto 0) := (others => '0');
    signal fd_valid_out : std_logic;
    signal wait_out     : std_logic;
    signal control_out  : control_signals_t;
    signal rsrc1_data   : std_logic_vector(31 downto 0);
    signal rsrc2_data   : std_logic_vector(31 downto 0);
    signal rdst_out     : std_logic_vector(2 downto 0);
    signal imm_out      : std_logic_vector(15 downto 0);
    signal pcn_out      : std_logic_vector(11 downto 0);
    signal swap_phase   : std_logic;
    signal is_swap      : std_logic;
    signal is_two_word  : std_logic;
    signal decode_stop_fetch : std_logic;
    signal br_in_id     : std_logic;
    signal sim_done     : boolean := false;

    constant T1 : std_logic_vector(31 downto 0) :=
        OP_ADD & "101" & "011" & "010" & x"1357" & '0';
begin
    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for 10 ns;
            clk <= '1'; wait for 10 ns;
        end loop;
        wait;
    end process;

    dut : entity work.decode_stage
        port map (
            clk => clk, reset_in => reset_in, stall_in => stall_in,
            flush_in => flush_in, fd_valid_in => fd_valid_in,
            instruction => instruction, pcn_in => pcn_in,
            wb_reg_write => wb_reg_write, wb_rdst => wb_rdst,
            wb_data => wb_data, fd_valid_out => fd_valid_out,
            wait_out => wait_out, control_out => control_out,
            rsrc1_data => rsrc1_data, rsrc2_data => rsrc2_data,
            rdst_out => rdst_out, imm_out => imm_out, pcn_out => pcn_out,
            swap_phase => swap_phase, is_swap => is_swap,
            is_two_word => is_two_word,
            decode_stop_fetch => decode_stop_fetch, br_in_id => br_in_id,
            r0_low => open, r1_low => open, r2_low => open
        );

    stim_proc : process
        procedure step is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure drive_instruction(
            op_v   : std_logic_vector(5 downto 0);
            dst_v  : std_logic_vector(2 downto 0) := "000";
            src1_v : std_logic_vector(2 downto 0) := "000";
            src2_v : std_logic_vector(2 downto 0) := "000";
            imm_v  : std_logic_vector(15 downto 0) := x"0000"
        ) is
        begin
            instruction <= op_v & dst_v & src1_v & src2_v & imm_v & '0';
            wait for 1 ns;
        end procedure;
    begin
        report "TEST 1: Reset and initialize register file" severity note;
        reset_in <= '1';
        step;
        reset_in <= '0';

        report "TEST 2: Write registers and verify ADD field/read/decode paths" severity note;
        wb_rdst <= "011";
        wb_data <= x"12345678";
        wb_reg_write <= '1';
        step;
        wb_reg_write <= '0';

        wb_rdst <= "010";
        wb_data <= x"9ABCDEF0";
        wb_reg_write <= '1';
        step;
        wb_reg_write <= '0';

        instruction <= T1;
        wait for 1 ns;
        assert rdst_out = "101"
            report "FAIL rdst field extraction" severity failure;
        assert rsrc1_data = x"12345678"
            report "FAIL rsrc1 register read" severity failure;
        assert rsrc2_data = x"9ABCDEF0"
            report "FAIL rsrc2 register read" severity failure;
        assert imm_out = x"1357"
            report "FAIL immediate field extraction" severity failure;
        assert control_out.alu_op = ALU_ADD and
               control_out.b_sel = BSEL_R2 and
               control_out.reg_write = '1'
            report "FAIL ADD decode" severity failure;

        report "TEST 3: Decode two-word LDD and wait indication" severity note;
        instruction <= OP_LDD & "001" & "010" & "011" & x"0080" & '0';
        wait for 1 ns;
        assert is_two_word = '1' and wait_out = '1' and
               control_out.mem_read = '1' and
               control_out.reg_write = '1' and
               control_out.wb_sel = '1'
            report "FAIL LDD decode" severity failure;

        report "TEST 4: Decode CALL stack, PC-save, and branch controls" severity note;
        instruction <= OP_CALL & "000" & "000" & "000" & x"0040" & '0';
        wait for 1 ns;
        assert control_out.mem_write = '1' and
               control_out.SelPcn = '1' and
               control_out.stack_op = STACK_PUSH and br_in_id = '1'
            report "FAIL CALL decode" severity failure;

        report "TEST 5: SWAP phase 0 then phase 1" severity note;
        instruction <= OP_SWAP & "001" & "010" & "000" & x"0000" & '0';
        wait for 1 ns;
        assert is_swap = '1' and control_out.t_write = '1' and
               control_out.b_sel = BSEL_R2
            report "FAIL SWAP phase 0" severity failure;
        step;
        wait for 1 ns;
        assert swap_phase = '1' and control_out.t_write = '0' and
               control_out.b_sel = BSEL_TEMP
            report "FAIL SWAP phase 1" severity failure;

        report "TEST 6: Decode HLT and stop-fetch control" severity note;
        instruction <= OP_HLT & "000" & "000" & "000" & x"0000" & '0';
        wait for 1 ns;
        assert control_out.halt = '1' and decode_stop_fetch = '1'
            report "FAIL HLT decode" severity failure;

        report "TEST 7: Invalid instruction slot propagates as invalid" severity note;
        fd_valid_in <= '0';
        wait for 1 ns;
        assert fd_valid_out = '0' and wait_out = '0'
            report "FAIL invalid fetch" severity failure;

        report "TEST 8: Program-like sequence covering all 29 opcodes" severity note;
        fd_valid_in <= '1';
        step;

        drive_instruction(OP_NOP);
        assert control_out.reg_write = '0' and control_out.mem_read = '0' and
               control_out.mem_write = '0' and control_out.halt = '0'
            report "FAIL stream NOP" severity failure;

        drive_instruction(OP_HLT);
        assert control_out.halt = '1' and decode_stop_fetch = '1'
            report "FAIL stream HLT" severity failure;

        drive_instruction(OP_SETC);
        assert control_out.flag_ctl = FLAG_SETC report "FAIL stream SETC" severity failure;

        drive_instruction(OP_OUT);
        assert control_out.out_en = '1' and control_out.b_sel = BSEL_R2
            report "FAIL stream OUT" severity failure;

        drive_instruction(OP_NOT);
        assert control_out.alu_op = ALU_NOT and control_out.reg_write = '1'
            report "FAIL stream NOT" severity failure;

        drive_instruction(OP_INC);
        assert control_out.alu_op = ALU_INC and control_out.reg_write = '1'
            report "FAIL stream INC" severity failure;

        drive_instruction(OP_MOV);
        assert control_out.alu_op = ALU_PASS and control_out.reg_write = '1'
            report "FAIL stream MOV" severity failure;

        drive_instruction(OP_ADD);
        assert control_out.alu_op = ALU_ADD and control_out.reg_write = '1'
            report "FAIL stream ADD" severity failure;

        drive_instruction(OP_SUB);
        assert control_out.alu_op = ALU_SUB and control_out.reg_write = '1'
            report "FAIL stream SUB" severity failure;

        drive_instruction(OP_AND);
        assert control_out.alu_op = ALU_AND and control_out.reg_write = '1'
            report "FAIL stream AND" severity failure;

        drive_instruction(OP_IN);
        assert control_out.b_sel = BSEL_IN and control_out.reg_write = '1'
            report "FAIL stream IN" severity failure;

        drive_instruction(OP_CMP);
        assert control_out.alu_op = ALU_SUB and control_out.flag_ctl = FLAG_ZNC and
               control_out.reg_write = '0'
            report "FAIL stream CMP" severity failure;

        drive_instruction(OP_SWAP);
        assert control_out.t_write = '1' and control_out.b_sel = BSEL_R2
            report "FAIL stream SWAP phase 0" severity failure;
        stall_in <= '1';
        step;
        assert swap_phase = '0'
            report "FAIL stream SWAP phase changed during stall" severity failure;
        stall_in <= '0';
        step;
        assert swap_phase = '1' and control_out.t_write = '0' and
               control_out.b_sel = BSEL_TEMP
            report "FAIL stream SWAP phase 1" severity failure;
        flush_in <= '1';
        step;
        flush_in <= '0';
        assert swap_phase = '0'
            report "FAIL stream SWAP phase did not reset on flush" severity failure;

        drive_instruction(OP_PUSH);
        assert control_out.mem_write = '1' and control_out.stack_op = STACK_PUSH
            report "FAIL stream PUSH" severity failure;

        drive_instruction(OP_POP);
        assert control_out.mem_read = '1' and control_out.reg_write = '1' and
               control_out.wb_sel = '1' and control_out.stack_op = STACK_POP
            report "FAIL stream POP" severity failure;

        drive_instruction(OP_RET);
        assert control_out.mem_read = '1' and control_out.stack_op = STACK_POP and
               decode_stop_fetch = '1' and br_in_id = '1'
            report "FAIL stream RET" severity failure;

        drive_instruction(OP_RTI);
        assert control_out.int_ctl = INT_RTI and decode_stop_fetch = '1'
            report "FAIL stream RTI" severity failure;

        drive_instruction(OP_INT);
        assert control_out.int_ctl = INT_SW and control_out.mem_write = '1' and
               control_out.SelPcn = '1' and control_out.stack_op = STACK_PUSH
            report "FAIL stream INT" severity failure;

        drive_instruction(OP_IADD);
        assert is_two_word = '1' and wait_out = '1' and
               control_out.alu_op = ALU_ADD and control_out.b_sel = BSEL_IMM
            report "FAIL stream IADD" severity failure;

        drive_instruction(OP_SHL);
        assert is_two_word = '1' and control_out.alu_op = ALU_SHL
            report "FAIL stream SHL" severity failure;

        drive_instruction(OP_SHR);
        assert is_two_word = '1' and control_out.alu_op = ALU_SHR
            report "FAIL stream SHR" severity failure;

        drive_instruction(OP_LDM);
        assert is_two_word = '1' and control_out.alu_op = ALU_PASS and
               control_out.reg_write = '1'
            report "FAIL stream LDM" severity failure;

        drive_instruction(OP_LDD);
        assert is_two_word = '1' and control_out.mem_read = '1' and
               control_out.reg_write = '1' and control_out.wb_sel = '1'
            report "FAIL stream LDD" severity failure;

        drive_instruction(OP_STD);
        assert is_two_word = '1' and control_out.mem_write = '1' and
               control_out.reg_write = '0'
            report "FAIL stream STD" severity failure;

        drive_instruction(OP_JMP);
        assert control_out.is_branch = '1' and
               control_out.branch_cond = COND_UNCOND and br_in_id = '1'
            report "FAIL stream JMP" severity failure;

        drive_instruction(OP_JZ);
        assert control_out.is_branch = '1' and control_out.branch_cond = COND_Z
            report "FAIL stream JZ" severity failure;

        drive_instruction(OP_JN);
        assert control_out.is_branch = '1' and control_out.branch_cond = COND_N
            report "FAIL stream JN" severity failure;

        drive_instruction(OP_JC);
        assert control_out.is_branch = '1' and control_out.branch_cond = COND_C
            report "FAIL stream JC" severity failure;

        drive_instruction(OP_CALL);
        assert control_out.is_branch = '1' and control_out.mem_write = '1' and
               control_out.SelPcn = '1' and control_out.stack_op = STACK_PUSH
            report "FAIL stream CALL" severity failure;

        report "=== PROGRAM-LIKE SEQUENCE: ALL 29 OPCODES PASSED ===" severity note;
        report "=== DECODE STAGE TESTS PASSED ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
