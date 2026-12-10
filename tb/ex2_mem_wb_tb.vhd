--------------------------------------------------------------------------------
-- Testbench: ex2_mem_wb_tb
-- Description: Self-checking test for mem_stage with the shared RAM interface.
--              WB is represented by observing the direct RAM q path plus the
--              MEM/WB result/control outputs; a wb_stage entity is not present.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity ex2_mem_wb_tb is
end entity ex2_mem_wb_tb;

architecture sim of ex2_mem_wb_tb is
    constant CLK_PERIOD : time := 20 ns;
    constant E2_M_NOP : e2_m_t := (
        SelPcn    => '0',
        reg_write => '0',
        mem_read  => '0',
        mem_write => '0',
        wb_sel    => '0'
    );

    signal clk            : std_logic := '0';
    signal control_in     : e2_m_t := E2_M_NOP;
    signal rdst_in        : std_logic_vector(REG_ADDR_W - 1 downto 0) := (others => '0');
    signal result_in      : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal store_data_in  : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal mem_addr_in    : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal pcn_in         : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal m_mem_read     : std_logic;
    signal m_mem_write    : std_logic;
    signal m_mem_addr     : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal store_data_out : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal control_out    : m_wb_t;
    signal rdst_out       : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal result_out     : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal ram_q          : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal sim_done       : boolean := false;
begin
    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    dut : entity work.mem_stage
        port map (
            control_in     => control_in,
            rdst_in        => rdst_in,
            result_in      => result_in,
            store_data_in  => store_data_in,
            mem_addr_in    => mem_addr_in,
            pcn_in         => pcn_in,
            m_mem_read     => m_mem_read,
            m_mem_write    => m_mem_write,
            m_mem_addr     => m_mem_addr,
            store_data_out => store_data_out,
            control_out    => control_out,
            rdst_out       => rdst_out,
            result_out     => result_out
        );

    -- In the processor, fetch_stage arbitrates this RAM address against PC.
    -- This focused test drives the memory-stage address directly into the RAM.
    ram : entity work.ram_memory
        port map (
            clk       => clk,
            address   => m_mem_addr,
            data      => store_data_out,
            mem_read  => m_mem_read,
            mem_write => m_mem_write,
            q         => ram_q
        );

    stim_proc : process
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        report "MEM TEST 1: A flushed bubble has no side effects" severity note;
        control_in <= E2_M_NOP;
        wait for 1 ns;
        assert m_mem_read = '0' and m_mem_write = '0'
            report "FAIL: bubble must not issue a RAM request" severity error;
        assert control_out.reg_write = '0' and control_out.wb_sel = '0'
            report "FAIL: bubble must clear MEM/WB controls" severity error;
        tick;

        report "MEM TEST 2: Forward normal store address/data and write on edge" severity note;
        mem_addr_in   <= x"123";
        store_data_in <= x"DEADBEEF";
        pcn_in        <= x"ABC";
        result_in     <= x"11223344";
        rdst_in       <= "010";
        control_in <= (
            SelPcn => '0', reg_write => '0', mem_read => '0',
            mem_write => '1', wb_sel => '0'
        );
        wait for 1 ns;
        assert m_mem_write = '1' and m_mem_read = '0'
            report "FAIL: normal store controls were not forwarded" severity error;
        assert m_mem_addr = x"123" and store_data_out = x"DEADBEEF"
            report "FAIL: normal store address/data were incorrect" severity error;
        assert result_out = result_in
            report "FAIL: result_out must combinationally follow result_in" severity error;
        assert control_out.reg_write = control_in.reg_write
               and control_out.wb_sel = control_in.wb_sel
            report "FAIL: WB controls must pass through before the clock edge" severity error;
        tick;

        report "MEM TEST 3: Read data goes to RAM q; WB metadata stays aligned" severity note;
        mem_addr_in <= x"123";
        result_in   <= x"A5A55A5A";
        rdst_in     <= "101";
        control_in <= (
            SelPcn => '0', reg_write => '1', mem_read => '1',
            mem_write => '0', wb_sel => '1'
        );
        wait for 1 ns;
        assert result_out = x"A5A55A5A"
            report "FAIL: result_out must not wait for a clock edge" severity error;
        assert control_out.reg_write = control_in.reg_write
               and control_out.wb_sel = control_in.wb_sel
               and rdst_out = rdst_in
            report "FAIL: load WB controls/destination must pass through combinationally" severity error;
        tick;
        assert ram_q = x"DEADBEEF"
            report "FAIL: RAM q did not return the stored word" severity error;
        assert control_out.reg_write = '1' and control_out.wb_sel = '1'
               and rdst_out = "101"
            report "FAIL: load controls/destination were not aligned at MEM/WB" severity error;
        assert result_out = x"A5A55A5A"
            report "FAIL: mem_stage should pass ALU result to WB; WB selects RAM q" severity error;

        report "MEM TEST 4: SelPcn zero-extends PCn for call/interrupt stack write" severity note;
        mem_addr_in   <= x"FFE";
        pcn_in        <= x"ABC";
        store_data_in <= x"CAFEBABE";
        result_in     <= x"55667788";
        control_in <= (
            SelPcn => '1', reg_write => '0', mem_read => '0',
            mem_write => '1', wb_sel => '0'
        );
        wait for 1 ns;
        assert store_data_out = x"00000ABC"
            report "FAIL: PCn must be zero-extended to 32-bit RAM write data" severity error;
        assert m_mem_addr = x"FFE" and m_mem_write = '1'
            report "FAIL: stack write address/control were incorrect" severity error;
        tick;

        control_in <= (
            SelPcn => '0', reg_write => '1', mem_read => '1',
            mem_write => '0', wb_sel => '1'
        );
        tick;
        assert ram_q = x"00000ABC"
            report "FAIL: stack memory did not store zero-extended PCn" severity error;

        report "MEM TEST 5: Result/control pass through for external MEM/WB register" severity note;
        control_in <= (
            SelPcn => '0', reg_write => '1', mem_read => '0',
            mem_write => '0', wb_sel => '0'
        );
        result_in <= x"C001D00D";
        rdst_in   <= "011";
        mem_addr_in <= x"456";
        wait for 1 ns;
        assert result_out = x"C001D00D" and rdst_out = "011"
            report "FAIL: data/destination pass-through should be combinational" severity error;
        tick;
        assert control_out.reg_write = '1' and control_out.wb_sel = '0'
               and rdst_out = "011" and result_out = x"C001D00D"
            report "FAIL: result/control did not pass through to MEM/WB" severity error;
        assert m_mem_read = '0' and m_mem_write = '0' and m_mem_addr = x"456"
            report "FAIL: idle memory controls/address were incorrect" severity error;

        report "=== ALL MEM STAGE TESTS PASSED ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
