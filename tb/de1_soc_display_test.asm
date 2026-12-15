.ORG 0
    .WORD start
.ORG 4
start:
    LDM R0, 0x12AB
    LDM R2, 0x34CD
    IN R1
    INC R1
    OUT R1
    SETC
    HLT
