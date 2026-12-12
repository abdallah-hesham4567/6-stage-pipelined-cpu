--------------------------------------------------------------------------------
-- Entity: mem_stage
-- Description: Combinational memory-stage request and MEM/WB input logic.
--
-- EX2 selects the effective address and carries it through EX2/MEM. This stage
-- forwards that address to fetch_stage's RAM arbiter and selects PCn or
-- StoreData for RAM writes. Data and WB controls pass combinationally to the
-- external MEM/WB pipeline register. The shared RAM is instantiated at
-- processor_top; its q output goes directly to WB.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity mem_stage is
    port (
        -- EX2/MEM pipeline-register outputs
        control_in      : in  e2_m_t;
        rdst_in         : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        result_in       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        store_data_in   : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        mem_addr_in     : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
        pcn_in          : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- Shared RAM request interface; fetch_stage arbitrates the address port
        m_mem_read      : out std_logic;
        m_mem_write     : out std_logic;
        m_mem_addr      : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        store_data_out  : out std_logic_vector(DATA_WIDTH - 1 downto 0);

        -- Combinational D inputs to the external MEM/WB pipeline register
        control_out     : out m_wb_t;
        rdst_out        : out std_logic_vector(REG_ADDR_W - 1 downto 0);
        result_out      : out std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
end entity mem_stage;

architecture rtl of mem_stage is
begin
    -- The pipeline registers inject a bubble on reset/flush, so this
    -- combinational stage has no reset input or state to clear.
    m_mem_read     <= control_in.mem_read;
    m_mem_write    <= control_in.mem_write;
    store_data_out <= std_logic_vector(resize(unsigned(pcn_in), DATA_WIDTH))
                      when control_in.SelPcn = '1' else store_data_in;

    -- EX2 has already selected the address for this memory operation.
    -- Fetch's RAM arbiter selects it over the PC when memory is requested.
    m_mem_addr <= mem_addr_in;

    assert not (control_in.mem_read = '1' and control_in.mem_write = '1')
        report "mem_stage: mem_read and mem_write cannot both be asserted"
        severity failure;

    -- e2_m_t contains the memory controls too; MEM/WB carries only these WB fields.
    control_out <= (
        reg_write => control_in.reg_write,
        wb_sel    => control_in.wb_sel
    );
    rdst_out   <= rdst_in;
    result_out <= result_in;
end architecture rtl;
