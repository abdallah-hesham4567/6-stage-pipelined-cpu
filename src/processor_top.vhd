library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity processor_top is
    generic (
        PROGRAM_FILE  : string := "";
        RAM_INIT_FILE : string := "";
        DYNAMIC_BRANCH_PREDICTION : boolean := false
    );
    port (
        clk       : in  std_logic;
        reset_in  : in  std_logic;
        intr_in   : in  std_logic;
        in_port   : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        out_port  : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        flags_out : out std_logic_vector(FLAG_WIDTH - 1 downto 0);
        r0_low    : out std_logic_vector(7 downto 0);
        r1_low    : out std_logic_vector(7 downto 0);
        r2_low    : out std_logic_vector(7 downto 0)
    );
end entity processor_top;

architecture structural of processor_top is
    subtype word_t is std_logic_vector(DATA_WIDTH - 1 downto 0);
    subtype address_t is std_logic_vector(ADDR_WIDTH - 1 downto 0);
    subtype register_t is std_logic_vector(REG_ADDR_W - 1 downto 0);

    signal pc, sp, ram_address : address_t;
    signal ccr_flags, flag_clear : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal ram_data, ram_write_data : word_t;
    signal ram_read, ram_write, memory_write_request : std_logic;
    signal memory_request_address : address_t;

    signal if_id_word, decode_word : word_t;
    signal if_id_pcn, decode_pcn : address_t;
    signal if_id_valid, decode_valid, decode_stop, decode_branch : std_logic;
    signal decode_two_word, decode_swap, swap_phase : std_logic;
    signal decode_opcode : std_logic_vector(OPCODE_WIDTH - 1 downto 0);
    signal decode_control, e1_control : control_signals_t;
    signal decode_dst, decode_src1, decode_src2 : register_t;
    signal decode_operand1, decode_operand2 : word_t;
    signal id_operand1, id_operand2 : word_t;

    signal id_advance, immediate_capture, refresh_operands : std_logic;
    signal refresh_operand1, refresh_operand2 : std_logic;
    signal e1_valid, e1_wait, e1_zero_extend, e1_vector_index : std_logic;
    signal e1_src1, e1_src2, e1_dst : register_t;
    signal e1_operand1, e1_operand2 : word_t;
    signal e1_immediate : std_logic_vector(IMM_WIDTH - 1 downto 0);
    signal e1_pcn : address_t;
    signal id_control, e1_output_control, e2_control : e1_e2_t;
    signal e1_result, e1_forwarded1, e1_forwarded2, e1_extended : word_t;

    signal e2_valid, e2_halt, e2_vector_index : std_logic;
    signal e2_dst, ex2_dst : register_t;
    signal e2_pcn, ex2_pcn, ex2_address, branch_target : address_t;
    signal e2_result, e2_operand1, e2_operand2, e2_immediate : word_t;
    signal ex2_result, ex2_store_data : word_t;
    signal e2_branch_cond : std_logic_vector(2 downto 0);
    signal e2_registered_control, ex2_control, mem_control : e2_m_t;
    signal branch_taken, e2_return, rti_e2, save_flags : std_logic;
    signal branch_redirect, train_branch, if_id_pred_taken : std_logic;
    signal redirect_target : address_t;

    signal mem_valid, mem_return, mem_rti, mem_sw_int, mem_vector_index : std_logic;
    signal mem_dst, mem_output_dst, wb_input_dst, wb_dst : register_t;
    signal mem_address, mem_pcn, data_address : address_t;
    signal mem_result, mem_store_data, mem_output_result, data_to_store : word_t;
    signal data_read, data_write : std_logic;
    signal mem_registered_control, mem_wb_control, wb_control : m_wb_t;
    signal wb_result, wb_data : word_t;
    signal wb_valid, wb_reg_write, wb_return, wb_rti, wb_sw_int, wb_vector_index : std_logic;

    signal stall, swap_hold, bubble, flush, halted : std_logic;
    signal swap_active, immediate_missing, stop_fetch : std_logic;
    signal intr_push, intr_save_flags, pipe_busy, branch_in_flight : std_logic;
    signal sw_in_isr, sw_vector_loaded, pc_load : std_logic;
