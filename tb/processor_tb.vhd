library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity processor_tb is
    generic (
        PROGRAM_FILE : string := "sim/processor_program.hex";
        DYNAMIC_BRANCH_PREDICTION : boolean := false
    );
end entity processor_tb;

architecture simulation of processor_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    subtype word_t is std_logic_vector(DATA_WIDTH - 1 downto 0);
    type output_sequence_t is array (natural range <>) of word_t;
    constant EXPECTED : output_sequence_t := (
        x"7FFFFFFC", x"0000000E", x"00000003", x"00000011",
        x"00000012", x"00000013", x"00000101", x"0000000B",
        x"0000FFFF", x"00000013", x"00000101", x"00000005"
    );

    signal clk, reset_in, intr_in : std_logic := '0';
    signal in_port : word_t := x"0000000B";
    signal out_port : word_t;
    signal finished : boolean := false;
begin
    clk <= not clk after CLOCK_PERIOD / 2 when not finished else '0';

    dut : entity work.processor_top
        generic map (
            PROGRAM_FILE => PROGRAM_FILE,
            DYNAMIC_BRANCH_PREDICTION => DYNAMIC_BRANCH_PREDICTION
        )
        port map (
            clk => clk, reset_in => reset_in, intr_in => intr_in,
            in_port => in_port, out_port => out_port,
            r0_low => open, r1_low => open, r2_low => open
        );

    process
        procedure expect_output(expected_word : word_t; checkpoint : natural) is
        begin
            wait on out_port for 100 * CLOCK_PERIOD;
            assert out_port'event report "Timed out at OUT checkpoint " & integer'image(checkpoint)
                severity failure;
            assert out_port = expected_word report "Wrong value at OUT checkpoint " &
                integer'image(checkpoint) severity failure;
        end procedure;
    begin
        reset_in <= '1';
        wait for 2 * CLOCK_PERIOD;
        reset_in <= '0';
        wait for 1 ns;

        for index in EXPECTED'range loop
            expect_output(EXPECTED(index), index);
            if index = 9 then
                intr_in <= '1';
                wait for CLOCK_PERIOD;
                intr_in <= '0';
            end if;
        end loop;

        wait on out_port for 15 * CLOCK_PERIOD;
        assert not out_port'event report "An instruction executed after HLT" severity failure;
        intr_in <= '1';
        wait for CLOCK_PERIOD;
        intr_in <= '0';
        wait on out_port for 15 * CLOCK_PERIOD;
        assert not out_port'event report "Hardware interrupt escaped HLT" severity failure;

        reset_in <= '1';
        wait for 2 * CLOCK_PERIOD;
        assert out_port = x"00000000" report "Reset did not clear OUT.PORT" severity failure;
        reset_in <= '0';
        expect_output(EXPECTED(EXPECTED'low), 0);

        report "Full processor test passed" severity note;
        finished <= true;
        wait;
    end process;
end architecture simulation;
