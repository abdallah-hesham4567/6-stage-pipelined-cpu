--------------------------------------------------------------------------------
-- Entity: fetch_stage
-- Description: Fetch Stage + PC Datapath + RAM Address Arbiter + Clocked IF/ID
--              Register (7-cycle pipeline alignment) + Integrated Reset/Interrupt FSM.
--
-- ALM Optimization Notes:
--   * Uses a single 12-bit PC adder (+1 / -1) instead of separate +/- units
--     or duplicate PC shadow registers.
--   * Merges Reset vector read (M[0]) and Interrupt vector read (M[1]) into one
--     3-bit FSM.
--   * Uses 1-shot replay on stall/swap_hold when FDvalid_ram = '1' so PC never
--     double-decrements across multi-cycle stalls.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity fetch_stage is
    generic (DYNAMIC_BRANCH_PREDICTION : boolean := false);
    port (
        clk               : in  std_logic;
        reset_in          : in  std_logic;
        intr_in           : in  std_logic;

        -- Memory Stage & RAM interface
        ram_data_in       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        m_mem_read        : in  std_logic;
        m_mem_write       : in  std_logic;
        m_mem_addr        : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
        mem_addr_out      : out std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- Hazard / Decode / Execute-2 / Write-Back control inputs
        stall_in          : in  std_logic; -- Load-use stall (holds D/E1 & IF/ID)
        swap_hold_in      : in  std_logic; -- SWAP step 1 hold (holds IF/ID)
        swap_busy_in      : in  std_logic; -- SWAP active in Decode
        wait_in           : in  std_logic; -- 2-word instruction wait active
        decode_stop_fetch : in  std_logic; -- RET/RTI/INT/HLT decoded in ID
        br_in_flight      : in  std_logic; -- Branch/Jump/Call/Ret/Rti in ID/E1/E2
        branch_redirect   : in  std_logic; -- Correct the next PC after E2 resolution
        redirect_target   : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
        halt_e2           : in  std_logic; -- Non-killed HLT in E2
        wb_pc_load        : in  std_logic; -- RET/RTI PC restore in WB
        sw_vec_rd         : in  std_logic; -- Software INT vector read request
        sw_vec_idx        : in  std_logic; -- 0 -> M[2], 1 -> M[3]
        pipe_busy         : in  std_logic; -- E1/E2/MEM/(RET in WB) non-empty
        rti_done          : in  std_logic; -- RTI finished in WB

        -- Pipeline outputs to Decode (IF/ID) & System
        if_id_inst        : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        if_id_fdvalid     : out std_logic;
        if_id_pcn         : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        pc_out            : out std_logic_vector(ADDR_WIDTH - 1 downto 0); -- Current PC (and return PC for INTR)
        halted_out        : out std_logic;

        -- Interrupt FSM outputs to E2 / CCR / SP
        intr_push_en      : out std_logic;
        intr_save_flags   : out std_logic;
        intr_in_isr       : out std_logic;
        ram_read_out      : out std_logic;

        -- Conditional branch resolution trains Fetch. The prediction bit
        -- accompanies the branch operand through IF/ID.
        train_branch      : in  std_logic := '0';
        train_taken       : in  std_logic := '0';
        train_pcn         : in  std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
        if_id_pred_taken  : out std_logic
    );
end entity fetch_stage;