begin
    flags_out <= ccr_flags;

    -- Decode only instruction headers. The low 16 bits of the next valid
    -- word belong to the waiting E1 instruction, even across a RAM conflict.
    decode_valid <= if_id_valid and not e1_wait;
    decode_opcode <= if_id_word(31 downto 26);
    decode_src1 <= decode_word(22 downto 20);
    decode_src2 <= decode_word(19 downto 17);
    decode_pcn <= std_logic_vector(unsigned(if_id_pcn) + 1) when decode_two_word = '1' else if_id_pcn;

    -- Normalize source fields to the ALU, effective-address and store inputs.
    -- For STD the encoded fields carry the base in Rsrc1 and data in Rsrc2.
    process (if_id_word, decode_opcode, swap_phase)
        variable fields : word_t;
    begin
        fields := if_id_word;
        case decode_opcode is
            when OP_OUT | OP_PUSH =>
                fields(19 downto 17) := if_id_word(25 downto 23);
            when OP_NOT | OP_INC | OP_SHL | OP_SHR =>
                fields(22 downto 20) := if_id_word(25 downto 23);
            when OP_MOV =>
                fields(19 downto 17) := if_id_word(22 downto 20);
            when OP_CMP | OP_SWAP =>
                fields(22 downto 20) := if_id_word(25 downto 23);
                fields(19 downto 17) := if_id_word(22 downto 20);
                if decode_opcode = OP_SWAP and swap_phase = '1' then
                    fields(25 downto 23) := if_id_word(22 downto 20);
                end if;
            when others =>
                null;
        end case;
        decode_word <= fields;
    end process;

    -- Capture write-back on the same edge as decode. A held consumer also
    -- snoops each write-back so forwarding survives a multi-cycle load stall.
    refresh_operands <= (stall or e1_wait) and e1_valid;
    refresh_operand1 <= '1' when refresh_operands = '1' and wb_reg_write = '1' and wb_dst = e1_src1 else '0';
    refresh_operand2 <= '1' when refresh_operands = '1' and wb_reg_write = '1' and wb_dst = e1_src2 else '0';
    id_operand1 <= wb_data when refresh_operand1 = '1' or
                        (wb_reg_write = '1' and wb_dst = decode_src1) else decode_operand1;
    id_operand2 <= wb_data when refresh_operand2 = '1' or
                        (wb_reg_write = '1' and wb_dst = decode_src2) else decode_operand2;
    swap_active <= decode_valid and decode_swap;
    immediate_missing <= e1_wait and not if_id_valid;
    stop_fetch <= decode_stop and decode_valid;
    id_advance <= not (stall or e1_wait);
    immediate_capture <= e1_wait and if_id_valid;

    branch_in_flight <= (decode_valid and decode_branch) or
                       (e1_valid and id_control.is_branch) or
                       e2_control.is_branch or e2_return or sw_in_isr;
    pipe_busy <= if_id_valid or e1_valid or e2_valid or mem_valid or wb_valid;
    e2_return <= e2_control.mem_read and not e2_control.reg_write
                 when e2_control.stack_op = STACK_POP else '0';
    pc_load <= wb_return or sw_vector_loaded;

    dynamic_prediction : if DYNAMIC_BRANCH_PREDICTION generate
        signal e1_pred_taken, e2_pred_taken : std_logic;
    begin
        train_branch <= e2_valid and e2_control.is_branch
                        when e2_control.branch_cond /= COND_UNCOND else '0';
        branch_redirect <= e2_valid and e2_control.is_branch and
                           (branch_taken xor e2_pred_taken);
        redirect_target <= branch_target when branch_taken = '1' else e2_pcn;

        process (clk)
        begin
            if rising_edge(clk) then
                if reset_in = '1' or flush = '1' or id_advance = '1' then
                    e1_pred_taken <= '0';
                elsif immediate_capture = '1' then
                    e1_pred_taken <= if_id_pred_taken;
                end if;

                if reset_in = '1' or bubble = '1' then
                    e2_pred_taken <= '0';
                else
                    e2_pred_taken <= e1_pred_taken;
                end if;
            end if;
        end process;
    end generate dynamic_prediction;

    static_prediction : if not DYNAMIC_BRANCH_PREDICTION generate
        train_branch <= '0';
        branch_redirect <= branch_taken;
        redirect_target <= branch_target;
    end generate static_prediction;

    -- The hardware interrupt push writes during the FSM PUSH state. The
    -- following clock belongs to its vector read. Software INT writes through
    -- MEM and requests its vector after that write has reached RAM.
    memory_write_request <= data_write or intr_push;
    memory_request_address <= ex2_address when intr_push = '1' else data_address;
    ram_write_data <= std_logic_vector(resize(unsigned(pc), DATA_WIDTH)) when intr_push = '1' else
                      data_to_store;
    ram_write <= memory_write_request and not reset_in;

    u_fetch : entity work.fetch_stage
        generic map (DYNAMIC_BRANCH_PREDICTION => DYNAMIC_BRANCH_PREDICTION)
        port map (
            clk => clk, reset_in => reset_in, intr_in => intr_in,
            ram_data_in => ram_data, m_mem_read => data_read, m_mem_write => memory_write_request,
            m_mem_addr => memory_request_address, mem_addr_out => ram_address,
            stall_in => stall, swap_hold_in => swap_hold, swap_busy_in => swap_active,
            wait_in => immediate_missing,
            decode_stop_fetch => stop_fetch, br_in_flight => branch_in_flight,
            branch_redirect => branch_redirect, redirect_target => redirect_target, halt_e2 => e2_halt,
            wb_pc_load => pc_load, sw_vec_rd => wb_sw_int, sw_vec_idx => wb_vector_index,
            pipe_busy => pipe_busy, rti_done => wb_rti,
            if_id_inst => if_id_word, if_id_fdvalid => if_id_valid, if_id_pcn => if_id_pcn,
            pc_out => pc, halted_out => halted,
            intr_push_en => intr_push, intr_save_flags => intr_save_flags, intr_in_isr => open,
            ram_read_out => ram_read,
            train_branch => train_branch, train_taken => branch_taken, train_pcn => e2_pcn,
            if_id_pred_taken => if_id_pred_taken
        );

    u_ram : entity work.ram_memory
        generic map (PROGRAM_FILE => PROGRAM_FILE, MIF_FILE => RAM_INIT_FILE)
        port map (
            clk => clk, address => ram_address, data => ram_write_data,
            mem_read => ram_read, mem_write => ram_write, q => ram_data
        );

    u_decode : entity work.decode_stage
        port map (
            clk => clk, reset_in => reset_in, stall_in => stall, flush_in => flush,
            fd_valid_in => decode_valid, instruction => decode_word, pcn_in => if_id_pcn,
            wb_reg_write => wb_reg_write, wb_rdst => wb_dst, wb_data => wb_data,
            fd_valid_out => open, wait_out => open, control_out => decode_control,
            rsrc1_data => decode_operand1, rsrc2_data => decode_operand2, rdst_out => decode_dst,
            imm_out => open, pcn_out => open, swap_phase => swap_phase,
            is_swap => decode_swap, is_two_word => decode_two_word,
            decode_stop_fetch => decode_stop, br_in_id => decode_branch,
            r0_low => r0_low, r1_low => r1_low, r2_low => r2_low
        );

    u_id_e1 : entity work.ID_E1
        port map (
            clk => clk, rst => reset_in, enable => id_advance, flush => flush,
            imm_en => immediate_capture,
            refresh_operand1 => refresh_operand1, refresh_operand2 => refresh_operand2,
            control_in => decode_control, rsrc1_in => id_operand1, rsrc2_in => id_operand2,
            rdst_in => decode_dst, imm_in => if_id_word(15 downto 0), pcn_in => decode_pcn,
            control_out => id_control, ALUOp => e1_control.alu_op, b_sel => e1_control.b_sel,
            OUT_En => e1_control.out_en, TWrite => e1_control.t_write,
            rdst_out => e1_dst, rsrc1_out => e1_operand1, rsrc2_out => e1_operand2,
            imm_out => e1_immediate, pcn_out => e1_pcn, flag_ctl_out => e1_control.flag_ctl
        );

    e1_control.reg_write   <= id_control.reg_write;
    e1_control.mem_read    <= id_control.mem_read;
    e1_control.mem_write   <= id_control.mem_write;
    e1_control.wb_sel      <= id_control.wb_sel;
    e1_control.SelPcn      <= id_control.SelPcn;
    e1_control.stack_op    <= id_control.stack_op;
    e1_control.is_branch   <= id_control.is_branch;
    e1_control.branch_cond <= id_control.branch_cond;
    e1_control.int_ctl     <= id_control.int_ctl;
    e1_control.halt        <= id_control.halt;

    u_hazards : entity work.hazard_unit
        port map (
            e1_rsrc1 => e1_src1, e1_rsrc2 => e1_src2, e1_wait => e1_wait, e1_valid => e1_valid,
            e2_rdst => e2_dst, e2_mem_read => e2_control.mem_read, e2_reg_write => e2_control.reg_write,
            m_rdst => mem_dst, m_mem_read => mem_control.mem_read, m_reg_write => mem_control.reg_write,
            is_swap_id => decode_swap, fd_valid_id => decode_valid, swap_phase => swap_phase,
            wait_id => e1_wait, branch_redirect => branch_redirect, rti_e2 => rti_e2,
            halt_e2 => e2_halt, halted_in => halted, stall_out => stall, swap_hold_out => swap_hold,
            bubble_e1_e2 => bubble, flush_out => flush, swap_busy_out => open, busy_out => open
        );

    u_ex1 : entity work.ex1_stage
        port map (
            clk => clk, reset_in => reset_in, valid_in => e1_valid, kill_in => bubble,
            control_in => e1_control, rdst_in => e1_dst, rsrc1_addr => e1_src1, rsrc2_addr => e1_src2,
            rsrc1_in => e1_operand1, rsrc2_in => e1_operand2, imm_in => e1_immediate, pcn_in => e1_pcn,
            in_port => in_port, out_port => out_port,
            e2_rdst => e2_dst, e2_reg_write => e2_control.reg_write,
            e2_mem_read => e2_control.mem_read, e2_result => e2_result,
            m_rdst => mem_dst, m_reg_write => mem_control.reg_write,
            m_mem_read => mem_control.mem_read, m_result => mem_result,
            wb_rdst => wb_dst, wb_reg_write => wb_reg_write, wb_data => wb_data,
            flag_clr_in => flag_clear, save_flags_in => save_flags, rti_e2_in => rti_e2,
            control_out => e1_output_control, rdst_out => open, rsrc1_out => e1_forwarded1,
            rsrc2_out => e1_forwarded2, alu_result_out => e1_result, imm_out => e1_extended,
            pcn_out => open, ccr_out => ccr_flags, shadow_ccr_out => open, zero_extend_imm => e1_zero_extend
        );

    u_e1_e2 : entity work.E1_E2
        port map (
            clk => clk, rst => reset_in, enable => '1', flush => flush, kill => bubble,
            control_in => e1_output_control, rdst_in => e1_dst, rsrc1_in => e1_forwarded1,
            rsrc2_in => e1_forwarded2, ALU_result_in => e1_result, CCR_in => ccr_flags,
            imm_in => e1_extended, pcn_in => e1_pcn,
            control_out => e2_registered_control, pcn_out => e2_pcn, branch_cond => e2_branch_cond,
            isbranch => e2_control.is_branch, stackop => e2_control.stack_op, int_ctl => e2_control.int_ctl,
            ALU_result_out => e2_result, CCR_out => open,
            rsrc1_out => e2_operand1, rsrc2_out => e2_operand2, rdst_out => e2_dst, imm_out => e2_immediate
        );

    e2_control.reg_write   <= e2_registered_control.reg_write;
    e2_control.mem_read    <= e2_registered_control.mem_read;
    e2_control.mem_write   <= e2_registered_control.mem_write;
    e2_control.wb_sel      <= e2_registered_control.wb_sel;
    e2_control.SelPcn      <= e2_registered_control.SelPcn;
    e2_control.branch_cond <= e2_branch_cond(1 downto 0);
    e2_control.halt        <= e2_halt;

    u_ex2 : entity work.ex2_stage
        port map (
            clk => clk, reset_in => reset_in, control_in => e2_control,
            rdst_in => e2_dst, ALU_result_in => e2_result, CCR_in => ccr_flags,
            rsrc1_in => e2_operand1, rsrc2_in => e2_operand2, imm_in => e2_immediate, pcn_in => e2_pcn,
            intr_push_in => intr_push, intr_save_flags_in => intr_save_flags, intr_pcn_in => pc,
            control_out => ex2_control, rdst_out => ex2_dst, result_out => ex2_result,
            store_data_out => ex2_store_data, mem_addr_out => ex2_address, pcn_out => ex2_pcn,
            branch_taken => branch_taken, branch_target => branch_target, flag_clr => flag_clear,
            save_flags_out => save_flags, rti_e2_out => rti_e2, sp_out => sp
        );

    u_e2_m : entity work.E2_M
        port map (
            clk => clk, rst => reset_in, enable => '1', flush => intr_push,
            control_in => ex2_control, rdst_in => ex2_dst, ALU_result_in => ex2_result,
            rsrc2_in => ex2_store_data, address_in => ex2_address, pcn_in => ex2_pcn,
            control_out => mem_registered_control, Memr => mem_control.mem_read,
            Memw => mem_control.mem_write, SelPcn => mem_control.SelPcn,
            ALU_result_out => mem_result, address_out => mem_address,
            store_data_out => mem_store_data, Pcn => mem_pcn, rdst_out => mem_dst
        );

    mem_control.reg_write <= mem_registered_control.reg_write;
    mem_control.wb_sel    <= mem_registered_control.wb_sel;

    u_mem : entity work.mem_stage
        port map (
            control_in => mem_control, rdst_in => mem_dst, result_in => mem_result,
            store_data_in => mem_store_data, mem_addr_in => mem_address, pcn_in => mem_pcn,
            m_mem_read => data_read, m_mem_write => data_write, m_mem_addr => data_address,
            store_data_out => data_to_store, control_out => mem_wb_control,
            rdst_out => mem_output_dst, result_out => mem_output_result
        );

    u_m_wb : entity work.M_WB
        port map (
            clk => clk, rst => reset_in, enable => '1', flush => '0',
            control_in => mem_wb_control, rdst_in => mem_output_dst, ALU_result_in => mem_output_result,
            reg_write_out => wb_control.reg_write, mem_read_out => wb_control.wb_sel,
            rdst_out => wb_input_dst, result_out => wb_result
        );

    u_wb : entity work.wb_stage
        port map (
            control_in => wb_control, alu_result_in => wb_result, ram_data_in => ram_data,
            rdst_in => wb_input_dst, reg_write_out => wb_reg_write, write_data_out => wb_data,
            rdst_out => wb_dst
        );

    -- Stage validity and the tags needed by hazard detection and PC reload.
    process (clk)
    begin
        if rising_edge(clk) then
            if reset_in = '1' or flush = '1' then
                e1_valid <= '0';
                e1_wait <= '0';
                e1_src1 <= (others => '0');
                e1_src2 <= (others => '0');
                e1_zero_extend <= '0';
                e1_vector_index <= '0';
            elsif id_advance = '1' then
                e1_valid <= decode_valid;
                e1_wait <= decode_two_word and decode_valid;
                e1_src1 <= decode_src1;
                e1_src2 <= decode_src2;
                e1_vector_index <= if_id_word(0);
                if decode_opcode = OP_LDM then
                    e1_zero_extend <= '1';
                else
                    e1_zero_extend <= '0';
                end if;
            elsif immediate_capture = '1' then
                e1_wait <= '0';
            end if;

            if reset_in = '1' then
                e2_valid <= '0';
                e2_halt <= '0';
                e2_vector_index <= '0';
                mem_valid <= '0';
                mem_return <= '0';
                mem_rti <= '0';
                mem_sw_int <= '0';
                mem_vector_index <= '0';
                wb_valid <= '0';
                wb_return <= '0';
                wb_rti <= '0';
                wb_sw_int <= '0';
                wb_vector_index <= '0';
                sw_vector_loaded <= '0';
                sw_in_isr <= '0';
            else
                e2_valid <= e1_valid and not bubble;
                e2_halt <= e1_output_control.halt;
                e2_vector_index <= e1_vector_index;
                mem_valid <= e2_valid;
                mem_return <= e2_return;
                mem_rti <= rti_e2;
                mem_vector_index <= e2_vector_index;
                mem_sw_int <= '0';
                if e2_control.int_ctl = INT_SW then
                    mem_sw_int <= '1';
                    sw_in_isr <= '1';
                elsif wb_rti = '1' then
                    sw_in_isr <= '0';
                end if;
                wb_valid <= mem_valid;
                wb_return <= mem_return;
                wb_rti <= mem_rti;
                wb_sw_int <= mem_sw_int;
                wb_vector_index <= mem_vector_index;
                sw_vector_loaded <= wb_sw_int;
            end if;
        end if;
    end process;
end architecture structural;
