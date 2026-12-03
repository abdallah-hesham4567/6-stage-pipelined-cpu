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
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' or flush = '1' then
                control_out    <= (reg_write => '0', wb_sel => '0');
                Memr           <= '0';
                Memw           <= '0';
                SelPcn         <= '0';
                ALU_result_out <= (others => '0');
                address_out    <= (others => '0');
                store_data_out <= (others => '0');
                Pcn            <= (others => '0');
                rdst_out       <= (others => '0');
            elsif enable = '1' then
                control_out <= (
                    reg_write => control_in.reg_write,
                    wb_sel => control_in.wb_sel
                );
                Memr           <= control_in.mem_read;
                Memw           <= control_in.mem_write;
                SelPcn         <= control_in.SelPcn;
                ALU_result_out <= ALU_result_in;
                address_out    <= address_in;
                store_data_out <= rsrc2_in;
                Pcn            <= pcn_in;
                rdst_out       <= rdst_in;
            end if;
        end if;
    end process;
end architecture structural;
