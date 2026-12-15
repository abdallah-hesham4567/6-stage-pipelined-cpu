library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity processor_de1_soc is
    generic (
        PROGRAM_FILE  : string := "";
        RAM_INIT_FILE : string := "";
        DYNAMIC_BRANCH_PREDICTION : boolean := false
    );
    port (
        CLOCK_50 : in  std_logic;
        KEY      : in  std_logic_vector(1 downto 0);
        SW       : in  std_logic_vector(9 downto 0);
        LEDR     : out std_logic_vector(9 downto 0);
        HEX0     : out std_logic_vector(6 downto 0);
        HEX1     : out std_logic_vector(6 downto 0);
        HEX2     : out std_logic_vector(6 downto 0);
        HEX3     : out std_logic_vector(6 downto 0);
        HEX4     : out std_logic_vector(6 downto 0);
        HEX5     : out std_logic_vector(6 downto 0)
    );
end entity processor_de1_soc;

architecture rtl of processor_de1_soc is
    subtype segments_t is std_logic_vector(6 downto 0);
    signal cpu_input, cpu_output : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal r0_low, r1_low, r2_low : std_logic_vector(7 downto 0);
    signal reset_sync : std_logic_vector(1 downto 0) := (others => '1');
    signal interrupt_request : std_logic;

    -- Active-low outputs, ordered g through a from bit 6 to bit 0.
    function hex_segments(digit : std_logic_vector(3 downto 0)) return segments_t is
    begin
        case digit is
            when x"0" => return "1000000";
            when x"1" => return "1111001";
            when x"2" => return "0100100";
            when x"3" => return "0110000";
            when x"4" => return "0011001";
            when x"5" => return "0010010";
            when x"6" => return "0000010";
            when x"7" => return "1111000";
            when x"8" => return "0000000";
            when x"9" => return "0010000";
            when x"A" => return "0001000";
            when x"B" => return "0000011";
            when x"C" => return "1000110";
            when x"D" => return "0100001";
            when x"E" => return "0000110";
            when x"F" => return "0001110";
            when others => return "1111111";
        end case;
    end function;
begin
    -- Assert reset on a KEY0 press and release it on the CPU clock.
    process (CLOCK_50, KEY)
    begin
        if KEY(0) = '0' then
            reset_sync <= (others => '1');
        elsif rising_edge(CLOCK_50) then
            reset_sync <= reset_sync(0) & '0';
        end if;
    end process;

    cpu_input <= std_logic_vector(resize(unsigned(SW), DATA_WIDTH));
    LEDR <= cpu_output(LEDR'range);
    interrupt_request <= not KEY(1);

    u_cpu : entity work.processor_top
        generic map (
            PROGRAM_FILE => PROGRAM_FILE, RAM_INIT_FILE => RAM_INIT_FILE,
            DYNAMIC_BRANCH_PREDICTION => DYNAMIC_BRANCH_PREDICTION
        )
        port map (
            clk => CLOCK_50, reset_in => reset_sync(1), intr_in => interrupt_request,
            in_port => cpu_input, out_port => cpu_output,
            r0_low => r0_low, r1_low => r1_low, r2_low => r2_low
        );

    HEX0 <= hex_segments(r0_low(3 downto 0));
    HEX1 <= hex_segments(r0_low(7 downto 4));
    HEX2 <= hex_segments(r1_low(3 downto 0));
    HEX3 <= hex_segments(r1_low(7 downto 4));
    HEX4 <= hex_segments(r2_low(3 downto 0));
    HEX5 <= hex_segments(r2_low(7 downto 4));
end architecture rtl;