architecture rtl of fetch_stage is
    signal pc_reg            : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal pc_next           : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal pc_adder_out      : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal replay_ram_word   : std_logic;
    signal pc_delta          : signed(ADDR_WIDTH - 1 downto 0);

    -- Pipeline tracking between RAM and IF/ID (1-cycle synchronous RAM output stage)
    signal fdvalid_ram_reg   : std_logic := '0';
    signal fdvalid_ram_next  : std_logic;

    -- Clocked IF/ID registers (7-cycle pipeline)
    signal if_id_inst_reg    : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal if_id_fdvalid_reg : std_logic := '0';
    signal if_id_pcn_reg     : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal if_id_en          : std_logic;

    -- Halt latch (set by HLT in E2 until RESET.IN) & SW StopFetch latch (RET/RTI/INT until WB/flush)
    signal halted_reg        : std_logic := '0';
    signal sw_stop_fetch_reg : std_logic := '0';

    -- Control & Interrupt FSM signals
    signal mem_busy          : std_logic;
    signal flush_ctrl        : std_logic;
    signal hold_if_id        : std_logic;
    signal any_stop_fetch    : std_logic;
    signal any_pc_load       : std_logic;
    signal any_vec_rd        : std_logic;
    signal any_vec_addr      : std_logic_vector(1 downto 0);

    signal intr_accept       : std_logic;
    signal fsm_stop_fetch    : std_logic;
    signal fsm_vec_rd        : std_logic;
    signal fsm_vec_addr      : std_logic_vector(1 downto 0);
    signal fsm_pc_load       : std_logic;
    signal stop_fetch_comb   : std_logic;
    signal br_blk_comb       : std_logic;
    signal halted_blk_comb   : std_logic;
    signal predict_taken     : std_logic;
