library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

-- MEM/WB pipeline register: RegWrite + MemRead + Rdst + Result.
entity M_WB is
    port (
        clk    : in std_logic;
        rst    : in std_logic;
        enable : in std_logic;
        flush  : in std_logic;

        control_in    : in m_wb_t;
        rdst_in       : in std_logic_vector(2 downto 0);
        ALU_result_in : in std_logic_vector(31 downto 0);

        reg_write_out : out std_logic;
        mem_read_out  : out std_logic;
        rdst_out      : out std_logic_vector(2 downto 0);
        result_out    : out std_logic_vector(31 downto 0)
    );
end entity M_WB;

architecture structural of M_WB is
    signal control_in_bus : std_logic_vector(1 downto 0);
    signal payload_in     : std_logic_vector(36 downto 0);
    signal payload_out    : std_logic_vector(36 downto 0);
begin
    control_in_bus <= control_in.reg_write & control_in.wb_sel;

    -- [36:5] Result, [4:2] Rdst, [1:0] control.
    payload_in <= ALU_result_in & rdst_in & control_in_bus;

    MEM_WB_REG : entity work.pipe_reg
        generic map (WIDTH => 37)
        port map (
            clk => clk, rst => rst, en => enable, flush => flush,
            d => payload_in, q => payload_out
        );

    result_out <= payload_out(36 downto 5);
    rdst_out   <= payload_out(4 downto 2);

    reg_write_out <= payload_out(1);
    mem_read_out  <= payload_out(0); -- Selects memory data at write-back.
end architecture structural;
