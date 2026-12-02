--------------------------------------------------------------------------------
-- Entity: ram_memory
-- Description: 4096 x 32-bit, single-port synchronous RAM.
--              The registered read data is available after the active clock
--              edge that samples address. Reads and writes are independently
--              enabled by mem_read and mem_write and must never overlap.
--
-- The RAM contents are intentionally not reset. This keeps the memory array
-- eligible for inference into Cyclone V M10K blocks. Initialize program/data
-- contents through the FPGA memory initialization file or the simulation
-- environment when the top-level memory-loading path is added.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity ram_memory is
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
    type ram_t is array (0 to (2 ** ADDR_WIDTH) - 1) of
        std_logic_vector(DATA_WIDTH - 1 downto 0);

    signal ram    : ram_t;
    signal q_reg  : std_logic_vector(DATA_WIDTH - 1 downto 0);
begin
    process(clk)
        variable word_addr : natural range 0 to (2 ** ADDR_WIDTH) - 1;
    begin
        if rising_edge(clk) then
            word_addr := to_integer(unsigned(address));
            assert not (mem_read = '1' and mem_write = '1')
                report "ram_memory: mem_read and mem_write cannot both be asserted"
                severity failure;

            if mem_read = '1' and mem_write = '1' then
                null;
            elsif mem_write = '1' then
                ram(word_addr) <= data;
            elsif mem_read = '1' then
                q_reg <= ram(word_addr);
            end if;
        end if;
    end process;

    q <= q_reg;
end architecture rtl;
