; Source for the bundled processor test. Addresses are 32-bit word addresses.
.ORG 0x000
    .WORD start
    .WORD hardware_isr
    .WORD int0_isr
    .WORD int1_isr

.ORG 0x010
start:
    IN R1
    LDM R2, 3
    ADD R3, R1, R2
    SUB R4, R1, R2
    AND R5, R1, R2
    NOT R5
    INC R5
    SHL R5, 1
    SHR R5, 1
    IADD R5, R5, -1
    OUT R5
    MOV R6, R3
    SWAP R6, R2
    OUT R2
    OUT R6
    LDM R0, 0101h
    STD R2, -1(R0)
    LDD R7, -1(R0)
    ADD R7, R7, R6
    OUT R7
    PUSH R7
    POP R4
    INC R4
    OUT R4

    ; Taken branches skip OUT R0 and clear their respective flags.
    CMP R4, R4
    JZ after_z
    OUT R0
after_z:
    JZ fail
    NOT R3
    JN after_n
    OUT R0
after_n:
    JN fail
    SETC
    JC after_c
    OUT R0
after_c:
    JC fail
    JMP after_jump
    OUT R0

after_jump:
    CALL increment
    OUT R4
    SETC
    INT 0
    JC test_int1
    JMP fail
test_int1:
    INT 1
    LDM R3, FFFFh
    OUT R3
    LDM R5, 0
    CMP R5, R5
    OUT R4             ; The testbench requests the hardware interrupt here.
    JZ resume
    OUT R0
resume:
    INC R5
    NOP
    INC R5
    NOP
    INC R5
    NOP
    INC R5
    NOP
    INC R5
    NOP
    OUT R5
    HLT
    OUT R0

fail:
    OUT R0
    HLT
increment:
    INC R4
    RET

.ORG 0x090
hardware_isr:
    OUT R0
    INC R6
    RTI

.ORG 0x0A0
int0_isr:
    INC R3
    OUT R0
    RTI

.ORG 0x0B0
int1_isr:
    OUT R1
    RTI