begin
    -- Structural / hazard status combinations
    mem_busy        <= m_mem_read or m_mem_write;
    flush_ctrl      <= branch_redirect or halt_e2;
    hold_if_id      <= stall_in or swap_hold_in;
    stop_fetch_comb <= decode_stop_fetch or sw_stop_fetch_reg;
    br_blk_comb     <= br_in_flight or branch_redirect or stall_in;
    halted_blk_comb <= halted_reg or halt_e2;

    -- Interrupt & Reset FSM instance
    u_interrupt_fsm : entity work.interrupt_fsm
        port map (
            clk               => clk,
            reset_in          => reset_in,
            intr_in           => intr_in,
            fd_valid_id       => if_id_fdvalid_reg,
            two_word_id       => if_id_inst_reg(31),
            br_in_flight      => br_blk_comb,
            swap_busy         => swap_busy_in,
            wait_in           => wait_in,
            stop_fetch_decode => stop_fetch_comb,
            halted_in         => halted_blk_comb,
            pipe_busy         => pipe_busy,
            rti_done          => rti_done,
            intr_accept       => intr_accept,
            stop_fetch        => fsm_stop_fetch,
            push_en           => intr_push_en,
            save_flags        => intr_save_flags,
            vec_rd            => fsm_vec_rd,
            vec_addr          => fsm_vec_addr,
            pc_load           => fsm_pc_load,
            in_isr_out        => intr_in_isr
        );

    -- Combine Reset/Interrupt vector read with software INT vector read
    any_vec_rd <= fsm_vec_rd or sw_vec_rd;
    any_vec_addr <= fsm_vec_addr when fsm_vec_rd = '1' else
                    ('1' & sw_vec_idx); -- "10" for INT 0 (M[2]), "11" for INT 1 (M[3])

    any_pc_load    <= fsm_pc_load or wb_pc_load;
    any_stop_fetch <= fsm_stop_fetch or stop_fetch_comb or halted_reg;

    dynamic_prediction : if DYNAMIC_BRANCH_PREDICTION generate
        subtype counter_t is unsigned(1 downto 0);
        -- Index by the low four bits of PC after the operand word.
        type counter_table_t is array (0 to 15) of counter_t;
        type branch_kind_t is (NOT_BRANCH, CONDITIONAL_BRANCH, UNCONDITIONAL_BRANCH);
        signal counters          : counter_table_t;
        signal pending_branch    : branch_kind_t;
        signal operand_pending   : std_logic;
        signal accept_fetch_word : std_logic;
    begin
        accept_fetch_word <= fdvalid_ram_reg and not hold_if_id and
                             not any_stop_fetch and not intr_accept and
                             not flush_ctrl and not any_pc_load;

        -- While the operand is on RAM's output, pc_reg still holds the
        -- sequential address after both words, even if MEM now owns RAM.
        predict_taken <= '1' when accept_fetch_word = '1' and operand_pending = '1' and
            (pending_branch = UNCONDITIONAL_BRANCH or
             (pending_branch = CONDITIONAL_BRANCH and
              counters(to_integer(unsigned(pc_reg(3 downto 0))))(1) = '1')) else '0';

        process(clk, reset_in)
        begin
            if reset_in = '1' then
                pending_branch <= NOT_BRANCH;
                operand_pending <= '0';
                if_id_pred_taken <= '0';
            elsif rising_edge(clk) then
                if flush_ctrl = '1' or any_pc_load = '1' then
                    pending_branch <= NOT_BRANCH;
                    operand_pending <= '0';
                    if_id_pred_taken <= '0';
                elsif if_id_en = '1' then
                    if_id_pred_taken <= predict_taken;
                    if accept_fetch_word = '1' then
                        pending_branch <= NOT_BRANCH;
                        operand_pending <= '0';
                        if operand_pending = '0' then
                            operand_pending <= ram_data_in(31);
                            case ram_data_in(31 downto 26) is
                                when OP_JZ | OP_JN | OP_JC =>
                                    pending_branch <= CONDITIONAL_BRANCH;
                                when OP_JMP | OP_CALL =>
                                    pending_branch <= UNCONDITIONAL_BRANCH;
                                when others =>
                                    null;
                            end case;
                        end if;
                    end if;
                end if;
            end if;
        end process;

        process(clk, reset_in)
            variable index : natural range counters'range;
        begin
            if reset_in = '1' then
                counters <= (others => "01");
            elsif rising_edge(clk) then
                if train_branch = '1' then
                    index := to_integer(unsigned(train_pcn(3 downto 0)));
                    if train_taken = '1' and counters(index) < "11" then
                        counters(index) <= counters(index) + 1;
                    elsif train_taken = '0' and counters(index) > "00" then
                        counters(index) <= counters(index) - 1;
                    end if;
                end if;
            end if;
        end process;
    end generate dynamic_prediction;

    static_prediction : if not DYNAMIC_BRANCH_PREDICTION generate
        predict_taken <= '0';
        if_id_pred_taken <= '0';
    end generate static_prediction;

    -- RAM Address Mux (Priority: M-stage > Vector Read > PC)
    mem_addr_out <= m_mem_addr when mem_busy = '1' else
                    ("0000000000" & any_vec_addr) when any_vec_rd = '1' else
                    pc_reg;

    -- IF/ID drains on interrupt accept. Replay an unissued RAM response if it
    -- needs a second word or would stop fetch before interrupt entry.
    replay_ram_word <= '1' when fdvalid_ram_reg = '1' and
        (ram_data_in(31) = '1' or ram_data_in(31 downto 26) = OP_HLT or
         ram_data_in(31 downto 26) = OP_RET or ram_data_in(31 downto 26) = OP_RTI or
         ram_data_in(31 downto 26) = OP_INT) else '0';

    pc_delta <= to_signed(-1, ADDR_WIDTH) when
        (intr_accept = '1' and replay_ram_word = '1') or
        (hold_if_id = '1' and fdvalid_ram_reg = '1') else
        to_signed(1, ADDR_WIDTH);

    pc_adder_out <= std_logic_vector(unsigned(pc_reg) + unsigned(pc_delta));

    -- Next PC & FDvalid_ram logic (Priority order prevents hazards/races)
    process(reset_in, any_pc_load, ram_data_in, branch_redirect, redirect_target,
            halt_e2, intr_accept, any_stop_fetch, hold_if_id, mem_busy,
            pc_reg, pc_adder_out, fdvalid_ram_reg, replay_ram_word, predict_taken)
    begin
        -- Defaults
        pc_next          <= pc_reg;
        fdvalid_ram_next <= '0';

        if reset_in = '1' then
            -- Reset FSM forces address 0 onto RAM; keep PC stable until ST_RST_LD
            pc_next          <= (others => '0');
            fdvalid_ram_next <= '0';
        elsif any_pc_load = '1' then
            -- Load target PC from RAM output (Reset M[0], INTR M[1], RET/RTI, INT M[2/3])
            pc_next          <= ram_data_in(ADDR_WIDTH - 1 downto 0);
            fdvalid_ram_next <= '0';
        elsif branch_redirect = '1' then
            -- A correction from E2 overrides younger work.
            pc_next          <= redirect_target;
            fdvalid_ram_next <= '0';
        elsif halt_e2 = '1' then
            -- HLT reached E2: stop fetching immediately
            pc_next          <= pc_reg;
            fdvalid_ram_next <= '0';
        elsif intr_accept = '1' then
            -- Preserve the next fetch address, including any replayed word.
            if replay_ram_word = '1' then
                pc_next <= pc_adder_out;
            else
                pc_next <= pc_reg;
            end if;
            fdvalid_ram_next <= '0';
        elsif any_stop_fetch = '1' then
            -- Wait while Reset/INTR FSM, RET/RTI/INT, or Halt holds fetch
            pc_next          <= pc_reg;
            fdvalid_ram_next <= '0';
        elsif hold_if_id = '1' then
            -- Stall or swap_hold: 1-shot PC - 1 if RAM_out had a valid unconsumed word, else hold
            if fdvalid_ram_reg = '1' then
                pc_next <= pc_adder_out;
            else
                pc_next <= pc_reg;
            end if;
            fdvalid_ram_next <= '0';
        elsif predict_taken = '1' then
            -- Keep the operand entering IF/ID and issue the target next.
            pc_next          <= ram_data_in(ADDR_WIDTH - 1 downto 0);
        elsif mem_busy = '1' then
            -- Structural hazard: M-stage uses single-port RAM; Fetch idles 1 cycle
            pc_next          <= pc_reg;
            fdvalid_ram_next <= '0';
        else
            -- Normal sequential instruction fetch
            pc_next          <= pc_adder_out;
            fdvalid_ram_next <= '1';
        end if;
    end process;

    -- IF/ID enable: freeze during stall/swap_hold unless flushed/interrupted
    if_id_en <= (not hold_if_id) or flush_ctrl or intr_accept or reset_in;

    -- Sequential registers for PC, FDvalid_ram, Halted, and IF/ID
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            pc_reg            <= (others => '0');
            fdvalid_ram_reg   <= '0';
            if_id_inst_reg    <= (others => '0');
            if_id_fdvalid_reg <= '0';
            if_id_pcn_reg     <= (others => '0');
            halted_reg        <= '0';
            sw_stop_fetch_reg <= '0';
        elsif rising_edge(clk) then
            pc_reg <= pc_next;

            -- Halt latch stays set until reset.
            if halt_e2 = '1' then
                halted_reg <= '1';
            end if;

            -- Hold fetch across RET/RTI/INT/HLT flight until WB loads PC or branch flushes it
            if (branch_redirect = '1' or wb_pc_load = '1') then
                sw_stop_fetch_reg <= '0';
            elsif (decode_stop_fetch = '1' and hold_if_id = '0') then
                sw_stop_fetch_reg <= '1';
            end if;

            -- Track whether RAM_out on next cycle will be a valid instruction
            fdvalid_ram_reg <= fdvalid_ram_next;

            -- Clocked IF/ID Pipeline Register
            if flush_ctrl = '1' or (intr_accept = '1' and replay_ram_word = '1') then
                if_id_fdvalid_reg <= '0';
            elsif if_id_en = '1' then
                if_id_inst_reg    <= ram_data_in;
                if_id_fdvalid_reg <= fdvalid_ram_reg and (not decode_stop_fetch);
                if_id_pcn_reg     <= pc_reg;
            end if;
        end if;
    end process;

    -- Request only data reads, vector reads, and words that actually enter fetch.
    ram_read_out <= (m_mem_read or any_vec_rd or fdvalid_ram_next) and not m_mem_write;

    -- Outputs
    if_id_inst    <= if_id_inst_reg;
    if_id_fdvalid <= if_id_fdvalid_reg;
    if_id_pcn     <= if_id_pcn_reg;
    pc_out        <= pc_reg;
    halted_out    <= halted_reg;
end architecture rtl;
