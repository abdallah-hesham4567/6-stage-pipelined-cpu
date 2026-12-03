library ieee;
use ieee.std_logic_1164.all;

-- IF/ID stores one 32-bit RAM word and its valid bit.
entity IF_ID is
    port (
        clk : in std_logic;
        rst : in std_logic;
        enable : in std_logic;
        flush : in std_logic;

        instruction_in : in std_logic_vector(31 downto 0);
        FDvalid_in     : in std_logic;

        instruction_out : out std_logic_vector(31 downto 0);
        FDvalid_out     : out std_logic
    );
end entity IF_ID;

architecture structural of IF_ID is
    signal reg_in  : std_logic_vector(32 downto 0);
    signal reg_out : std_logic_vector(32 downto 0);
begin
    reg_in <= instruction_in & FDvalid_in;

    IF_ID_REG : entity work.pipe_reg
        generic map (WIDTH => 33)
        port map (
            clk => clk, rst => rst, en => enable, flush => flush,
            d => reg_in, q => reg_out
        );

    instruction_out <= reg_out(32 downto 1);
    FDvalid_out     <= reg_out(0);
end architecture structural;
