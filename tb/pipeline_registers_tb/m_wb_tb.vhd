library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity m_wb_tb is
end entity m_wb_tb;

architecture sim of m_wb_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    constant ALU_WRITEBACK : m_wb_t := (reg_write => '1', wb_sel => '0');
    constant MEM_WRITEBACK : m_wb_t := (reg_write => '1', wb_sel => '1');

    signal control_in    : m_wb_t := ALU_WRITEBACK;
    signal rdst_in       : std_logic_vector(2 downto 0) := "101";
    signal alu_result_in : std_logic_vector(31 downto 0) := x"89ABCDEF";
    signal reg_write_out : std_logic;
    signal mem_read_out  : std_logic;
    signal rdst_out      : std_logic_vector(2 downto 0);
    signal result_out    : std_logic_vector(31 downto 0);
begin
    dut : entity work.M_WB
        port map (
            clk           => clk,
            rst           => rst,
            flush         => flush,
            enable        => enable,
            control_in    => control_in,
            rdst_in       => rdst_in,
            ALU_result_in => alu_result_in,
            reg_write_out => reg_write_out,
            mem_read_out  => mem_read_out,
            rdst_out      => rdst_out,
            result_out    => result_out
        );

    stimulus : process
        procedure step is
        begin
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
            clk <= '0';
        end procedure;

        procedure check_clear is
        begin
            assert reg_write_out = '0' and mem_read_out = '0' and
                   rdst_out = "000" and result_out = x"00000000"
                report "Expected cleared write-back controls and datapath" severity failure;
        end procedure;
    begin
        rst <= '1';
        enable <= '1';
        step;
        check_clear;

        rst <= '0';
        step;
        assert reg_write_out = '1' and mem_read_out = '0' and
               rdst_out = "101" and result_out = x"89ABCDEF"
            report "Expected an ALU write-back with the captured destination and result" severity failure;

        enable <= '0';
        control_in <= MEM_WRITEBACK;
        rdst_in <= "010";
        alu_result_in <= x"12345678";
        step;
        assert reg_write_out = '1' and mem_read_out = '0' and
               rdst_out = "101" and result_out = x"89ABCDEF"
            report "Disabled edge must hold write-back controls and data" severity failure;

        enable <= '1';
        step;
        assert reg_write_out = '1' and mem_read_out = '1' and
               rdst_out = "010" and result_out = x"12345678"
            report "The registered wb_sel bit must select memory write-back" severity failure;

        enable <= '0';
        flush <= '1';
        step;
        check_clear;

        report "m_wb_tb passed" severity note;
        wait;
    end process;
end architecture sim;
