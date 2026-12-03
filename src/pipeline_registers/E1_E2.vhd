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
        isbranch       : out std_logic;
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
begin
    process (clk)
    begin
        if rising_edge(clk) then
            -- A kill injects a control bubble even when the stage is held.
            if rst = '1' or flush = '1' or kill = '1' then
                control_out <= (
                    SelPcn => '0', reg_write => '0', mem_read => '0',
                    mem_write => '0', wb_sel => '0'
                );
                branch_cond <= (others => '0');
                isbranch    <= '0';
                stackop     <= STACK_NONE;
                int_ctl     <= INT_NONE;
            elsif enable = '1' then
                control_out <= (
                    SelPcn => control_in.SelPcn,
                    reg_write => control_in.reg_write,
                    mem_read => control_in.mem_read,
                    mem_write => control_in.mem_write,
                    wb_sel => control_in.wb_sel
                );
                -- The package encodes conditions in the low two bits.
                branch_cond <= '0' & control_in.branch_cond;
                isbranch    <= control_in.is_branch;
                stackop     <= control_in.stack_op;
                int_ctl     <= control_in.int_ctl;
            end if;

            if rst = '1' or flush = '1' then
                pcn_out        <= (others => '0');
                ALU_result_out <= (others => '0');
                CCR_out        <= (others => '0');
                rsrc1_out      <= (others => '0');
                rsrc2_out      <= (others => '0');
                rdst_out       <= (others => '0');
                imm_out        <= (others => '0');
            elsif enable = '1' then
                pcn_out        <= pcn_in;
                ALU_result_out <= ALU_result_in;
                CCR_out        <= CCR_in;
                rsrc1_out      <= rsrc1_in;
                rsrc2_out      <= rsrc2_in;
                rdst_out       <= rdst_in;
                imm_out        <= imm_in;
            end if;
        end if;
    end process;
end architecture structural;
