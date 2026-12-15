library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity branch_prediction_tb is
    generic (
        PROGRAM_FILE : string := "build/branch_prediction_program.hex";
        DYNAMIC_BRANCH_PREDICTION : boolean := false
    );
end entity branch_prediction_tb;

architecture simulation of branch_prediction_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    type natural_sequence_t is array (natural range <>) of natural;
    constant INPUTS : natural_sequence_t := (0, 0, 0, 1, 1, 1, 1, 0, 0, 0);
    constant EXPECTED : natural_sequence_t := (257, 258, 259, 4, 5, 6, 7, 264, 265, 266, 4, 6);
    constant ISR_OUTPUT : std_logic_vector(DATA_WIDTH - 1 downto 0) := x"00000200";

    signal clk, reset_in, intr_in : std_logic := '0';
    signal in_port, out_port : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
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
        variable interrupt_seen : boolean := false;
    begin
        reset_in <= '1';
        wait for 2 * CLOCK_PERIOD;
        reset_in <= '0';

        for index in EXPECTED'range loop
            if index < INPUTS'length then
                in_port <= std_logic_vector(to_unsigned(INPUTS(index), DATA_WIDTH));
            end if;

            wait on out_port for 100 * CLOCK_PERIOD;
            if out_port'event and out_port = ISR_OUTPUT then
                assert index = 3 and not interrupt_seen
                    report "Unexpected interrupt checkpoint" severity failure;
                interrupt_seen := true;
                wait on out_port for 100 * CLOCK_PERIOD;
            end if;

            assert out_port'event
                report "Timed out at branch checkpoint " & integer'image(index) severity failure;
            assert out_port = std_logic_vector(to_unsigned(EXPECTED(index), DATA_WIDTH))
                report "Wrong output at branch checkpoint " & integer'image(index) severity failure;
        end loop;

        assert interrupt_seen report "Interrupt did not complete" severity failure;
        wait on out_port for 15 * CLOCK_PERIOD;
        assert not out_port'event report "Unexpected output after branch test" severity failure;
        report "Branch prediction test passed" severity note;
        finished <= true;
        wait;
    end process;
end architecture simulation;
