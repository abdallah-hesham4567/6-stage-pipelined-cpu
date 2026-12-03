library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

-- EX1/EX2 pipeline register: 11 control + Rdst + VecAddr + Result + StoreData.
entity E1_E2 is
    port (
        clk    : in std_logic;
        rst    : in std_logic;
        enable : in std_logic;
        flush  : in std_logic;
        kill   : in std_logic;

        control_in   : in e1_e2_t;
        rdst_in      : in std_logic_vector(2 downto 0);
        rsrc1_in     : in std_logic_vector(31 downto 0);
        rsrc2_in     : in std_logic_vector(31 downto 0);
        ALU_result_in: in std_logic_vector(31 downto 0);
        CCR_in       : in std_logic_vector(2 downto 0);
        imm_in       : in std_logic_vector(31 downto 0);
        pcn_in       : in std_logic_vector(11 downto 0);

        control_out    : out e2_m_t;
        pcn_out        : out std_logic_vector(11 downto 0);
        branch_cond    : out std_logic_vector(2 downto 0);
        isbranch       : out std_logic
        stackop        : out std_logic_vector(1 downto 0);
        int_ctl        : out std_logic_vector(1 downto 0);
        ALU_result_out : out std_logic_vector(31 downto 0);
        CCR_out        : out std_logic_vector(2 downto 0);
        rsrc1_out      : out std_logic_vector(31 downto 0);
        rsrc2_out      : out std_logic_vector(31 downto 0);
        rdst_out       : out std_logic_vector(2 downto 0);
        imm_out        : out std_logic_vector(31 downto 0)
    );
end entity E1_E2;

architecture structural of E1_E2 is
    signal control_in_bus  : std_logic_vector(10 downto 0);
    signal payload_in      : std_logic_vector(79 downto 0);
    signal payload_out     : std_logic_vector(79 downto 0);
    signal flush_or_kill   : std_logic;
begin
    control_in_bus <= control_in.reg_write & control_in.mem_read &
                      control_in.mem_write & control_in.stack_op &
                      control_in.is_branch & control_in.branch_cond &
                      control_in.int_ctl & control_in.halt;

    -- [79:48] StoreData, [47:16] Result, [15:14] VecAddr,
    -- [13:11] Rdst, [10:0] downstream control.
    payload_in <= store_data_in & result_in & vec_addr_in & rdst_in & control_in_bus;
    flush_or_kill <= flush or kill;

    EX1_EX2_REG : entity work.pipe_reg
        generic map (WIDTH => 80)
        port map (
            clk => clk, rst => rst, en => enable, flush => flush_or_kill,
            d => payload_in, q => payload_out
        );

    store_data_out <= payload_out(79 downto 48);
    result_out     <= payload_out(47 downto 16);
    vec_addr_out   <= payload_out(15 downto 14);
    rdst_out       <= payload_out(13 downto 11);

    control_out.reg_write   <= payload_out(10);
    control_out.mem_read    <= payload_out(9);
    control_out.mem_write   <= payload_out(8);
    control_out.stack_op    <= payload_out(7 downto 6);
    control_out.is_branch   <= payload_out(5);
    control_out.branch_cond <= payload_out(4 downto 3);
    control_out.int_ctl     <= payload_out(2 downto 1);
    control_out.halt        <= payload_out(0);
end architecture structural;
