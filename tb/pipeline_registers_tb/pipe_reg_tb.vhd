library ieee;
use ieee.std_logic_1164.all;

entity pipe_reg_tb is
end entity pipe_reg_tb;

architecture sim of pipe_reg_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    signal d : std_logic_vector(8 downto 0) := "101101001";
    signal q : std_logic_vector(8 downto 0);
begin
    dut : entity work.pipe_reg
        generic map (WIDTH => 9)
        port map (
            clk   => clk,
            rst   => rst,
            flush => flush,
            en    => enable,
            d     => d,
            q     => q
        );

    stimulus : process
        procedure step is
        begin
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
            clk <= '0';
        end procedure;
    begin
        rst <= '1';
        enable <= '1';
        step;
        assert q = "000000000" report "Reset must override enable" severity failure;

        rst <= '0';
        step;
        assert q = "101101001" report "Enabled edge must capture the 9-bit input" severity failure;

        d <= "010010110";
        wait for 1 ns;
        assert q = "101101001" report "Input changes between edges must not reach q" severity failure;

        enable <= '0';
        step;
        assert q = "101101001" report "Disabled edge must hold q" severity failure;

        flush <= '1';
        step;
        assert q = "000000000" report "Flush must clear q while disabled" severity failure;

        flush <= '0';
        enable <= '1';
        step;
        assert q = "010010110" report "Capture must resume after flush" severity failure;

        report "pipe_reg_tb passed" severity note;
        wait;
    end process;
end architecture sim;
