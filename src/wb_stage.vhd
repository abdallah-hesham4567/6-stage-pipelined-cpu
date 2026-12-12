--------------------------------------------------------------------------------
-- Entity: wb_stage
-- Description: Combinational register-file write-back selection.
--   wb_sel = 0 selects the ALU result; wb_sel = 1 selects shared RAM data.
--   The control and destination are forwarded to the register-file write port.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity wb_stage is
    port (
        control_in    : in  m_wb_t;
        alu_result_in : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        ram_data_in   : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        rdst_in       : in  std_logic_vector(REG_ADDR_W - 1 downto 0);

        reg_write_out : out std_logic;
        write_data_out: out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rdst_out      : out std_logic_vector(REG_ADDR_W - 1 downto 0)
    );
end entity wb_stage;

architecture rtl of wb_stage is
begin
    write_data_out <= ram_data_in when control_in.wb_sel = '1' else alu_result_in;
    reg_write_out  <= control_in.reg_write;
    rdst_out       <= rdst_in;
end architecture rtl;
