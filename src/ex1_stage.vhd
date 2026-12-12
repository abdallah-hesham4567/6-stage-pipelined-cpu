--------------------------------------------------------------------------------
-- Entity: ex1_stage
-- Description: Execute-1 (E1) Stage Wrapper.
--   * Integrates Forwarding Unit, 4:1 Operand Forwarding Muxes (A & B),
--     16-to-32 Sign Extender, 4:1 B-Input Mux (R2 / Imm / IN.PORT / Temp T),
--     32-bit ALU, CCR (+ Shadow CCR), 32-bit Temp Register T (SWAP), and
--     32-bit OUT.PORT Register.
--   * Gates stateful E1 updates (CCR flags, Temp T, OUT.PORT) and E1/E2 control
--     outputs with (valid_in and not kill_in) so squashed/stalled/wait cycles
--     never corrupt architectural state.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity ex1_stage is
    port (
        clk            : in  std_logic;
        reset_in       : in  std_logic;

        -- Validity / Hazard Kill (from ID/EX1 & Hazard Unit)
        valid_in       : in  std_logic;
        kill_in        : in  std_logic;

        -- Registered ID/EX1 controls & fields
        control_in     : in  id_e1_t;
        rdst_in        : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc1_addr     : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc2_addr     : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc1_in       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        rsrc2_in       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        imm_in         : in  std_logic_vector(IMM_WIDTH - 1 downto 0);
        pcn_in         : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- External I/O ports
        in_port        : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        out_port       : out std_logic_vector(DATA_WIDTH - 1 downto 0);

        -- Forwarding producer inputs (E2 > M > WB > RF)
        e2_rdst        : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        e2_reg_write   : in  std_logic;
        e2_mem_read    : in  std_logic;
        e2_result      : in  std_logic_vector(DATA_WIDTH - 1 downto 0);

        m_rdst         : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        m_reg_write    : in  std_logic;
        m_mem_read     : in  std_logic;
        m_result       : in  std_logic_vector(DATA_WIDTH - 1 downto 0);

        wb_rdst        : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        wb_reg_write   : in  std_logic;
        wb_data        : in  std_logic_vector(DATA_WIDTH - 1 downto 0);

        -- CCR feedback from EX2 (branch flag clear, INT save, RTI restore)
        flag_clr_in    : in  std_logic_vector(FLAG_WIDTH - 1 downto 0);
        save_flags_in  : in  std_logic;
        rti_e2_in      : in  std_logic;

        -- EX1/EX2 pipeline register D inputs & CCR outputs
        control_out    : out e1_e2_t;
        rdst_out       : out std_logic_vector(REG_ADDR_W - 1 downto 0);
        rsrc1_out      : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rsrc2_out      : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        alu_result_out : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        imm_out        : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        pcn_out        : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        ccr_out        : out std_logic_vector(FLAG_WIDTH - 1 downto 0);
        shadow_ccr_out : out std_logic_vector(FLAG_WIDTH - 1 downto 0);
        zero_extend_imm : in std_logic := '0'
    );
end entity ex1_stage;

architecture structural of ex1_stage is
    constant E1_E2_NOP : e1_e2_t := (
        reg_write   => '0',
        mem_read    => '0',
        mem_write   => '0',
        wb_sel      => '0',
        SelPcn      => '0',
        stack_op    => STACK_NONE,
        is_branch   => '0',
        branch_cond => COND_UNCOND,
        int_ctl     => INT_NONE,
        halt        => '0'
    );

    signal e1_active      : std_logic;
    signal flag_ctl_gated : std_logic_vector(1 downto 0);
    signal t_write_en     : std_logic;
    signal out_en_gated   : std_logic;

    signal fwd_a_sel      : std_logic_vector(1 downto 0);
    signal fwd_b_sel      : std_logic_vector(1 downto 0);
    signal fwd_a_val      : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal fwd_b_val      : std_logic_vector(DATA_WIDTH - 1 downto 0);

    signal imm_ext        : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_op_b       : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_result_i   : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal alu_flags_i    : std_logic_vector(FLAG_WIDTH - 1 downto 0);

    signal temp_reg       : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal out_port_reg   : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
