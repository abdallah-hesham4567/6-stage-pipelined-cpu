library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity e1_e2_tb is
end entity e1_e2_tb;

architecture sim of e1_e2_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    constant EXECUTE : e1_e2_t := (
        reg_write => '1', mem_read => '1', mem_write => '0', wb_sel => '1',
        SelPcn => '1', stack_op => STACK_POP, is_branch => '1', branch_cond => COND_C,
        int_ctl => INT_SW, halt => '0'
    );
    constant MEMORY_CTRL : e2_m_t := (
        SelPcn => '1', reg_write => '1', mem_read => '1', mem_write => '0', wb_sel => '1'
    );
    constant BUBBLE : e2_m_t := (others => '0');

    signal kill           : std_logic := '0';
    signal alu_result_in  : std_logic_vector(31 downto 0) := x"12345678";
    signal control_out    : e2_m_t;
    signal pcn_out        : std_logic_vector(11 downto 0);
    signal branch_cond    : std_logic_vector(2 downto 0);
    signal isbranch       : std_logic;
    signal stackop        : std_logic_vector(1 downto 0);
    signal int_ctl        : std_logic_vector(1 downto 0);
    signal alu_result_out : std_logic_vector(31 downto 0);
    signal ccr_out        : std_logic_vector(2 downto 0);
    signal rsrc1_out      : std_logic_vector(31 downto 0);
    signal rsrc2_out      : std_logic_vector(31 downto 0);
    signal rdst_out       : std_logic_vector(2 downto 0);
    signal imm_out        : std_logic_vector(31 downto 0);
begin
    dut : entity work.E1_E2
        port map (
            clk            => clk,
            rst            => rst,
            flush          => flush,
            enable         => enable,
            kill           => kill,
            control_in     => EXECUTE,
            rdst_in        => "101",
            rsrc1_in       => x"89ABCDEF",
            rsrc2_in       => x"FEDCBA98",
            ALU_result_in  => alu_result_in,
            CCR_in         => "110",
            imm_in         => x"FFFF8123",
            pcn_in         => x"ABC",
            control_out    => control_out,
            pcn_out        => pcn_out,
            branch_cond    => branch_cond,
            isbranch       => isbranch,
            stackop        => stackop,
            int_ctl        => int_ctl,
            ALU_result_out => alu_result_out,
            CCR_out        => ccr_out,
            rsrc1_out      => rsrc1_out,
            rsrc2_out      => rsrc2_out,
            rdst_out       => rdst_out,
            imm_out        => imm_out
        );

    stimulus : process
        procedure step is
        begin
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
            clk <= '0';
        end procedure;

        procedure check_bubble is
        begin
            assert control_out = BUBBLE and branch_cond = "000" and isbranch = '0' and
                   stackop = STACK_NONE and int_ctl = INT_NONE
                report "Expected a control bubble" severity failure;
        end procedure;

        procedure check_cleared_data is
        begin
            assert pcn_out = x"000" and alu_result_out = x"00000000" and ccr_out = "000" and
                   rsrc1_out = x"00000000" and rsrc2_out = x"00000000" and
                   rdst_out = "000" and imm_out = x"00000000"
                report "Expected cleared datapath outputs" severity failure;
        end procedure;
    begin
        rst <= '1';
        enable <= '1';
        step;
        check_bubble;
        check_cleared_data;

        rst <= '0';
        step;
        assert control_out = MEMORY_CTRL and branch_cond = "011" and isbranch = '1' and
               stackop = STACK_POP and int_ctl = INT_SW
            report "Expected registered controls and the zero-extended branch condition" severity failure;
        assert pcn_out = x"ABC" and alu_result_out = x"12345678" and ccr_out = "110" and
               rsrc1_out = x"89ABCDEF" and rsrc2_out = x"FEDCBA98" and
               rdst_out = "101" and imm_out = x"FFFF8123"
            report "Expected each registered datapath input at its matching output" severity failure;

        alu_result_in <= x"76543210";
        enable <= '0';
        step;
        assert alu_result_out = x"12345678" and control_out = MEMORY_CTRL
            report "Disabled edge must hold control and data" severity failure;

        kill <= '1';
        step;
        check_bubble;
        assert alu_result_out = x"12345678"
            report "Kill while disabled must hold datapath data" severity failure;

        enable <= '1';
        step;
        check_bubble;
        assert alu_result_out = x"76543210"
            report "Kill with enable high must let datapath data advance" severity failure;

        kill <= '0';
        step;
        assert control_out = MEMORY_CTRL and isbranch = '1'
            report "Controls must resume capture after kill" severity failure;

        flush <= '1';
        step;
        check_bubble;
        check_cleared_data;

        report "e1_e2_tb passed" severity note;
        wait;
    end process;
end architecture sim;
