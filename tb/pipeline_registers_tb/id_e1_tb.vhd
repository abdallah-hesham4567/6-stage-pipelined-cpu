library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity id_e1_tb is
end entity id_e1_tb;

architecture sim of id_e1_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    constant DECODED : control_signals_t := (
        alu_op => ALU_SHR, b_sel => BSEL_IMM, SelPcn => '1', flag_ctl => FLAG_ZN,
        reg_write => '1', mem_read => '0', mem_write => '1', wb_sel => '1',
        stack_op => STACK_POP, is_branch => '1', branch_cond => COND_C,
        out_en => '1', int_ctl => INT_SW, halt => '1', t_write => '1'
    );
    constant EXECUTE : e1_e2_t := (
        reg_write => '1', mem_read => '0', mem_write => '1', wb_sel => '1',
        SelPcn => '1', stack_op => STACK_POP, is_branch => '1', branch_cond => COND_C,
        int_ctl => INT_SW, halt => '1'
    );
    constant BUBBLE : e1_e2_t := (
        reg_write => '0', mem_read => '0', mem_write => '0', wb_sel => '0',
        SelPcn => '0', stack_op => STACK_NONE, is_branch => '0', branch_cond => COND_UNCOND,
        int_ctl => INT_NONE, halt => '0'
    );

    signal imm_en      : std_logic := '0';
    signal control_in  : control_signals_t := DECODED;
    signal rdst_in     : std_logic_vector(2 downto 0) := "101";
    signal rsrc1_in    : std_logic_vector(31 downto 0) := x"12345678";
    signal rsrc2_in    : std_logic_vector(31 downto 0) := x"9ABCDEF0";
    signal pcn_in      : std_logic_vector(11 downto 0) := x"ABC";
    signal imm_in      : std_logic_vector(15 downto 0) := x"1357";
    signal control_out : e1_e2_t;
    signal alu_op      : std_logic_vector(2 downto 0);
    signal b_sel       : std_logic_vector(1 downto 0);
    signal out_en      : std_logic;
    signal t_write     : std_logic;
    signal rdst_out    : std_logic_vector(2 downto 0);
    signal rsrc1_out   : std_logic_vector(31 downto 0);
    signal rsrc2_out   : std_logic_vector(31 downto 0);
    signal pcn_out     : std_logic_vector(11 downto 0);
    signal imm_out     : std_logic_vector(15 downto 0);
    signal refresh_operand1, refresh_operand2 : std_logic := '0';
begin
    dut : entity work.ID_E1
        port map (
            clk         => clk,
            rst         => rst,
            flush       => flush,
            enable      => enable,
            imm_en      => imm_en,
            control_in  => control_in,
            rdst_in     => rdst_in,
            rsrc1_in    => rsrc1_in,
            rsrc2_in    => rsrc2_in,
            pcn_in      => pcn_in,
            imm_in      => imm_in,
            control_out => control_out,
            ALUOp       => alu_op,
            b_sel       => b_sel,
            OUT_En      => out_en,
            TWrite      => t_write,
            rdst_out    => rdst_out,
            rsrc1_out   => rsrc1_out,
            rsrc2_out   => rsrc2_out,
            pcn_out     => pcn_out,
            imm_out     => imm_out,
            refresh_operand1 => refresh_operand1,
            refresh_operand2 => refresh_operand2
        );

    stimulus : process
        procedure step is
        begin
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
            clk <= '0';
        end procedure;

        procedure check_decoded is
        begin
            assert control_out = EXECUTE and alu_op = ALU_SHR and b_sel = BSEL_IMM and
                   out_en = '1' and t_write = '1'
                report "Expected the decoded controls for EX1 and EX2" severity failure;
            assert rdst_out = "101" and rsrc1_out = x"12345678" and
                   rsrc2_out = x"9ABCDEF0" and pcn_out = x"ABC"
                report "Expected the original operands, destination and PCn" severity failure;
        end procedure;

        procedure check_clear is
        begin
            assert control_out = BUBBLE and alu_op = ALU_PASS and b_sel = BSEL_R2 and
                   out_en = '0' and t_write = '0'
                report "Expected bubble controls" severity failure;
            assert rdst_out = "000" and rsrc1_out = x"00000000" and
                   rsrc2_out = x"00000000" and pcn_out = x"000" and imm_out = x"0000"
                report "Expected cleared datapath outputs" severity failure;
        end procedure;
    begin
        rst <= '1';
        enable <= '1';
        imm_en <= '1';
        step;
        check_clear;

        rst <= '0';
        imm_en <= '0';
        step;
        check_decoded;
        assert imm_out = x"0000" report "Main enable must not capture the immediate" severity failure;

        enable <= '0';
        control_in <= NOP_CTRL;
        rdst_in <= "010";
        rsrc1_in <= x"DEADBEEF";
        rsrc2_in <= x"CAFEBABE";
        pcn_in <= x"012";
        imm_en <= '1';
        step;
        check_decoded;
        assert imm_out = x"1357"
            report "Immediate enable must work while the main register is held" severity failure;

        refresh_operand1 <= '1';
        imm_en <= '0';
        step;
        assert rsrc1_out = x"DEADBEEF" and rsrc2_out = x"9ABCDEF0"
            report "Refreshing operand 1 must leave held operand 2 unchanged" severity failure;

        refresh_operand1 <= '0';
        refresh_operand2 <= '1';
        rsrc1_in <= x"00000000";
        step;
        assert rsrc1_out = x"DEADBEEF" and rsrc2_out = x"CAFEBABE"
            report "Refreshing operand 2 must leave held operand 1 unchanged" severity failure;
        assert control_out = EXECUTE and rdst_out = "101" and pcn_out = x"ABC" and imm_out = x"1357"
            report "Refreshing operands must preserve the held instruction and immediate" severity failure;

        refresh_operand2 <= '0';
        rsrc1_in <= x"DEADBEEF";
        enable <= '1';
        imm_en <= '0';
        imm_in <= x"2468";
        step;
        assert rdst_out = "010" and rsrc1_out = x"DEADBEEF" and
               rsrc2_out = x"CAFEBABE" and pcn_out = x"012" and imm_out = x"1357"
            report "Main capture must preserve the previous immediate while imm_en is low" severity failure;

        enable <= '0';
        imm_en <= '1';
        flush <= '1';
        step;
        check_clear;

        report "id_e1_tb passed" severity note;
        wait;
    end process;
end architecture sim;