begin
    -- Gate E1 architectural side effects so bubbles/kills never alter CCR, T, or OUT.PORT
    e1_active      <= valid_in and (not kill_in);
    flag_ctl_gated <= control_in.flag_ctl when e1_active = '1' else FLAG_NONE;
    t_write_en     <= control_in.t_write and e1_active;
    out_en_gated   <= control_in.out_en and e1_active;

    -- Data Forwarding Unit (E2 > M > WB > RF; blocks loads in E2/M)
    u_forwarding_unit : entity work.forwarding_unit
        port map (
            e1_rsrc1     => rsrc1_addr,
            e1_rsrc2     => rsrc2_addr,
            e2_rdst      => e2_rdst,
            e2_reg_write => e2_reg_write,
            e2_mem_read  => e2_mem_read,
            m_rdst       => m_rdst,
            m_reg_write  => m_reg_write,
            m_mem_read   => m_mem_read,
            wb_rdst      => wb_rdst,
            wb_reg_write => wb_reg_write,
            fwd_a_sel    => fwd_a_sel,
            fwd_b_sel    => fwd_b_sel
        );

    -- 4:1 Operand Forwarding Muxes
    with fwd_a_sel select
        fwd_a_val <= e2_result when "01",
                     m_result  when "10",
                     wb_data   when "11",
                     rsrc1_in  when others;

    with fwd_b_sel select
        fwd_b_val <= e2_result when "01",
                     m_result  when "10",
                     wb_data   when "11",
                     rsrc2_in  when others;

    -- LDM copies the 16-bit value. Arithmetic and address offsets are signed.
    imm_ext <= std_logic_vector(resize(unsigned(imm_in), DATA_WIDTH)) when zero_extend_imm = '1' else
               std_logic_vector(resize(signed(imm_in), DATA_WIDTH));

    -- 4:1 ALU B-Input Mux (R2 / Imm / IN.PORT / Temp T)
    with control_in.b_sel select
        alu_op_b <= fwd_b_val when BSEL_R2,
                    imm_ext   when BSEL_IMM,
                    in_port   when BSEL_IN,
                    temp_reg  when others; -- BSEL_TEMP

    -- 32-bit Execute-1 ALU
    u_alu : entity work.alu
        port map (
            op_a      => fwd_a_val,
            op_b      => alu_op_b,
            alu_op    => control_in.alu_op,
            result    => alu_result_i,
            alu_flags => alu_flags_i
        );

    -- Condition Code Register + Shadow CCR
    u_ccr : entity work.ccr
        port map (
            clk        => clk,
            reset_in   => reset_in,
            alu_flags  => alu_flags_i,
            flag_ctl   => flag_ctl_gated,
            flag_clr   => flag_clr_in,
            save_flags => save_flags_in,
            rti_e2     => rti_e2_in,
            ccr_out    => ccr_out,
            shadow_out => shadow_ccr_out
        );

    -- Sequential E1 architectural registers: SWAP Temp (T) and OUT.PORT
    process(clk, reset_in)
    begin
        if reset_in = '1' then
            temp_reg     <= (others => '0');
            out_port_reg <= (others => '0');
        elsif rising_edge(clk) then
            if t_write_en = '1' then
                temp_reg <= fwd_a_val;
            end if;

            if out_en_gated = '1' then
                out_port_reg <= alu_result_i;
            end if;
        end if;
    end process;

    -- E1/E2 control and datapath outputs
    control_out <= (
        reg_write   => control_in.reg_write,
        mem_read    => control_in.mem_read,
        mem_write   => control_in.mem_write,
        wb_sel      => control_in.wb_sel,
        SelPcn      => control_in.SelPcn,
        stack_op    => control_in.stack_op,
        is_branch   => control_in.is_branch,
        branch_cond => control_in.branch_cond,
        int_ctl     => control_in.int_ctl,
        halt        => control_in.halt
    ) when e1_active = '1' else E1_E2_NOP;

    rdst_out       <= rdst_in;
    rsrc1_out      <= fwd_a_val;
    rsrc2_out      <= fwd_b_val;
    alu_result_out <= alu_result_i;
    imm_out        <= imm_ext;
    pcn_out        <= pcn_in;
    out_port       <= out_port_reg;
end architecture structural;
