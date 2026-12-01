--------------------------------------------------------------------------------
-- Entity: forwarding_unit
-- Description: Execute-1 (E1) Data Forwarding Unit (0 FFs, ALM-optimized).
--   * 6 x 3-bit comparators comparing E1 Rsrc1/Rsrc2 against Rdst in E2, M, WB.
--   * Priority: Youngest producer wins (E2 > M > WB > Register File).
--   * Never forwards from E2/M when mem_read = '1' (loads stall until WB).
--   * Output encoding: 00 = RF, 01 = E1/E2 Result, 10 = E2/M Result, 11 = M/WB.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity forwarding_unit is
    port (
        e1_rsrc1     : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e1_rsrc2     : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e2_rdst      : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e2_reg_write : in  std_logic;
        e2_mem_read  : in  std_logic;
        m_rdst       : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        m_reg_write  : in  std_logic;
        m_mem_read   : in  std_logic;
        wb_rdst      : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        wb_reg_write : in  std_logic;
        fwd_a_sel    : out std_logic_vector(1 downto 0);
        fwd_b_sel    : out std_logic_vector(1 downto 0)
    );
end entity forwarding_unit;

architecture rtl of forwarding_unit is
    signal e2_fwd_ok : std_logic;
    signal m_fwd_ok  : std_logic;
begin
    -- Shared enable signals across both A and B comparators (saves LUTs)
    e2_fwd_ok <= e2_reg_write and (not e2_mem_read);
    m_fwd_ok  <= m_reg_write  and (not m_mem_read);

    -- Operand A (Rsrc1) forwarding priority: E2 > M > WB > RF
    fwd_a_sel <= "01" when (e2_fwd_ok = '1' and e2_rdst = e1_rsrc1) else
                 "10" when (m_fwd_ok  = '1' and m_rdst  = e1_rsrc1) else
                 "11" when (wb_reg_write = '1' and wb_rdst = e1_rsrc1) else
                 "00";

    -- Operand B (Rsrc2) forwarding priority: E2 > M > WB > RF
    fwd_b_sel <= "01" when (e2_fwd_ok = '1' and e2_rdst = e1_rsrc2) else
                 "10" when (m_fwd_ok  = '1' and m_rdst  = e1_rsrc2) else
                 "11" when (wb_reg_write = '1' and wb_rdst = e1_rsrc2) else
                 "00";
end architecture rtl;
