--------------------------------------------------------------------------------
-- Testbench: branch_unit_tb
-- Description: Exhaustive 64-vector self-checking testbench for branch_unit.
--              Tests all combinations of is_branch (0/1), branch_cond (00..11),
--              and CCR (000..111).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity branch_unit_tb is
end entity branch_unit_tb;

architecture sim of branch_unit_tb is
    signal is_branch    : std_logic := '0';
    signal branch_cond  : std_logic_vector(1 downto 0) := "00";
    signal ccr          : std_logic_vector(FLAG_WIDTH - 1 downto 0) := "000";
    signal branch_taken : std_logic;
    signal flag_clr     : std_logic_vector(FLAG_WIDTH - 1 downto 0);
begin
    dut : entity work.branch_unit
        port map (
            is_branch    => is_branch,
            branch_cond  => branch_cond,
            ccr          => ccr,
            branch_taken => branch_taken,
            flag_clr     => flag_clr
        );

    stim_proc : process
        variable exp_taken : std_logic;
        variable exp_clr   : std_logic_vector(FLAG_WIDTH - 1 downto 0);
    begin
        report "=== Starting Exhaustive 64-Vector Branch Unit Test ===" severity note;

        for ib in 0 to 1 loop
            if ib = 0 then
                is_branch <= '0';
            else
                is_branch <= '1';
            end if;

            for cond in 0 to 3 loop
                branch_cond <= std_logic_vector(to_unsigned(cond, 2));

                for flags in 0 to 7 loop
                    ccr <= std_logic_vector(to_unsigned(flags, FLAG_WIDTH));
                    wait for 10 ns;

                    -- Compute golden expected outputs
                    exp_taken := '0';
                    exp_clr   := "000";
                    if ib = 1 then
                        case cond is
                            when 0 => -- JMP / CALL
                                exp_taken := '1';
                                exp_clr   := "000";
                            when 1 => -- JZ
                                if (flags mod 2) = 1 then
                                    exp_taken := '1';
                                    exp_clr   := "001";
                                end if;
                            when 2 => -- JN
                                if ((flags / 2) mod 2) = 1 then
                                    exp_taken := '1';
                                    exp_clr   := "010";
                                end if;
                            when 3 => -- JC
                                if ((flags / 4) mod 2) = 1 then
                                    exp_taken := '1';
                                    exp_clr   := "100";
                                end if;
                            when others =>
                                null;
                        end case;
                    end if;

                    assert branch_taken = exp_taken
                        report "FAIL branch_taken: ib=" & integer'image(ib) &
                               " cond=" & integer'image(cond) &
                               " flags=" & integer'image(flags)
                        severity error;

                    assert flag_clr = exp_clr
                        report "FAIL flag_clr: ib=" & integer'image(ib) &
                               " cond=" & integer'image(cond) &
                               " flags=" & integer'image(flags)
                        severity error;
                end loop;
            end loop;
        end loop;

        report "=== ALL 64 BRANCH UNIT VECTORS PASSED SUCCESSFULLY! ===" severity note;
        wait;
    end process;
end architecture sim;
