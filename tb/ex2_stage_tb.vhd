--------------------------------------------------------------------------------
-- Testbench: ex2_stage_tb
-- Self-checking tests for EX2 address selection, SP updates, branch resolution,
-- CCR save/restore controls, and the hardware-interrupt stack push override.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity ex2_stage_tb is
end entity ex2_stage_tb;

architecture sim of ex2_stage_tb is
    constant CLK_PERIOD : time := 20 ns;
    constant CTRL_NOP : e1_e2_t := (
        reg_write => '0', mem_read => '0', mem_write => '0', wb_sel => '0',
        SelPcn => '0', stack_op => STACK_NONE, is_branch => '0',
        branch_cond => COND_UNCOND, int_ctl => INT_NONE, halt => '0'
    );

    signal clk                : std_logic := '0';
    signal reset_in           : std_logic := '0';
    signal control_in         : e1_e2_t := CTRL_NOP;
    signal rdst_in            : std_logic_vector(REG_ADDR_W - 1 downto 0) := "000";
    signal ALU_result_in      : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal CCR_in             : std_logic_vector(FLAG_WIDTH - 1 downto 0) := (others => '0');
    signal rsrc1_in           : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal rsrc2_in           : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal imm_in             : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');
    signal pcn_in             : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');
    signal intr_push_in       : std_logic := '0';
    signal intr_save_flags_in : std_logic := '0';
    signal intr_pcn_in        : std_logic_vector(ADDR_WIDTH - 1 downto 0) := (others => '0');

    signal control_out     : e2_m_t;
    signal rdst_out        : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal result_out      : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal store_data_out  : std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal mem_addr_out    : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal pcn_out         : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal branch_taken    : std_logic;
    signal branch_target   : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal flag_clr        : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    signal save_flags_out  : std_logic;
    signal rti_e2_out      : std_logic;
    signal sp_out          : std_logic_vector(ADDR_WIDTH - 1 downto 0);
    signal sim_done        : boolean := false;
