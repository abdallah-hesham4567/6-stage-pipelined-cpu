--------------------------------------------------------------------------------
-- Entity: ram_memory
-- Description: 4096 x 32-bit, single-port synchronous RAM.
--              The registered read data is available after the active clock
--              edge that samples address. Reads and writes are independently
--              enabled by mem_read and mem_write and must never overlap.
--
-- The RAM contents are intentionally not reset. This keeps the memory array
-- eligible for inference into Cyclone V M10K blocks. PROGRAM_FILE loads one
-- eight-digit hex word per line in simulation. MIF_FILE initializes FPGA RAM.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;
-- synthesis translate_off
use std.textio.all;
-- synthesis translate_on

entity ram_memory is
    generic (
        PROGRAM_FILE : string := "";
        MIF_FILE : string := ""
    );
    port (
        clk     : in  std_logic;
        address : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
        data      : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        mem_read  : in  std_logic;
        mem_write : in  std_logic;
        q         : out std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
end entity ram_memory;

architecture rtl of ram_memory is
    type ram_t is array (natural range 0 to (2 ** ADDR_WIDTH) - 1) of
        std_logic_vector(DATA_WIDTH - 1 downto 0);

    -- synthesis translate_off
    impure function load_program(file_name : string) return ram_t is
        file program : text;
        variable row : line;
        variable status : file_open_status;
        variable valid_word : boolean;
        variable digits : string(1 to DATA_WIDTH / 4);
        variable nibble : natural range 0 to 15;
        variable image : ram_t;
        variable address_index : natural := 0;
    begin
        if file_name /= "" then
            image := (others => (others => '0'));
            file_open(status, program, file_name, read_mode);
            assert status = open_ok report "Cannot open RAM program " & file_name severity failure;
            while not endfile(program) loop
                readline(program, row);
                assert address_index < image'length report "RAM program exceeds 4096 words" severity failure;
                read(row, digits, valid_word);
                assert valid_word report "Incomplete hex word at RAM address " &
                    integer'image(address_index) severity failure;
                for index in digits'range loop
                    case digits(index) is
                        when '0' to '9' => nibble := character'pos(digits(index)) - character'pos('0');
                        when 'A' to 'F' => nibble := character'pos(digits(index)) - character'pos('A') + 10;
                        when 'a' to 'f' => nibble := character'pos(digits(index)) - character'pos('a') + 10;
                        when others =>
                            assert false report "Invalid hex digit at RAM address " &
                                integer'image(address_index) severity failure;
                            nibble := 0;
                    end case;
                    image(address_index)(DATA_WIDTH - 4 * index + 3 downto DATA_WIDTH - 4 * index) :=
                        std_logic_vector(to_unsigned(nibble, 4));
                end loop;
                address_index := address_index + 1;
            end loop;
            file_close(program);
        end if;
        return image;
    end function;
    -- synthesis translate_on

    signal ram : ram_t
        -- synthesis translate_off
        := load_program(PROGRAM_FILE)
        -- synthesis translate_on
        ;
    attribute ram_init_file : string;
    attribute ram_init_file of ram : signal is MIF_FILE;
    signal q_reg  : std_logic_vector(DATA_WIDTH - 1 downto 0);
begin
    process(clk)
    begin
        if rising_edge(clk) then
            -- synthesis translate_off
            assert not (mem_read = '1' and mem_write = '1')
                report "ram_memory: mem_read and mem_write cannot both be asserted"
                severity failure;
            -- synthesis translate_on

            -- Independent enables let Quartus infer block RAM and preserve
            -- the read output on writes and on idle clocks.
            if mem_write = '1' and mem_read /= '1' then
                ram(to_integer(unsigned(address))) <= data;
            end if;
            if mem_read = '1' and mem_write /= '1' then
                q_reg <= ram(to_integer(unsigned(address)));
            end if;
        end if;
    end process;

    q <= q_reg;
end architecture rtl;
