--------------------------------------------------------------------------------
-- Entity: swap_fsm
-- Description: 1-Flip-Flop Hardware SWAP Sequencer in Decode (ID) Stage.
--   * Sequences OP_SWAP into 2 micro-ops:
--       - swap_phase = '0': Issue micro-op 1 (Temp T <= R[Rdst], R[Rdst] <= R[Rsrc])
--       - swap_phase = '1': Issue micro-op 2 (R[Rsrc] <= Temp T)
--   * Resets immediately to '0' on RESET.IN or FLUSH.
--   * Holds current phase while stall_in = '1' (e.g., Load-Use stall in E1).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity swap_fsm is
    port (
        clk            : in  std_logic;
        reset_in       : in  std_logic;
        is_swap        : in  std_logic;
        fd_valid       : in  std_logic;
        stall_in       : in  std_logic;
        flush_in       : in  std_logic;
        swap_phase_out : out std_logic
    );
end entity swap_fsm;

architecture rtl of swap_fsm is
    signal swap_phase_reg : std_logic := '0';
begin
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            swap_phase_reg <= '0';
        elsif rising_edge(clk) then
            if flush_in = '1' then
                swap_phase_reg <= '0';
            elsif stall_in = '0' then
                if (is_swap = '1' and fd_valid = '1') then
                    swap_phase_reg <= not swap_phase_reg;
                else
                    swap_phase_reg <= '0';
                end if;
            end if;
        end if;
    end process;

    swap_phase_out <= swap_phase_reg;
end architecture rtl;
