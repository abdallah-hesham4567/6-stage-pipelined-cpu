--------------------------------------------------------------------------------
-- Testbench: ram_memory_tb
-- Description: Self-checking testbench for synchronous single-port RAM.
--              Checks writes, registered reads, output hold, and address
--              boundaries. Read and write enables are never asserted together.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity ram_memory_tb is
end entity ram_memory_tb;

architecture sim of ram_memory_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk       : std_logic := '0';
    signal address   : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal data      : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal mem_read  : std_logic := '0';
    signal mem_write : std_logic := '0';
    signal q         : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal sim_done  : boolean := false;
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

    dut : entity work.ram_memory
        port map (
            clk       => clk,
            address   => address,
            data      => data,
            mem_read  => mem_read,
            mem_write => mem_write,
            q         => q
        );

    stim_proc : process
    begin
        report "RAM TEST 1: Write first and last RAM locations" severity note;
        address   <= (others => '0');
        data      <= x"12345678";
        mem_write <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;

        address <= (others => '1');
        data    <= x"89ABCDEF";
        wait until rising_edge(clk);
        wait for 1 ns;
        mem_write <= '0';

        report "RAM TEST 2: Read is synchronous and returns stored data" severity note;
        address  <= (others => '0');
        mem_read <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert q = x"12345678"
            report "FAIL: read at address 0 returned incorrect data"
            severity error;

        report "RAM TEST 3: Output holds until the next enabled read edge" severity note;
        wait until falling_edge(clk);
        address <= (others => '1');
        wait for 1 ns;
        assert q = x"12345678"
            report "FAIL: q changed before the active clock edge"
            severity error;
        wait until rising_edge(clk);
        wait for 1 ns;
        assert q = x"89ABCDEF"
            report "FAIL: read at address 4095 returned incorrect data"
            severity error;

        mem_read <= '0';
        address  <= (others => '0');
        wait until rising_edge(clk);
        wait for 1 ns;
        assert q = x"89ABCDEF"
            report "FAIL: q did not hold while both enables were low"
            severity error;

        report "RAM TEST 4: Write does not change registered read output" severity note;
        address   <= (others => '0');
        data      <= x"FEDCBA98";
        mem_write <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert q = x"89ABCDEF"
            report "FAIL: q changed during a write"
            severity error;

        mem_write <= '0';
        mem_read  <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert q = x"FEDCBA98"
            report "FAIL: updated data was not stored at address 0"
            severity error;

        report "=== ALL RAM MEMORY TESTS PASSED ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
