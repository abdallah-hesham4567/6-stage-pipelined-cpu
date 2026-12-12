--------------------------------------------------------------------------------
-- Entity: register_file
-- Description: Eight 32-bit general-purpose registers with two asynchronous
--              read ports and one synchronous write port.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity register_file is
    port (
        clk        : in  std_logic;
        reset_in   : in  std_logic;
        rsrc1_addr : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc2_addr : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc1_data : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rsrc2_data : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rdst_addr  : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        write_data : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        reg_write  : in  std_logic
    );
end entity register_file;

architecture rtl of register_file is
    type register_array_t is array (natural range 0 to (2 ** REG_ADDR_W) - 1) of
        std_logic_vector(DATA_WIDTH - 1 downto 0);

    signal registers : register_array_t := (others => (others => '0'));
begin
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            registers <= (others => (others => '0'));
        elsif rising_edge(clk) then
            if reg_write = '1' then
                registers(to_integer(unsigned(rdst_addr))) <= write_data;
            end if;
        end if;
    end process;

    rsrc1_data <= registers(to_integer(unsigned(rsrc1_addr)));
    rsrc2_data <= registers(to_integer(unsigned(rsrc2_addr)));
end architecture rtl;
