; Ahmed's first instruction test program.
; Tests: NOP, SETC, OUT, IN, MOV, NOT, INC, HLT.
; LDM is used only to initialize a known test value.

.ORG 0x000
    .WORD start

.ORG 0x010
start:
    LDM R0, 5
    NOP

    MOV R1, R0
    OUT R1             ; Expected OUT.PORT: 00000005

    NOT R1
    OUT R1             ; Expected OUT.PORT: FFFFFFFA

    INC R1
    OUT R1             ; Expected OUT.PORT: FFFFFFFB

    IN R2
    OUT R2             ; Expected OUT.PORT: the IN.PORT test value

    SETC
    HLT
    OUT R0             ; Sentinel: must not execute after HLT.
