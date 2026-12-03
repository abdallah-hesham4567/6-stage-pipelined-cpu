--------------------------------------------------------------------------------
-- Package: cpu_pkg
-- Description: Shared constants, bus widths, vector encodings, and pipelined
--              control record for the 6-stage (7-cycle clocked IF/ID) processor.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package cpu_pkg is
    -- Architectural widths (Phase 1 Design Report Section 5, 6, 9)
    constant DATA_WIDTH   : natural := 32;
    constant ADDR_WIDTH   : natural := 12;  -- 4096 x 32-bit M10K RAM
    constant REG_ADDR_W   : natural := 3;   -- 8 registers (R0..R7)
    constant OPCODE_WIDTH : natural := 6;
    constant IMM_WIDTH    : natural := 16;
    constant FLAG_WIDTH   : natural := 3;   -- 0: Z, 1: N, 2: C

    -- Interrupt / Reset Vector Table Addresses (M[0]..M[3])
    constant VEC_RESET : std_logic_vector(1 downto 0) := "00"; -- M[0]
    constant VEC_INTR  : std_logic_vector(1 downto 0) := "01"; -- M[1]
    constant VEC_INT0  : std_logic_vector(1 downto 0) := "10"; -- M[2]
    constant VEC_INT1  : std_logic_vector(1 downto 0) := "11"; -- M[3]

    -- 6-bit Instruction Opcodes (Phase 1 Design Report Section 2)
    -- Bit 5 = 1 indicates 2-word instruction
    constant OP_NOP  : std_logic_vector(5 downto 0) := "000000"; -- 0
    constant OP_HLT  : std_logic_vector(5 downto 0) := "000001"; -- 1
    constant OP_SETC : std_logic_vector(5 downto 0) := "000010"; -- 2
    constant OP_OUT  : std_logic_vector(5 downto 0) := "000011"; -- 3
    constant OP_NOT  : std_logic_vector(5 downto 0) := "000100"; -- 4
    constant OP_INC  : std_logic_vector(5 downto 0) := "000101"; -- 5
    constant OP_MOV  : std_logic_vector(5 downto 0) := "001000"; -- 8
    constant OP_ADD  : std_logic_vector(5 downto 0) := "001001"; -- 9
    constant OP_SUB  : std_logic_vector(5 downto 0) := "001010"; -- 10
    constant OP_AND  : std_logic_vector(5 downto 0) := "001011"; -- 11
    constant OP_IN   : std_logic_vector(5 downto 0) := "010000"; -- 16
    constant OP_CMP  : std_logic_vector(5 downto 0) := "010010"; -- 18
    constant OP_SWAP : std_logic_vector(5 downto 0) := "011000"; -- 24
    constant OP_PUSH : std_logic_vector(5 downto 0) := "011001"; -- 25
    constant OP_POP  : std_logic_vector(5 downto 0) := "011010"; -- 26
    constant OP_RET  : std_logic_vector(5 downto 0) := "011011"; -- 27
    constant OP_RTI  : std_logic_vector(5 downto 0) := "011100"; -- 28
    constant OP_INT  : std_logic_vector(5 downto 0) := "011101"; -- 29
    constant OP_IADD : std_logic_vector(5 downto 0) := "100001"; -- 33 (2-word)
    constant OP_SHL  : std_logic_vector(5 downto 0) := "100110"; -- 38 (2-word)
    constant OP_SHR  : std_logic_vector(5 downto 0) := "100111"; -- 39 (2-word)
    constant OP_LDM  : std_logic_vector(5 downto 0) := "101000"; -- 40 (2-word)
    constant OP_LDD  : std_logic_vector(5 downto 0) := "101001"; -- 41 (2-word)
    constant OP_STD  : std_logic_vector(5 downto 0) := "110001"; -- 49 (2-word)
    constant OP_JMP  : std_logic_vector(5 downto 0) := "111000"; -- 56 (2-word)
    constant OP_JZ   : std_logic_vector(5 downto 0) := "111001"; -- 57 (2-word)
    constant OP_JN   : std_logic_vector(5 downto 0) := "111010"; -- 58 (2-word)
    constant OP_JC   : std_logic_vector(5 downto 0) := "111011"; -- 59 (2-word)
    constant OP_CALL : std_logic_vector(5 downto 0) := "111100"; -- 60 (2-word)

    -- ALU Operation Encodings (Opcode bits 2:0)
    constant ALU_PASS : std_logic_vector(2 downto 0) := "000";
    constant ALU_ADD  : std_logic_vector(2 downto 0) := "001";
    constant ALU_SUB  : std_logic_vector(2 downto 0) := "010";
    constant ALU_AND  : std_logic_vector(2 downto 0) := "011";
    constant ALU_NOT  : std_logic_vector(2 downto 0) := "100";
    constant ALU_INC  : std_logic_vector(2 downto 0) := "101";
    constant ALU_SHL  : std_logic_vector(2 downto 0) := "110";
    constant ALU_SHR  : std_logic_vector(2 downto 0) := "111";

    -- B-Input Mux Encodings
    constant BSEL_R2   : std_logic_vector(1 downto 0) := "00";
    constant BSEL_IMM  : std_logic_vector(1 downto 0) := "01";
    constant BSEL_IN   : std_logic_vector(1 downto 0) := "10";
    constant BSEL_TEMP : std_logic_vector(1 downto 0) := "11";

    -- Flag Control Encodings
    constant FLAG_NONE : std_logic_vector(1 downto 0) := "00";
    constant FLAG_ZN   : std_logic_vector(1 downto 0) := "01";
    constant FLAG_ZNC  : std_logic_vector(1 downto 0) := "10";
    constant FLAG_SETC : std_logic_vector(1 downto 0) := "11";

    -- Stack Operation Encodings
    constant STACK_NONE : std_logic_vector(1 downto 0) := "00";
    constant STACK_PUSH : std_logic_vector(1 downto 0) := "01"; -- Post-decrement (SP - 1)
    constant STACK_POP  : std_logic_vector(1 downto 0) := "10"; -- Pre-increment (SP + 1)

    -- Branch Condition Encodings
    constant COND_UNCOND : std_logic_vector(1 downto 0) := "00";
    constant COND_Z      : std_logic_vector(1 downto 0) := "01";
    constant COND_N      : std_logic_vector(1 downto 0) := "10";
    constant COND_C      : std_logic_vector(1 downto 0) := "11";

    -- Interrupt Control Encodings
    constant INT_NONE : std_logic_vector(1 downto 0) := "00";
    constant INT_SW   : std_logic_vector(1 downto 0) := "01";
    constant INT_RTI  : std_logic_vector(1 downto 0) := "10";

    -- Control Signals Record (Decoded in ID, carried across stages)
    type control_signals_t is record
        alu_op      : std_logic_vector(2 downto 0);
        b_sel       : std_logic_vector(1 downto 0);
        SelPcn      : std_logic;
        flag_ctl    : std_logic_vector(1 downto 0);
        reg_write   : std_logic;
        mem_read    : std_logic;
        mem_write   : std_logic;
        wb_sel      : std_logic;
        stack_op    : std_logic_vector(1 downto 0);
        is_branch   : std_logic;
        branch_cond : std_logic_vector(1 downto 0);
        out_en      : std_logic;
        int_ctl     : std_logic_vector(1 downto 0);
        halt        : std_logic;
        t_write     : std_logic;

    end record;

    subtype id_e1_t is control_signals_t;

    type e1_e2_t is record
        reg_write   : std_logic;
        mem_read    : std_logic;
        mem_write   : std_logic;
        wb_sel      : std_logic
        SelPcn      : std_logic;
        stack_op    : std_logic_vector(1 downto 0);
        is_branch   : std_logic;
        branch_cond : std_logic_vector(1 downto 0);
        int_ctl     : std_logic_vector(1 downto 0);
        halt        : std_logic;
    end record;
    type e2_m_t is record
        SelPcn      : std_logic;
        reg_write   : std_logic;
        mem_read    : std_logic;
        mem_write   : std_logic;
        wb_sel      : std_logic;
    end record;
    type m_wb_t is record
        reg_write   : std_logic;
        wb_sel      : std_logic;
    end record;

    constant NOP_CTRL : control_signals_t := (
        alu_op      => ALU_PASS,
        b_sel       => BSEL_R2,
        SelPcn      => '0',
        flag_ctl    => FLAG_NONE,
        reg_write   => '0',
        mem_read    => '0',
        mem_write   => '0',
        stack_op    => STACK_NONE,
        is_branch   => '0',
        branch_cond => COND_UNCOND,
        out_en      => '0',
        int_ctl     => INT_NONE,
        halt        => '0',
        t_write     => '0'
    );

    subtype id_e1_t is control_signals_t;

    type e1_e2_t is record
        SelPcn      : std_logic;
        flag_ctl    : std_logic_vector(1 downto 0);
        reg_write   : std_logic;
        mem_read    : std_logic;
        mem_write   : std_logic;
        is_branch   : std_logic;
        branch_cond : std_logic_vector(1 downto 0);
        int_ctl     : std_logic_vector(1 downto 0);
        halt        : std_logic;
        t_write     : std_logic;
    end record;
    type e2_m_t is record 
        flag_ctl    : std_logic_vector(1 downto 0);
        reg_write   : std_logic;
        branch_cond : std_logic_vector(1 downto 0);
        int_ctl     : std_logic_vector(1 downto 0);
        halt        : std_logic;
        t_write     : std_logic;
    end record
    type m_wb_t is record
        flag_ctl    : std_logic_vector(1 downto 0);
        reg_write   : std_logic;
        branch_cond : std_logic_vector(1 downto 0);
        int_ctl     : std_logic_vector(1 downto 0);
        halt        : std_logic;
        t_write     : std_logic;
    end record


end package cpu_pkg;
