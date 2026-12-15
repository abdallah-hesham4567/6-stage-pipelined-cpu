--------------------------------------------------------------------------------
-- Testbench: register_file_tb
-- Description: Tests reset, dual asynchronous reads, synchronous writes,
--              write enable, and the general-purpose nature of R0.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity register_file_tb is
end entity register_file_tb;

architecture sim of register_file_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk        : std_logic := '0';
    signal reset_in   : std_logic := '0';
    signal rsrc1_addr : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal rsrc2_addr : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal rsrc1_data : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal rsrc2_data : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal rdst_addr  : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal write_data : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal reg_write  : std_logic := '0';
    signal sim_done   : boolean := false;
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

    dut : entity work.register_file
        port map (
            clk        => clk,
            reset_in   => reset_in,
            rsrc1_addr => rsrc1_addr,
            rsrc2_addr => rsrc2_addr,
            rsrc1_data => rsrc1_data,
            rsrc2_data => rsrc2_data,
            rdst_addr  => rdst_addr,
            write_data => write_data,
            reg_write  => reg_write,
            r0_low => open, r1_low => open, r2_low => open
        );

    stim_proc : process
    begin
        reset_in <= '1';
        wait for 1 ns;
        assert rsrc1_data = x"00000000" and rsrc2_data = x"00000000"
            report "FAIL reset: registers must clear to zero" severity error;
        reset_in <= '0';

        rdst_addr <= "011";
        write_data <= x"12345678";
        reg_write <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        reg_write <= '0';

        rsrc1_addr <= "011";
        rsrc2_addr <= "011";
        wait for 1 ns;
        assert rsrc1_data = x"12345678" and rsrc2_data = x"12345678"
            report "FAIL dual read: both ports must read the selected register" severity error;

        rdst_addr <= "101";
        write_data <= x"89ABCDEF";
        reg_write <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        reg_write <= '0';

        rsrc1_addr <= "011";
        rsrc2_addr <= "101";
        wait for 1 ns;
        assert rsrc1_data = x"12345678" and rsrc2_data = x"89ABCDEF"
            report "FAIL independent reads: ports must address different registers" severity error;

        rdst_addr <= "011";
        write_data <= x"FFFFFFFF";
        reg_write <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert rsrc1_data = x"12345678"
            report "FAIL write enable: disabled writes must not change a register" severity error;

        rdst_addr <= "000";
        write_data <= x"ABCDEF01";
        reg_write <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        reg_write <= '0';
        rsrc1_addr <= "000";
        wait for 1 ns;
        assert rsrc1_data = x"ABCDEF01"
            report "FAIL R0: R0 is a writable general-purpose register" severity error;

        reset_in <= '1';
        rsrc1_addr <= "011";
        rsrc2_addr <= "101";
        wait for 1 ns;
        assert rsrc1_data = x"00000000" and rsrc2_data = x"00000000"
            report "FAIL asynchronous reset: all written registers must clear immediately" severity error;

        report "=== ALL REGISTER FILE TESTS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
