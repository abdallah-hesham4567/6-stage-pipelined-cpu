library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity e2_m_tb is
end entity e2_m_tb;

architecture sim of e2_m_tb is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '0';
    signal enable : std_logic := '0';
    signal flush  : std_logic := '0';

    constant LOAD : e2_m_t := (
        SelPcn => '0', reg_write => '1', mem_read => '1', mem_write => '0', wb_sel => '1'
    );
    constant STORE_PC : e2_m_t := (
        SelPcn => '1', reg_write => '0', mem_read => '0', mem_write => '1', wb_sel => '0'
    );
    constant WRITEBACK : m_wb_t := (reg_write => '1', wb_sel => '1');
    constant BUBBLE    : m_wb_t := (others => '0');

    signal control_in     : e2_m_t := LOAD;
    signal address_in     : std_logic_vector(11 downto 0) := x"135";
    signal control_out    : m_wb_t;
    signal memr           : std_logic;
    signal memw           : std_logic;
    signal selpcn         : std_logic;
    signal alu_result_out : std_logic_vector(31 downto 0);
    signal address_out    : std_logic_vector(11 downto 0);
    signal store_data_out : std_logic_vector(31 downto 0);
    signal pcn            : std_logic_vector(11 downto 0);
    signal rdst_out       : std_logic_vector(2 downto 0);
begin
    dut : entity work.E2_M
        port map (
            clk            => clk,
            rst            => rst,
            flush          => flush,
            enable         => enable,
            control_in     => control_in,
            rdst_in        => "101",
            ALU_result_in  => x"A31524B6",
            rsrc2_in       => x"C74068D9",
            address_in     => address_in,
            pcn_in         => x"ABC",
            control_out    => control_out,
            Memr           => memr,
            Memw           => memw,
            SelPcn         => selpcn,
            ALU_result_out => alu_result_out,
            address_out    => address_out,
            store_data_out => store_data_out,
            Pcn            => pcn,
            rdst_out       => rdst_out
        );

    stimulus : process
        procedure step is
        begin
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
            clk <= '0';
        end procedure;

        procedure check_clear is
        begin
            assert control_out = BUBBLE and memr = '0' and memw = '0' and selpcn = '0'
                report "Expected cleared memory and write-back controls" severity failure;
            assert alu_result_out = x"00000000" and address_out = x"000" and
                   store_data_out = x"00000000" and pcn = x"000" and rdst_out = "000"
                report "Expected cleared datapath outputs" severity failure;
        end procedure;
    begin
        rst <= '1';
        enable <= '1';
        step;
        check_clear;

        rst <= '0';
        step;
        assert control_out = WRITEBACK and memr = '1' and memw = '0' and selpcn = '0'
            report "Load must forward the memory-read and write-back controls" severity failure;
        assert alu_result_out = x"A31524B6" and address_out = x"135" and
               store_data_out = x"C74068D9" and pcn = x"ABC" and rdst_out = "101"
            report "Expected each registered datapath input at its matching output" severity failure;

        enable <= '0';
        control_in <= STORE_PC;
        address_in <= x"246";
        step;
        assert control_out = WRITEBACK and memr = '1' and memw = '0' and
               selpcn = '0' and address_out = x"135"
            report "Disabled edge must hold memory controls and address" severity failure;

        enable <= '1';
        step;
        assert control_out = BUBBLE and memr = '0' and memw = '1' and
               selpcn = '1' and address_out = x"246"
            report "PC store must forward its memory-write, PC select and address" severity failure;
        assert pcn = x"ABC" and store_data_out = x"C74068D9"
            report "PCn and source operand must both be available to the store mux" severity failure;

        enable <= '0';
        flush <= '1';
        step;
        check_clear;

        report "e2_m_tb passed" severity note;
        wait;
    end process;
end architecture sim;
