# MIPS Memory Allocator demonstration
# In MARS, open allocator.asm and demo.asm, then assemble/run demo.asm.
.include "allocator.asm"
.text
.globl main
main:
    li $a0,1024
    jal heap_init
    li $a0,16
    jal malloc
    move $s0,$v0       # Alice: intentionally left allocated
    li $a0,16
    jal malloc
    move $s1,$v0       # Bob
    li $a0,16
    jal malloc
    move $s2,$v0       # Charlie
    move $a0,$s1
    jal free           # release Bob
    li $a0,16
    jal malloc
    move $s3,$v0       # Dana should reuse Bob's block
    move $a0,$s2
    jal free
    move $a0,$s3
    jal free           # coalesce free neighbors
    jal heap_dump
    jal heap_stats
    jal leak_check
    li $v0,10
    syscall


