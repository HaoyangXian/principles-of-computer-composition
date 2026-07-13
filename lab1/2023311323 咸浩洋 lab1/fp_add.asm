.data
    float1: .float 9.777
    float2: .float 1.234

.macro push %a
    addi sp, sp, -4
    sw   %a, 0(sp)
.end_macro

.macro pop %a
    lw   %a, 0(sp)
    addi sp, sp, 4
.end_macro

.macro print %a
    fmv.s.x	fa0, %a
    ori		a7, zero, 2
    ecall
.end_macro

.text

MAIN:
    lui  s0, 0x10010
    lw   t4, 0x0(s0)
    lw   t5, 0x4(s0)
    addi   a6, t4, 0
    addi   a7, t5, 0
    jal  ra, float_add
    print a0
    ori   a7, zero, 10
    ecall

float_add:
    push s0
    push s1
    lui t0 0x80000
    addi t0, t0, 0x000
    and s0, a6, t0
    and s1, a7, t0
    
    lui t0 0x7F800
    addi t0, t0, 0x000
    and a4, a6, t0
    srli a4, a4, 23
    and a5, a7, t0
    srli a5, a5, 23
    
    lui t0,0x00800
    addi t0,t0,0x000
    slli a2, t4, 9
    srli a2, a2, 9
    add a2,a2,t0
    slli a3, t5, 9
    srli a3, a3, 9
    
    add a3,a3,t0
    sub  t1, a4, a5
    srl a3, a3, t1
    add  t2, a2, a3

check_normalize:
    lui   t3, 0x00800 
    addi  t3, t3,0x000
    and  t4, t2, t3   
    bne  t4, zero, end_normalize
    slli t2, t2, 1  
    addi a4, a4, -1
    jal  x0,  check_normalize

end_normalize:
    slli a4, a4, 23    
    or s0, s0, a4 
    slli t2, t2 ,9
    srli t2, t2 ,9
    or   s0, s0, t2 
    addi   a0, s0, 0
    pop s1
    pop s0
    jalr x0, ra,0