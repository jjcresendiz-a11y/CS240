# Demo 2: fragmentation, coalescing, growth, and complete cleanup.
# MARS default memory configuration; delayed branching disabled.
.data
d2_intro: .asciiz "DEMO 2: Fragmentation and heap growth\n"
d2_stage1: .asciiz "\nINPUT: heap_init(384); A=malloc(64); B=malloc(96); C=malloc(64); free(A)\nEXPECTED: [FREE 64][USED 96][USED 64][FREE 96]\nACTUAL:\n"
d2_stage2: .asciiz "\nINPUT: free(B)\nEXPECTED: [FREE 176][USED 64][FREE 96]\nACTUAL:\n"
d2_stage3: .asciiz "\nINPUT: D=malloc(128)\nEXPECTED: [USED 128][FREE 32][USED 64][FREE 96]\nACTUAL:\n"
d2_reused: .asciiz "CHECK PASS: D reuses A's address; sbrk total remains 384; C's data preserved\n"
d2_stage4: .asciiz "\nINPUT: E=malloc(512)\nEXPECTED: [USED 128][FREE 32][USED 64][USED 512][FREE 592]\nEXPECTED STATS: in use=704, peak=704, malloc=5, free=2, sbrk=1408\nACTUAL:\n"
d2_stage5: .asciiz "\nINPUT: free(D); free(C); free(E)\nEXPECTED: [FREE 1392]; in use=0; malloc=5; free=5; zero leaks\nACTUAL:\n"
d2_pass: .asciiz "DEMO 2 PASS: all assertions passed\n"
d2_fail: .asciiz "DEMO 2 FAIL: an assertion failed\n"

.macro d2_expect (%reg,%expected)
li $t8,%expected
bne %reg,$t8,d2_failure
.end_macro

.text
.globl main
main:
    li $v0,4
    la $a0,d2_intro
    syscall
    li $a0,384
    jal heap_init
    d2_expect ($v0,1)
    li $a0,64
    jal malloc
    beq $v0,$zero,d2_failure
    move $s0,$v0
    li $a0,96
    jal malloc
    beq $v0,$zero,d2_failure
    move $s1,$v0
    li $a0,64
    jal malloc
    beq $v0,$zero,d2_failure
    move $s2,$v0
    # Live data in C must survive unrelated allocation operations.
    li $t0,0x12345678
    sw $t0,0($s2)
    move $a0,$s0
    jal free
    d2_expect ($v0,1)
    # There are 160 free payload bytes but neither hole can fit 128.
    lw $t0,heap_head
    lw $t1,0($t0)
    d2_expect ($t1,64)
    lw $t0,heap_tail
    lw $t1,0($t0)
    d2_expect ($t1,96)
    li $v0,4
    la $a0,d2_stage1
    syscall
    jal heap_dump

    move $a0,$s1
    jal free
    d2_expect ($v0,1)
    lw $t0,heap_head
    lw $t1,0($t0)
    d2_expect ($t1,176)
    li $v0,4
    la $a0,d2_stage2
    syscall
    jal heap_dump

    li $a0,128
    jal malloc
    beq $v0,$zero,d2_failure
    move $s3,$v0
    bne $s0,$s3,d2_failure
    lw $t0,sbrk_total
    d2_expect ($t0,384)
    lw $t0,0($s2)
    d2_expect ($t0,0x12345678)
    li $v0,4
    la $a0,d2_stage3
    syscall
    jal heap_dump
    li $v0,4
    la $a0,d2_reused
    syscall

    li $a0,512
    jal malloc
    beq $v0,$zero,d2_failure
    move $s4,$v0
    lw $t0,sbrk_total
    # Minimum growth is 1024, even though 512+16 would suffice.
    d2_expect ($t0,1408)
    lw $t0,bytes_in_use
    d2_expect ($t0,704)
    lw $t0,peak_bytes
    d2_expect ($t0,704)
    lw $t0,malloc_count
    d2_expect ($t0,5)
    lw $t0,free_count
    d2_expect ($t0,2)
    lw $t0,0($s2)
    d2_expect ($t0,0x12345678)
    li $v0,4
    la $a0,d2_stage4
    syscall
    jal heap_dump
    jal heap_stats

    move $a0,$s3
    jal free
    d2_expect ($v0,1)
    move $a0,$s2
    jal free
    d2_expect ($v0,1)
    move $a0,$s4
    jal free
    d2_expect ($v0,1)
    lw $t0,heap_head
    lw $t1,heap_tail
    bne $t0,$t1,d2_failure
    lw $t1,0($t0)
    d2_expect ($t1,1392)
    lw $t1,4($t0)
    d2_expect ($t1,0)
    lw $t1,8($t0)
    d2_expect ($t1,0)
    lw $t1,12($t0)
    d2_expect ($t1,0)
    lw $t0,bytes_in_use
    d2_expect ($t0,0)
    lw $t0,free_count
    d2_expect ($t0,5)
    li $v0,4
    la $a0,d2_stage5
    syscall
    jal heap_dump
    jal heap_stats
    jal leak_check
    d2_expect ($v0,0)
    li $v0,4
    la $a0,d2_pass
    syscall
    li $v0,10
    syscall

d2_failure:
    li $v0,4
    la $a0,d2_fail
    syscall
    li $a0,42
    li $v0,17
    syscall

.include "allocator.asm"
