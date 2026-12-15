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
        

        control_out : out e1_e2_t;
        ALUOp       : out std_logic_vector(2 downto 0);
        b_sel       : out std_logic_vector(1 downto 0);
        OUT_En      : out std_logic;
        TWrite      : out std_logic;
        rdst_out    : out std_logic_vector(2 downto 0);
        rsrc1_out   : out std_logic_vector(31 downto 0);
        rsrc2_out   : out std_logic_vector(31 downto 0);
        imm_out     : out std_logic_vector(15 downto 0);
        pcn_out     : out std_logic_vector(11 downto 0);
        flag_ctl_out : out std_logic_vector(1 downto 0);
        refresh_operand1 : in std_logic := '0';
        refresh_operand2 : in std_logic := '0'
    );
end entity ID_E1;

architecture structural of ID_E1 is
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' or flush = '1' then
                control_out <= (
                    reg_write => '0', mem_read => '0', mem_write => '0',
                    wb_sel => '0', SelPcn => '0', stack_op => STACK_NONE,
                    is_branch => '0', branch_cond => COND_UNCOND,
                    int_ctl => INT_NONE, halt => '0'
                );
                ALUOp     <= ALU_PASS;
                b_sel     <= BSEL_R2;
                OUT_En    <= '0';
                TWrite    <= '0';
                flag_ctl_out <= FLAG_NONE;
                rdst_out  <= (others => '0');
                rsrc1_out <= (others => '0');
                rsrc2_out <= (others => '0');
                pcn_out   <= (others => '0');
                imm_out   <= (others => '0');
            else
                if enable = '1' then
                    control_out <= (
                        reg_write => control_in.reg_write,
                        mem_read => control_in.mem_read,
                        mem_write => control_in.mem_write,
                        wb_sel => control_in.wb_sel,
                        SelPcn => control_in.SelPcn,
                        stack_op => control_in.stack_op,
                        is_branch => control_in.is_branch,
                        branch_cond => control_in.branch_cond,
                        int_ctl => control_in.int_ctl,
                        halt => control_in.halt
                    );
                    ALUOp     <= control_in.alu_op;
                    b_sel     <= control_in.b_sel;
                    OUT_En    <= control_in.out_en;
                    TWrite    <= control_in.t_write;
                    flag_ctl_out <= control_in.flag_ctl;
                    rdst_out  <= rdst_in;
                    pcn_out   <= pcn_in;
                end if;

                if enable = '1' or refresh_operand1 = '1' then
                    rsrc1_out <= rsrc1_in;
                end if;

                if enable = '1' or refresh_operand2 = '1' then
                    rsrc2_out <= rsrc2_in;
                end if;

                -- The second instruction word can arrive while decode is held.
                if imm_en = '1' then
                    imm_out <= imm_in;
                end if;
            end if;
        end if;
    end process;
end architecture structural;
