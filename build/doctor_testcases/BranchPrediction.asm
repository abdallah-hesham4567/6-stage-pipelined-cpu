# all numbers in hex format
# we always start by reset signal
#this is a commented line

#you should ignore empty lines

.ORG 0x0
.WORD 0x200

.ORG 0x200
LDM R2,0x0A #R2=0A
LDM R0,0x0  #R0=0
LDM R1,0x50 #R1=50
LDM R3,0x20 #R3=20
LDM R4,0x2  #R4=2
JMP 0x20    #Jump to 20

.ORG 0x20
SUB R7, R2, R0  #R2 - R0
JZ 0x50 #jump to 50 if R0=R2 (not taken 10 times, then taken)
ADD R4,R4,R4 #R4 = R4*2
OUT R4    #4, 8, 10, 20, 40, 80, 100, 200, 400, 800
INC R0
JMP 0x20 #jump to 20


.ORG 0x50
LDM R0,0x0 #R0=0
LDM R2,0x8 #R2=8
LDM R3,0x60 #R3=60
LDM R4,0x3  #R4=3
JMP 0x60 #jump to 60

.ORG 0x60
ADD R4,R4,R4 #R4 = R4*2
OUT R4  #6, C, 18, 30, 60, C0, 180, 300
INC R0
AND R5,R2,R0 #when R0 < R2(8) answer will be zero
JZ 0x60 #jump if R0 < R2 to 60 (taken 7 times, then not taken)
INC R4
OUT R4  #301
HLT
