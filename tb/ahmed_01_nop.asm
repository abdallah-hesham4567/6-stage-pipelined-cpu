; Minimal first test for Ahmed: NOP only, followed by HLT to stop execution.
; Reset vector points to address 010h.

.ORG 0x000
    .WORD start

.ORG 0x010
start:
    NOP
    HLT
