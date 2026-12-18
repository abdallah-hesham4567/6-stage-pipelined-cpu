# all numbers in hex format
# we always start by reset signal
# this is a commented line
# you should ignore empty lines

.ORG 0x0  #this is the reset address
.WORD 0x200

.ORG 0x200
IN R2               #R2=10FE19
IN R3               #R3=21FFFF
IN R4               #R4=E5F320
LDM R1, 0x07F5        #R1=7F5, later used as a data address, must stay below 1000
PUSH R1      	    #SP=FFE, M[FFF] = 7F5
PUSH R2      	    #SP=FFD, M[FFE] = 10FE19
POP R1       	    #SP=FFE, R1 = 10FE19
POP R2       	    #SP=FFF, R2 = 7F5
IN R0           #R0=600
STD R2, 0x50(R0)    #M[650] = 7F5
STD R1, 0x51(R0)    #M[651] = 10FE19
LDD R3, 0x51(R0)    #R3 = 10FE19
LDD R4, 0x50(R0)    #R4 = 7F5
STD R3, 0x0(R4)     #M[7F5] = 10FE19
STD R4, 0x0(R4)     #M[7F5] = 7F5
LDD R5, 0x0(R4)     #R5 = 7F5
HLT

