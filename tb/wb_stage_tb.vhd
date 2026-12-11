--------------------------------------------------------------------------------
-- Testbench: wb_stage_tb
-- Checks ALU/RAM data selection and the register-file write enable/destination.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity wb_stage_tb is
end entity wb_stage_tb;

architecture sim of wb_stage_tb is
    signal control_in     : m_wb_t := (reg_write => '0', wb_sel => '0');
    signal alu_result_in  : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal ram_data_in    : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal rdst_in        : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal reg_write_out  : std_logic;
    signal write_data_out : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal rdst_out       : std_logic_vector(REG_ADDR_W - 1 downto 0);
begin
    dut : entity work.wb_stage
        port map (
            control_in => control_in,
            alu_result_in => alu_result_in,
            ram_data_in => ram_data_in,
            rdst_in => rdst_in,
            reg_write_out => reg_write_out,
            write_data_out => write_data_out,
            rdst_out => rdst_out
        );

    stim_proc : process
    begin
        report "WB T1: select ALU result and forward register write" severity note;
        control_in <= (reg_write => '1', wb_sel => '0');
        alu_result_in <= x"1234ABCD";
        ram_data_in <= x"DEADBEEF";
        rdst_in <= "101";
        wait for 1 ns;
        assert write_data_out = x"1234ABCD" and reg_write_out = '1' and rdst_out = "101"
            report "FAIL WB T1: ALU write-back selection/output incorrect" severity failure;

        report "WB T2: select RAM data for load/pop" severity note;
        control_in <= (reg_write => '1', wb_sel => '1');
        wait for 1 ns;
        assert write_data_out = x"DEADBEEF" and reg_write_out = '1' and rdst_out = "101"
            report "FAIL WB T2: RAM write-back selection/output incorrect" severity failure;

        report "WB T3: disabled register write does not assert write enable" severity note;
        control_in <= (reg_write => '0', wb_sel => '0');
        wait for 1 ns;
        assert write_data_out = x"1234ABCD" and reg_write_out = '0' and rdst_out = "101"
            report "FAIL WB T3: register write enable/data/destination incorrect" severity failure;

        report "=== ALL WB STAGE TESTS PASSED ===" severity note;
        wait;
    end process;
end architecture sim;
