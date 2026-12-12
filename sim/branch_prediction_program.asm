.ORG 0
    .WORD start
    .WORD hardware_isr

.ORG 0x010
start:
    LDM R4, 0x100
    LDM R6, 0x200
    JMP branch_loop

.ORG 0x020
branch_loop:
    IN R1
    INC R2
    CMP R1, R0
    ; The stack write claims RAM when Fetch would request the branch operand.
    PUSH R0
    NOP
    NOP
    NOP
    JZ taken
    INC R5
    NOP
    NOP
    NOP
    NOP
    OUT R2
    JMP next_iteration

.ORG 0x040
taken:
    INC R7
    ADD R3, R2, R4
    OUT R3
    JMP next_iteration

.ORG 0x050
next_iteration:
    POP R1
    IADD R3, R2, -10
    JZ done
    JMP branch_loop

.ORG 0x060
done:
    ; The two counts expose any wrong-path increments that escaped a flush.
    OUT R5
    OUT R7
    HLT

.ORG 0x070
hardware_isr:
    OUT R6
    RTI
