library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.cpu_pkg.ALL;

entity ID_E1 is
    port (
        -- Clock and reset
        clk    : in std_logic;
        rst    : in std_logic;
        enable : in std_logic;
        flush  : in std_logic;

        -- Control Unit output
        control_in : in control_signals_t;

        -- Other enable signals
        imm_en : in std_logic;

        -- Datapath inputs
        temp_reg_en : in std_logic;
        rdst_in    : in std_logic_vector(2 downto 0);
        rsrc1_in   : in std_logic_vector(31 downto 0);
        rsrc2_in   : in std_logic_vector(31 downto 0);
        imm_in     : in std_logic_vector(31 downto 0);
        pcn_in     : in std_logic_vector(11 downto 0);
        rsrc2_addr : in std_logic_vector(2 downto 0);
        swap_dst   : in std_logic;


        control_out : out control_signal_t;
        out_en : out std_logic;
        temp_reg_en_out : out std_logic;
        

    );
end entity ID_E1;