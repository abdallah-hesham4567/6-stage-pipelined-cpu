library ieee;
use ieee.std_logic_1164.all;

entity if_id_tb is
end entity if_id_tb;

architecture sim of if_id_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    signal instruction_in  : std_logic_vector(31 downto 0) := x"8D36C7A5";
    signal fdvalid_in      : std_logic := '1';
    signal instruction_out : std_logic_vector(31 downto 0);
    signal fdvalid_out      : std_logic;
begin
    dut : entity work.IF_ID
        port map (
            clk             => clk,
            rst             => rst,
            flush           => flush,
            enable          => enable,
            instruction_in  => instruction_in,
            FDvalid_in      => fdvalid_in,
            instruction_out => instruction_out,
            FDvalid_out     => fdvalid_out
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
        assert instruction_out = x"00000000" and fdvalid_out = '0'
            report "Reset must clear the instruction and valid bit" severity failure;

        rst <= '0';
        step;
        assert instruction_out = x"8D36C7A5" and fdvalid_out = '1'
            report "Enabled edge must capture the instruction and valid bit" severity failure;

        enable <= '0';
        instruction_in <= x"2468ACE0";
        fdvalid_in <= '0';
        step;
        assert instruction_out = x"8D36C7A5" and fdvalid_out = '1'
            report "Disabled edge must hold the instruction and valid bit" severity failure;

        flush <= '1';
        step;
        assert instruction_out = x"00000000" and fdvalid_out = '0'
            report "Flush must clear the register while disabled" severity failure;

        flush <= '0';
        enable <= '1';
        step;
        assert instruction_out = x"2468ACE0" and fdvalid_out = '0'
            report "An invalid fetch must still capture its input word and valid bit" severity failure;

        report "if_id_tb passed" severity note;
        wait;
    end process;
end architecture sim;
