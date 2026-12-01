--------------------------------------------------------------------------------
-- Entity: interrupt_fsm
-- Description: Unified Reset & Hardware Interrupt FSM (ALM-optimized 3-bit state).
--   * Captures RESET.IN even on a 1-cycle pulse and reads M[0] -> PC.
--   * Synchronizes INTR.IN (2-FF sync + rising-edge detect -> Pending FF).
--   * Blocks interrupt accept on instruction/control boundaries (blk).
--   * Sequences IDLE -> DRAIN -> PUSH -> VEC_RD -> VEC_LD (M[1] -> PC).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity interrupt_fsm is
    port (
        clk               : in  std_logic;
        reset_in          : in  std_logic;
        intr_in           : in  std_logic;
        -- Blocking & pipeline status inputs
        fd_valid_id       : in  std_logic; -- Valid instruction in IF/ID
        two_word_id       : in  std_logic; -- IF/ID holds word 1 of 2-word inst
        br_in_flight      : in  std_logic; -- Branch/Jump/Call/Ret/Rti in ID/E1/E2
        swap_busy         : in  std_logic;
        wait_in           : in  std_logic;
        stop_fetch_decode : in  std_logic; -- Decode decoded RET/RTI/INT/HLT
        halted_in         : in  std_logic; -- CPU halted until reset
        pipe_busy         : in  std_logic; -- valid_E1 | valid_E2 | valid_MEM | valid_WB_ret
        rti_done          : in  std_logic; -- RTI completed in WB (clears in_isr)
        -- Outputs to Fetch & E2/Memory
        intr_accept       : out std_logic; -- 1-cycle pulse on IDLE -> DRAIN
        stop_fetch        : out std_logic; -- Freeze new fetches
        push_en           : out std_logic; -- Push PCn to M[SP], SP <- SP - 1
        save_flags        : out std_logic; -- Save CCR into Shadow_CCR
        vec_rd            : out std_logic; -- Drive RAM addr with vec_addr
        vec_addr          : out std_logic_vector(1 downto 0); -- 00: M[0], 01: M[1]
        pc_load           : out std_logic; -- Load PC <= RAM_out[11:0]
        in_isr_out        : out std_logic  -- Currently servicing an interrupt
    );
end entity interrupt_fsm;

architecture rtl of interrupt_fsm is
    -- 7 states fit cleanly in 3 FFs (sequential binary encoding minimizes FFs/ALMs)
    type fsm_state_t is (
        ST_RST_RD,  -- Put address 0 on RAM for Reset vector
        ST_RST_LD,  -- Load RAM_out[11:0] (M[0]) into PC
        ST_IDLE,    -- Normal operation
        ST_DRAIN,   -- Fetch frozen; waiting for older instructions in flight
        ST_PUSH,    -- Push return PC to M[SP], SP-1, save CCR
        ST_VEC_RD,  -- Put address 1 on RAM for Interrupt vector
        ST_VEC_LD   -- Load RAM_out[11:0] (M[1]) into PC
    );

    signal state_reg, state_next : fsm_state_t := ST_RST_RD;
    signal sync1_reg, sync2_reg  : std_logic := '0';
    signal pending_reg           : std_logic := '0';
    signal in_isr_reg            : std_logic := '0';

    signal intr_edge : std_logic;
    signal blk       : std_logic;
    signal accept_i  : std_logic;
begin
    -- Rising edge detection after 2-FF synchronizer
    intr_edge <= sync1_reg and (not sync2_reg);

    -- Block interrupt acceptance at unsafe boundaries (Report 10.4 + Schematic)
    blk <= (fd_valid_id and two_word_id) or br_in_flight or swap_busy or
           wait_in or stop_fetch_decode or halted_in or in_isr_reg;

    accept_i <= '1' when (state_reg = ST_IDLE and pending_reg = '1' and blk = '0') else '0';

    -- Sequential registers (async reset ensures even a 1-cycle or brief reset pulse is caught)
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            state_reg   <= ST_RST_RD;
            sync1_reg   <= '0';
            sync2_reg   <= '0';
            pending_reg <= '0';
            in_isr_reg  <= '0';
        elsif rising_edge(clk) then
            state_reg <= state_next;

            -- Synchronize INTR.IN
            sync1_reg <= intr_in;
            sync2_reg <= sync1_reg;

            -- Latch pending interrupt; ignore/drop if halted
            if halted_in = '1' then
                pending_reg <= '0';
            elsif accept_i = '1' then
                -- If a new edge arrives on the exact accept cycle, keep pending_reg = '0'
                -- since nested interrupts are disabled anyway (in_isr_reg sets simultaneously)
                pending_reg <= '0';
            elsif intr_edge = '1' then
                pending_reg <= '1';
            end if;

            -- Track active ISR (no nesting)
            if accept_i = '1' then
                in_isr_reg <= '1';
            elsif rti_done = '1' then
                in_isr_reg <= '0';
            end if;
        end if;
    end process;

    -- Combinational next-state and output decode (zero latches: full defaults)
    process(state_reg, reset_in, accept_i, pipe_busy)
    begin
        -- Safe defaults
        state_next <= state_reg;
        stop_fetch <= '0';
        push_en    <= '0';
        save_flags <= '0';
        vec_rd     <= '0';
        vec_addr   <= VEC_RESET;
        pc_load    <= '0';

        case state_reg is
            when ST_RST_RD =>
                stop_fetch <= '1';
                vec_rd     <= '1';
                vec_addr   <= VEC_RESET; -- M[0]
                if reset_in = '0' then
                    state_next <= ST_RST_LD;
                else
                    state_next <= ST_RST_RD;
                end if;

            when ST_RST_LD =>
                stop_fetch <= '1';
                pc_load    <= '1';
                state_next <= ST_IDLE;

            when ST_IDLE =>
                if accept_i = '1' then
                    stop_fetch <= '1';
                    state_next <= ST_DRAIN;
                else
                    state_next <= ST_IDLE;
                end if;

            when ST_DRAIN =>
                stop_fetch <= '1';
                if pipe_busy = '0' then
                    state_next <= ST_PUSH;
                else
                    state_next <= ST_DRAIN;
                end if;

            when ST_PUSH =>
                stop_fetch <= '1';
                push_en    <= '1';
                save_flags <= '1';
                state_next <= ST_VEC_RD;

            when ST_VEC_RD =>
                stop_fetch <= '1';
                vec_rd     <= '1';
                vec_addr   <= VEC_INTR; -- M[1]
                state_next <= ST_VEC_LD;

            when ST_VEC_LD =>
                stop_fetch <= '1';
                pc_load    <= '1';
                state_next <= ST_IDLE;

            when others =>
                stop_fetch <= '1';
                state_next <= ST_RST_RD;
        end case;
    end process;

    intr_accept <= accept_i;
    in_isr_out  <= in_isr_reg;
end architecture rtl;
