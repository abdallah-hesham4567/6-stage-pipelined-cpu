library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.cpu_pkg.ALL;


entity IF_ID is
    port (
        clk : in std_logic;
        rst : in std_logic;

        -- Pipeline controls
        enable : in std_logic;

        -- Fetch stage inputs
        instruction_in : in std_logic_vector(32 downto 0);
        FDvalid_in     : in std_logic;

        -- Decode stage outputs
        instruction_out : out std_logic_vector(32 downto 0);
        FDvalid_out     : out std_logic
    );
end entity IF_ID;

architecture rtl of 


architecture structural of IF_ID is

    signal reg_in  : std_logic_vector(32 downto 0);
    signal reg_out : std_logic_vector(32 downto 0);

begin

    reg_in <= instruction_in & FDvalid_in;

    -- Extract outputs
    instruction_out <= reg_out(32 downto 1);
    FDvalid_out     <= reg_out(0);

    -- Generic register instance
    REG_IF_ID : entity work.generic_reg
        generic map (
            WIDTH => 33
        )
        port map (
            clk    => clk,
            rst    => rst,
            en => enable,
            flush  => flush,
            d      => reg_in,
            q      => reg_out
        );

end architecture structural;