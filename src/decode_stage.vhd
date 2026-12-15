--------------------------------------------------------------------------------
-- Entity: decode_stage
-- Description: Thin Decode-stage datapath wrapper.
--   * Extracts opcode and register/immediate fields directly from IF/ID.
--   * Instantiates the control decoder and register file.
--   * Instantiates the one-FF SWAP sequencer.
--   * Adds no duplicate decode-stage registers; pipeline storage remains in
--     IF/ID and ID/E1.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity decode_stage is
    port (
        clk          : in  std_logic;
        reset_in     : in  std_logic;
        stall_in     : in  std_logic;
        flush_in     : in  std_logic;

        fd_valid_in  : in  std_logic;
        instruction  : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
        pcn_in       : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);

        wb_reg_write : in  std_logic;
        wb_rdst      : in  std_logic_vector(REG_ADDR_W - 1 downto 0);
        wb_data      : in  std_logic_vector(DATA_WIDTH - 1 downto 0);

        fd_valid_out : out std_logic;
        wait_out     : out std_logic;
        control_out  : out control_signals_t;
        rsrc1_data   : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rsrc2_data   : out std_logic_vector(DATA_WIDTH - 1 downto 0);
        rdst_out     : out std_logic_vector(REG_ADDR_W - 1 downto 0);
        imm_out      : out std_logic_vector(IMM_WIDTH - 1 downto 0);
        pcn_out      : out std_logic_vector(ADDR_WIDTH - 1 downto 0);
        swap_phase   : out std_logic;
        is_swap      : out std_logic;
        is_two_word  : out std_logic;
        decode_stop_fetch : out std_logic;
        br_in_id     : out std_logic;
        r0_low       : out std_logic_vector(7 downto 0);
        r1_low       : out std_logic_vector(7 downto 0);
        r2_low       : out std_logic_vector(7 downto 0)
    );
end entity decode_stage;

architecture rtl of decode_stage is
    signal opcode        : std_logic_vector(OPCODE_WIDTH - 1 downto 0);
    signal rdst_addr     : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal rsrc1_addr    : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal rsrc2_addr    : std_logic_vector(REG_ADDR_W - 1 downto 0);
    signal swap_phase_i  : std_logic;
    signal is_swap_i     : std_logic;
    signal is_two_word_i : std_logic;
begin
    -- Direct field extraction: no muxes or extra decoder registers.
    opcode     <= instruction(31 downto 26);
    rdst_addr  <= instruction(25 downto 23);
    rsrc1_addr <= instruction(22 downto 20);
    rsrc2_addr <= instruction(19 downto 17);

    u_control : entity work.control_unit
        port map (
            opcode            => opcode,
            swap_phase        => swap_phase_i,
            ctrl              => control_out,
            is_two_word       => is_two_word_i,
            is_swap           => is_swap_i,
            decode_stop_fetch => decode_stop_fetch,
            br_in_id          => br_in_id
        );

    u_register_file : entity work.register_file
        port map (
            clk        => clk,
            reset_in   => reset_in,
            rsrc1_addr => rsrc1_addr,
            rsrc2_addr => rsrc2_addr,
            rsrc1_data => rsrc1_data,
            rsrc2_data => rsrc2_data,
            rdst_addr  => wb_rdst,
            write_data => wb_data,
            reg_write  => wb_reg_write,
            r0_low     => r0_low,
            r1_low     => r1_low,
            r2_low     => r2_low
        );

    u_swap : entity work.swap_fsm
        port map (
            clk            => clk,
            reset_in       => reset_in,
            is_swap        => is_swap_i,
            fd_valid       => fd_valid_in,
            stall_in       => stall_in,
            flush_in       => flush_in,
            swap_phase_out => swap_phase_i
        );

    fd_valid_out <= fd_valid_in;
    wait_out     <= fd_valid_in and is_two_word_i;
    rdst_out     <= rdst_addr;
    imm_out      <= instruction(16 downto 1);
    pcn_out      <= pcn_in;
    swap_phase   <= swap_phase_i;
    is_swap      <= is_swap_i;
    is_two_word  <= is_two_word_i;
end architecture rtl;