begin
    clk_proc : process
    begin
        while not sim_done loop
            wait for CLK_PERIOD / 2;
            clk <= not clk;
        end loop;
        wait;
    end process;

    dut : entity work.ex2_stage
        port map (
            clk => clk, reset_in => reset_in,
            control_in => control_in, rdst_in => rdst_in,
            ALU_result_in => ALU_result_in, CCR_in => CCR_in,
            rsrc1_in => rsrc1_in, rsrc2_in => rsrc2_in,
            imm_in => imm_in, pcn_in => pcn_in,
            intr_push_in => intr_push_in,
            intr_save_flags_in => intr_save_flags_in,
            intr_pcn_in => intr_pcn_in,
            control_out => control_out, rdst_out => rdst_out,
            result_out => result_out, store_data_out => store_data_out,
            mem_addr_out => mem_addr_out, pcn_out => pcn_out,
            branch_taken => branch_taken, branch_target => branch_target,
            flag_clr => flag_clr, save_flags_out => save_flags_out,
            rti_e2_out => rti_e2_out, sp_out => sp_out
        );

    stim_proc : process
        procedure step is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        report "EX2 T1: reset initializes SP to FFF" severity note;
        reset_in <= '1';
        wait for 1 ns;
        assert sp_out = x"FFF" report "FAIL T1: SP did not reset to FFF" severity failure;
        reset_in <= '0';
        wait for 1 ns;

        report "EX2 T2: effective address and data/control pass-through" severity note;
        control_in <= CTRL_NOP;
        rsrc1_in <= x"00000123";
        imm_in <= x"00000005";
        ALU_result_in <= x"DEADBEEF";
        rsrc2_in <= x"CAFEBABE";
        rdst_in <= "101";
        pcn_in <= x"456";
        wait for 1 ns;
        assert mem_addr_out = x"128" report "FAIL T2: expected effective address 128" severity failure;
        assert result_out = x"DEADBEEF" and store_data_out = x"CAFEBABE" and rdst_out = "101"
            report "FAIL T2: result/store data/destination were not passed through" severity failure;
        assert pcn_out = x"456" report "FAIL T2: normal PCn was not passed through" severity failure;

        report "EX2 T3: conditional branch taken clears only its tested flag" severity note;
        control_in <= (
            reg_write => '0', mem_read => '0', mem_write => '0', wb_sel => '0',
            SelPcn => '0', stack_op => STACK_NONE, is_branch => '1',
            branch_cond => COND_Z, int_ctl => INT_NONE, halt => '0'
        );
        CCR_in <= "001";
        ALU_result_in <= x"ABC12345";
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "001"
            report "FAIL T3: taken JZ should clear Z only" severity failure;
        assert branch_target = x"345" report "FAIL T3: branch target must be Result[11:0]" severity failure;

        CCR_in <= "000";
        wait for 1 ns;
        assert branch_taken = '0' and flag_clr = "000"
            report "FAIL T3b: JZ with Z=0 must not branch or clear flags" severity failure;

        control_in.branch_cond <= COND_C;
        CCR_in <= "100";
        wait for 1 ns;
        assert branch_taken = '1' and flag_clr = "100"
            report "FAIL T3c: taken JC should clear C only" severity failure;

        report "EX2 T4: PUSH uses old SP for address, then decrements SP" severity note;
        control_in <= (
            reg_write => '0', mem_read => '0', mem_write => '1', wb_sel => '0',
            SelPcn => '0', stack_op => STACK_PUSH, is_branch => '0',
            branch_cond => COND_UNCOND, int_ctl => INT_NONE, halt => '0'
        );
        wait for 1 ns;
        assert mem_addr_out = x"FFF" and sp_out = x"FFF"
            report "FAIL T4a: first PUSH must address current SP=FFF" severity failure;
        step;
        assert sp_out = x"FFE" and mem_addr_out = x"FFE"
            report "FAIL T4b: SP must decrement after PUSH edge" severity failure;

        report "EX2 T5: POP uses SP+1 and increments SP on its edge" severity note;
        control_in <= (
            reg_write => '1', mem_read => '1', mem_write => '0', wb_sel => '1',
            SelPcn => '0', stack_op => STACK_POP, is_branch => '0',
            branch_cond => COND_UNCOND, int_ctl => INT_NONE, halt => '0'
        );
        wait for 1 ns;
        assert mem_addr_out = x"FFF" and sp_out = x"FFE"
            report "FAIL T5a: POP should read SP+1=FFF before edge" severity failure;
        step;
        assert sp_out = x"FFF" and mem_addr_out = x"000"
            report "FAIL T5b: SP must increment after POP edge with 12-bit wrap" severity failure;

        report "EX2 T6: software INT saves CCR and selects return PC for stack store" severity note;
        control_in <= (
            reg_write => '0', mem_read => '0', mem_write => '1', wb_sel => '0',
            SelPcn => '1', stack_op => STACK_PUSH, is_branch => '0',
            branch_cond => COND_UNCOND, int_ctl => INT_SW, halt => '0'
        );
        pcn_in <= x"789";
        wait for 1 ns;
        assert save_flags_out = '1' and control_out.SelPcn = '1' and
               control_out.mem_write = '1' and pcn_out = x"789"
            report "FAIL T6: software INT CCR-save/PC-stack controls incorrect" severity failure;

        report "EX2 T7: RTI emits shadow-CCR restore request" severity note;
        control_in.int_ctl <= INT_RTI;
        wait for 1 ns;
        assert rti_e2_out = '1' report "FAIL T7: RTI restore request not asserted" severity failure;
        control_in.int_ctl <= INT_NONE;
        wait for 1 ns;
        assert rti_e2_out = '0' report "FAIL T7b: RTI restore request did not deassert" severity failure;

        report "EX2 T8: hardware interrupt overrides controls to push PC" severity note;
        control_in <= CTRL_NOP;
        intr_push_in <= '1';
        intr_save_flags_in <= '1';
        intr_pcn_in <= x"321";
        wait for 1 ns;
        assert control_out.mem_write = '1' and control_out.mem_read = '0' and
               control_out.SelPcn = '1' and mem_addr_out = x"FFF" and
               pcn_out = x"321" and save_flags_out = '1'
            report "FAIL T8a: interrupt push override outputs incorrect" severity failure;
        step;
        assert sp_out = x"FFE" report "FAIL T8b: interrupt push did not decrement SP" severity failure;
        intr_push_in <= '0';
        intr_save_flags_in <= '0';
        wait for 1 ns;
        assert save_flags_out = '0' report "FAIL T8c: interrupt CCR save did not deassert" severity failure;

        report "=== ALL EX2 STAGE TESTS PASSED ===" severity note;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
