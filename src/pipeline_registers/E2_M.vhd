library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity E2_M is
    port (
        clk    : in std_logic;
        rst    : in std_logic;
        enable : in std_logic;
        flush  : in std_logic;

        control_in    : in e2_m_t;
        rdst_in       : in std_logic_vector(2 downto 0);
        ALU_result_in : in std_logic_vector(31 downto 0);
        rsrc2_in      : in std_logic_vector(31 downto 0);
        address_in    : in std_logic_vector(11 downto 0);
        pcn_in        : in std_logic_vector(11 downto 0);
        rdst_in       : in std_logic_vector(2 downto 0);


        control_out    : out m_wb_t;
        Memr           : out std_logic;
        Memw           : out std_logic;
        SelPcn         : out std_logic;
        ALU_result_out : out std_logic_vector(31 downto 0);
        address_out    : out std_logic_vector(11 downto 0);
        store_data_out : out std_logic_vector(31 downto 0);
        Pcn            : out std_logic_vector(11 downto 0);
        rdst_out       : out std_logic_vector(2 downto 0)
    );
end entity E2_M;

architecture structural of E2_M is
    signal control_in_bus : std_logic_vector(2 downto 0);
    signal payload_in     : std_logic_vector(81 downto 0);
    signal payload_out    : std_logic_vector(81 downto 0);
begin
    control_in_bus <= control_in.reg_write & control_in.mem_read & control_in.mem_write;

    -- Register the supplied control and datapath ports as authored.
    payload_in <= store_data_in & ALU_result_in & addr_in & rdst_in & control_in_bus;

    EX2_MEM_REG : entity work.pipe_reg
        generic map (WIDTH => 82)
        port map (
            clk => clk, rst => rst, en => enable, flush => flush,
            d => payload_in, q => payload_out
        );

    store_data_out <= payload_out(81 downto 50);
    ALU_result_out <= payload_out(49 downto 18);
    addr_out       <= payload_out(17 downto 6);
    rdst_out       <= payload_out(5 downto 3);

    control_out.reg_write <= payload_out(2);
    control_out.mem_read  <= payload_out(1);
    control_out.mem_write <= payload_out(0);
    Memr <= payload_out(1);
    Memw <= payload_out(0);

    -- SelPcn and Pcn are retained as authored; they need source signals before
    -- they can be registered here (neither is present in the entity inputs).
end architecture structural;
