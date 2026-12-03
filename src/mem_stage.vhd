--------------------------------------------------------------------------------
-- Entity: mem_stage
-- Description: Memory-stage request logic and MEM/WB data alignment.
--
-- EX2 selects the effective address and carries it through EX2/MEM. This stage
-- forwards that ready address to fetch_stage's RAM address arbiter. The shared
-- RAM is instantiated at processor_top. On the edge that samples a RAM
-- request, this stage saves matching control/result metadata; the RAM's
-- registered q then supplies load data for that metadata.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity mem_stage is
    port (
        clk             : in  std_logic;
        reset_in        : in  std_logic;

        -- EX2/MEM pipeline-register inputs
        control_in      : in  control_signals_t;
        rdst_in         : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        result_in       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        store_data_in   : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        mem_addr_in     : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- Shared RAM interface; fetch_stage arbitrates the address port
        ram_data_in     : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        m_mem_read      : out std_logic;
        m_mem_write     : out std_logic;
        m_mem_addr      : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        store_data_out  : out std_logic_vector(DATA_WIDTH - 1 downto 0);

        -- MEM/WB stage outputs
        control_out     : out control_signals_t;
        rdst_out        : out std_logic_vector(REG_ADDR_W - 1 downto 0);
        result_out      : out std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
end entity mem_stage;

architecture rtl of mem_stage is
    signal control_reg : control_signals_t := NOP_CTRL;
    signal rdst_reg    : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal result_reg  : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
begin
    -- The RAM request and write data must be stable before the sampling edge.
    m_mem_read     <= control_in.mem_read and not reset_in;
    m_mem_write    <= control_in.mem_write and not reset_in;
    store_data_out <= store_data_in;

    -- EX2 has already selected the address for this memory operation.
    -- Fetch's RAM arbiter selects it over the PC when memory is requested.
    m_mem_addr <= mem_addr_in;

    assert reset_in = '1' or not (control_in.mem_read = '1' and control_in.mem_write = '1')
        report "mem_stage: mem_read and mem_write cannot both be asserted"
        severity failure;

    process(clk, reset_in)
    begin
        if reset_in = '1' then
            control_reg <= NOP_CTRL;
            rdst_reg    <= (others => '0');
            result_reg  <= (others => '0');
        elsif rising_edge(clk) then
            control_reg <= control_in;
            rdst_reg    <= rdst_in;
            result_reg  <= result_in;
        end if;
    end process;

    control_out <= control_reg;
    rdst_out    <= rdst_reg;

    -- ram_data_in changes after the RAM samples this stage's read request.
    -- The registered control_reg keeps that data paired with its load/POP.
    result_out <= ram_data_in when control_reg.mem_read = '1' else result_reg;
end architecture rtl;
