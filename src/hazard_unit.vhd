--------------------------------------------------------------------------------
-- Entity: hazard_unit
-- Description: Pipeline Hazard Detection Unit (0 FFs, ALM-optimized).
--   Matches the HDU / load-use / Control-hazard schematic tabs:
--   * Load-Use detection: E2 or M load (mem_read & reg_write) matching E1 Rsrc1/Rsrc2
--     when E1 is valid and not in a 2-word Wait slot.
--   * SWAP hold: freezes PC & IF/ID on SWAP phase 0 when not flushed/stalled.
--   * FLUSH: branch_redirect | rti_e2 | halt_e2 (kills F, D, E1).
--   * BUBBLE: flush | load_use_stall | e1_wait (kills E1/E2 control bits).
--   * Note: Halted FF lives in fetch_stage (halted_in) to avoid duplicating FFs.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity hazard_unit is
    port (
        -- E1 (ID/EX1) consumer info
        e1_rsrc1      : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e1_rsrc2      : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e1_wait       : in  std_logic;
        e1_valid      : in  std_logic;

        -- E2 (EX1/EX2) & M (EX2/MEM) load producer info
        e2_rdst       : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e2_mem_read   : in  std_logic;
        e2_reg_write  : in  std_logic;
        m_rdst        : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        m_mem_read    : in  std_logic;
        m_reg_write   : in  std_logic;

        -- Decode / SWAP FSM info
        is_swap_id    : in  std_logic;
        fd_valid_id   : in  std_logic;
        swap_phase    : in  std_logic;
        wait_id       : in  std_logic;

        -- E2 control flow & halt status
        branch_redirect : in std_logic;
        rti_e2        : in  std_logic;
        halt_e2       : in  std_logic; -- Already gated by !kill in E2
        halted_in     : in  std_logic; -- From fetch_stage.halted_out

        -- Hazard control outputs
        stall_out     : out std_logic; -- Freeze D/E1, IF/ID; 1-shot PC-1 replay
        swap_hold_out : out std_logic; -- Freeze PC, IF/ID on SWAP phase 0
        bubble_e1_e2  : out std_logic; -- Kill E1/E2 control signals
        flush_out     : out std_logic; -- Flush F, D, E1
        swap_busy_out : out std_logic; -- SWAP active (blocks interrupt)
        busy_out      : out std_logic  -- wait_id | swap_busy | halted_in
    );
end entity hazard_unit;

architecture rtl of hazard_unit is
    signal e2_load_hit    : std_logic;
    signal m_load_hit     : std_logic;
    signal load_use_raw   : std_logic;
    signal flush_i        : std_logic;
    signal stall_i        : std_logic;
    signal swap_busy_i    : std_logic;
begin
    -- Load-Use hazard comparators (LDD / POP in E2 or M)
    e2_load_hit <= '1' when (e2_mem_read = '1' and e2_reg_write = '1' and
                             (e2_rdst = e1_rsrc1 or e2_rdst = e1_rsrc2)) else '0';

    m_load_hit  <= '1' when (m_mem_read = '1' and m_reg_write = '1' and
                             (m_rdst = e1_rsrc1 or m_rdst = e1_rsrc2)) else '0';

    load_use_raw <= (e2_load_hit or m_load_hit) and e1_valid and (not e1_wait);

    -- Flush priority overrides stall & swap_hold
    flush_i   <= branch_redirect or rti_e2 or halt_e2;
    stall_i   <= (not flush_i) and load_use_raw;

    swap_busy_i <= is_swap_id and fd_valid_id and (not swap_phase);

    stall_out     <= stall_i;
    swap_hold_out <= (not flush_i) and (not load_use_raw) and swap_busy_i;
    bubble_e1_e2  <= flush_i or load_use_raw or e1_wait;
    flush_out     <= flush_i;
    swap_busy_out <= swap_busy_i;
    busy_out      <= wait_id or swap_busy_i or halted_in;
end architecture rtl;
