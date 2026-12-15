.ORG 0
    .WORD start

.ORG 0x010
start:
    LDM R1, 3
    IN R0
    CMP R0, R1
    JZ equal
    LDM R2, 3
    HLT

equal:
    LDM R2, 1
    HLT
