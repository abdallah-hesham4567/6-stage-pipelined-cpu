--------------------------------------------------------------------------------
-- Entity: ex2_stage
-- Description: Execute-2 branch resolution, stack control, and address select.
--
-- EX1/EX2 supplies the registered E2 controls and datapath values. This block
-- computes the effective address, resolves branches, and selects the address
-- sent through EX2/MEM. CCR storage remains in ccr.vhd; this stage only emits
-- its branch-clear, shadow-save, and RTI-restore controls.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity ex2_stage is
    port (
        clk               : in  std_logic;
        reset_in          : in  std_logic;

        -- Registered EX1/EX2 payload and controls
        control_in        : in  e1_e2_t;
        rdst_in           : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        ALU_result_in     : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        CCR_in            : in  std_logic_vector(FLAG_WIDTH - 1 downto 0);
        rsrc1_in          : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        rsrc2_in          : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        imm_in            : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        pcn_in            : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- Hardware interrupt push from the interrupt FSM / fetch stage
        intr_push_in      : in  std_logic;
        intr_save_flags_in: in  std_logic;
        intr_pcn_in       : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- EX2/MEM register D inputs and datapath values
        control_out       : out e2_m_t;
        rdst_out          : out std_logic_vector(REG_ADDR_W - 1 downto 0);
        result_out        : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        store_data_out    : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        mem_addr_out      : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        pcn_out           : out std_logic_vector(ADDR_WIDTH - 1 downto 0);

        -- Control-flow, CCR, and stack outputs
        branch_taken      : out std_logic;
        branch_target     : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        flag_clr          : out std_logic_vector(FLAG_WIDTH - 1 downto 0);
        save_flags_out    : out std_logic;
        rti_e2_out        : out std_logic;
        sp_out            : out std_logic_vector(ADDR_WIDTH - 1 downto 0)
    );
end entity ex2_stage;

architecture structural of ex2_stage is
    signal effective_sum : unsigned(DATA_WIDTH - 1 downto 0);
    signal sp_current    : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal sp_plus1      : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal stack_op_i    : std_logic_vector(1 downto 0);
    signal branch_taken_i: std_logic;
    signal flag_clr_i    : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal sw_save_flags : std_logic;
    signal mem_read_i    : std_logic;
    signal mem_write_i   : std_logic;
begin
    effective_sum <= unsigned(rsrc1_in) + unsigned(imm_in);

    -- PUSH writes at the current SP, then sp_unit decrements on this edge.
    -- POP/RET/RTI read at SP+1 while sp_unit increments on the same edge.
    -- Ordinary LDD/STD use the low 12 bits of Rsrc1 + Imm.
    with stack_op_i select
        mem_addr_out <= sp_current when STACK_PUSH,
                        sp_plus1   when STACK_POP,
                        std_logic_vector(effective_sum(ADDR_WIDTH - 1 downto 0))
                                     when others;

    -- An interrupt FSM push is not an instruction in the E1/E2 register, so
    -- give it the shared RAM write request and select its saved PC explicitly.
    process (control_in, intr_push_in)
    begin
        if intr_push_in = '1' then
            control_out <= (
                SelPcn    => '1',
                reg_write => control_in.reg_write,
                mem_read  => '0',
                mem_write => '1',
                wb_sel    => control_in.wb_sel
            );
        else
            control_out <= (
                SelPcn    => control_in.SelPcn,
                reg_write => control_in.reg_write,
                mem_read  => control_in.mem_read,
                mem_write => control_in.mem_write,
                wb_sel    => control_in.wb_sel
            );
        end if;
    end process;

    u_branch_unit : entity work.branch_unit
        port map (
            is_branch    => control_in.is_branch,
            branch_cond  => control_in.branch_cond,
            ccr          => CCR_in,
            branch_taken => branch_taken_i,
            flag_clr     => flag_clr_i
        );

    u_sp_unit : entity work.sp_unit
        port map (
            clk          => clk,
            reset_in     => reset_in,
            stack_op     => stack_op_i,
            sp_out       => sp_current,
            sp_plus1_out => sp_plus1
        );

    stack_op_i <= STACK_PUSH when intr_push_in = '1' else control_in.stack_op;
    mem_read_i  <= '0' when intr_push_in = '1' else control_in.mem_read;
    mem_write_i <= '1' when intr_push_in = '1' else control_in.mem_write;

    rdst_out       <= rdst_in;
    result_out     <= ALU_result_in;
    store_data_out <= rsrc2_in;
    pcn_out        <= intr_pcn_in when intr_push_in = '1' else pcn_in;

    branch_taken   <= branch_taken_i;
    branch_target  <= ALU_result_in(ADDR_WIDTH - 1 downto 0);
    flag_clr       <= flag_clr_i;
    sw_save_flags  <= '1' when control_in.int_ctl = INT_SW else '0';
    save_flags_out <= intr_save_flags_in or sw_save_flags;
    rti_e2_out     <= '1' when control_in.int_ctl = INT_RTI else '0';
    sp_out         <= sp_current;

    -- At most one request can use the single-port shared RAM in a cycle.
    assert not (mem_read_i = '1' and mem_write_i = '1')
        report "ex2_stage: mem_read and mem_write cannot both be asserted"
        severity failure;
end architecture structural;
