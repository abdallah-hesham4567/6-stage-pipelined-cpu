library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

-- Decode/EX1 register. Total: 21 control + Wait + Rdst/Rsrc1/Rsrc2 + Imm + PCn + VecAddr = 61 bits.
entity ID_E1 is
    port (
        clk      : in std_logic;
        rst      : in std_logic;
        enable   : in std_logic;
        flush    : in std_logic;
        imm_en   : in std_logic;

        control_in : in control_signals_t;
        rsrc1_in   : in std_logic_vector(31 downto 0);
        rsrc2_in   : in std_logic_vector(31 downto 0);
        rdst_in    : in std_logic_vector(2 downto 0);
        imm_in     : in std_logic_vector(15 downto 0);
        pcn_in     : in std_logic_vector(11 downto 0);
        rdst_in    : in std_logic_vector(2 downto 0);
        

        control_out : out e1_e2_t;
        ALUOp       : out std_logic_vector(2 downto 0);
        b_sel       : out std_logic_vector(1 downto 0);
        OUT_En      : out std_logic;
        TWrite      : out std_logic;
        rdst_out    : out std_logic_vector(2 downto 0);
        rsrc1_out   : out std_logic_vector(31 downto 0);
        rsrc2_out   : out std_logic_vector(31 downto 0);
        imm_out     : out std_logic_vector(15 downto 0);
        pcn_out     : out std_logic_vector(11 downto 0)
    );
end entity ID_E1;

architecture structural of ID_E1 is
    signal control_in_bus : std_logic_vector(20 downto 0);
    signal payload_in     : std_logic_vector(31 downto 0);
    signal payload_out    : std_logic_vector(31 downto 0);
    signal wait_reg       : std_logic_vector(0 downto 0);
    signal wait_in_bus    : std_logic_vector(0 downto 0);
    signal imm_reg        : std_logic_vector(15 downto 0);
    signal pcn_reg        : std_logic_vector(11 downto 0);
begin
    control_in_bus <= control_in.alu_op & control_in.b_sel & control_in.SelPcn &
                      control_in.flag_ctl & control_in.reg_write & control_in.mem_read &
                      control_in.mem_write & control_in.stack_op & control_in.is_branch &
                      control_in.branch_cond & control_in.out_en & control_in.int_ctl &
                      control_in.halt & control_in.t_write;

    -- Main D/E1 payload: controls[31:11], Rdst[10:8], Rsrc1[7:5],
    -- Rsrc2[4:2], VecAddr[1:0].
    payload_in <= control_in_bus & rdst_in & rsrc1_in & rsrc2_in & vec_addr_in;
    wait_in_bus(0) <= wait_in;

    ID_EX1_MAIN : entity work.pipe_reg
        generic map (WIDTH => 32)
        port map (
            clk => clk, rst => rst, en => enable, flush => flush,
            d => payload_in, q => payload_out
        );

    -- These fields have independent enables in the schematic.
    ID_EX1_IMMEDIATE : entity work.pipe_reg
        generic map (WIDTH => 16)
        port map (
            clk => clk, rst => rst, en => imm_en, flush => flush,
            d => imm_in, q => imm_reg
        );

    ID_EX1_PCN : entity work.pipe_reg
        generic map (WIDTH => 12)
        port map (
            clk => clk, rst => rst, en => pcn_en, flush => flush,
            d => pcn_in, q => pcn_reg
        );

    ID_EX1_WAIT : entity work.pipe_reg
        generic map (WIDTH => 1)
        port map (
            clk => clk, rst => rst, en => wait_en, flush => flush,
            d => wait_in_bus, q => wait_reg
        );

    ALUOp        <= payload_out(31 downto 29);
    b_sel        <= payload_out(28 downto 27);
    SelPcn       <= payload_out(26);
    flag_ctl     <= payload_out(25 downto 24);
    OUT_En       <= payload_out(15);
    rdst_out     <= payload_out(10 downto 8);
    rsrc1_out    <= payload_out(7 downto 5);
    rsrc2_out    <= payload_out(4 downto 2);
    vec_addr_out <= payload_out(1 downto 0);
    imm_out      <= imm_reg;
    pcn_out      <= pcn_reg;
    wait_out     <= wait_reg(0);

    control_out.reg_write   <= payload_out(23);
    control_out.mem_read    <= payload_out(22);
    control_out.mem_write   <= payload_out(21);
    control_out.stack_op    <= payload_out(20 downto 19);
    control_out.is_branch   <= payload_out(18);
    control_out.branch_cond <= payload_out(17 downto 16);
    control_out.int_ctl     <= payload_out(14 downto 13);
    control_out.halt        <= payload_out(12);
    TWrite                  <= payload_out(11);
end architecture structural;
