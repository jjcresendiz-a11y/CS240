# MIPS Memory Allocator for MARS
# Header: +0 payload size, +4 status (0 free/1 used), +8 next, +12 prev.
.eqv HEADER_SIZE, 16
.eqv MIN_PAYLOAD, 4
.eqv DEFAULT_GROW, 1024

.data
.align 2
heap_head:    .word 0
heap_tail:    .word 0
bytes_in_use: .word 0
peak_bytes:   .word 0
malloc_count: .word 0
free_count:   .word 0
sbrk_total:   .word 0
msg_heap: .asciiz "--- HEAP ---\n"
msg_stats: .asciiz "--- STATS ---\n"
msg_use: .asciiz "In use: "
msg_peak: .asciiz "Peak: "
msg_malloc: .asciiz "malloc: "
msg_free: .asciiz "free: "
msg_sbrk: .asciiz "From sbrk: "
msg_bytes: .asciiz " bytes\n"
msg_calls: .asciiz " calls\n"
msg_used: .asciiz " USED "
msg_free_block: .asciiz " FREE "
msg_leaks: .asciiz "--- LEAK CHECK ---\n"
msg_leak: .asciiz "LEAK: "
msg_at: .asciiz " bytes at "
msg_found: .asciiz " leak(s) found\n"
newline: .asciiz "\n"

.text
.globl heap_init, malloc, free, heap_dump, heap_stats, leak_check

# heap_init($a0=pool bytes) -> $v0=1 success, 0 failure
heap_init:
    addiu $sp,$sp,-16
    sw $ra,8($sp)
    sw $s0,4($sp)
    move $s0,$a0
    li $v0,0
    blt $s0,20,hi_done
    li $t0,0x7ffffffc
    bgt $s0,$t0,hi_done
    addiu $s0,$s0,3
    li $t0,-4
    and $s0,$s0,$t0
    move $a0,$s0
    li $v0,9
    syscall
    bltz $v0,hi_fail
    move $t0,$v0
    sw $t0,heap_head
    sw $t0,heap_tail
    addiu $t1,$s0,-HEADER_SIZE
    sw $t1,0($t0)
    sw $zero,4($t0)
    sw $zero,8($t0)
    sw $zero,12($t0)
    sw $zero,bytes_in_use
    sw $zero,peak_bytes
    sw $zero,malloc_count
    sw $zero,free_count
    sw $s0,sbrk_total
    li $v0,1
    b hi_done
hi_fail:
    move $v0,$zero
hi_done:
    lw $s0,4($sp)
    lw $ra,8($sp)
    addiu $sp,$sp,16
    jr $ra

# malloc($a0=bytes) -> $v0=payload pointer or zero
malloc:
    addiu $sp,$sp,-32
    sw $ra,28($sp)
    sw $s0,24($sp)
    sw $s1,20($sp)
    sw $s2,16($sp)
    sw $s3,12($sp)
    move $s0,$a0
    blez $s0,m_zero
    li $t0,0x7fffffec
    bgt $s0,$t0,m_zero
    addiu $s0,$s0,3
    li $t0,-4
    and $s0,$s0,$t0
    lw $s1,heap_head
    move $s2,$zero
m_search:
    beq $s1,$zero,m_grow
    lw $t0,4($s1)
    bne $t0,$zero,m_next
    lw $t1,0($s1)
    blt $t1,$s0,m_next
    move $s2,$s1
    b m_select
m_next:
    lw $s1,8($s1)
    b m_search

m_grow:
    addiu $s3,$s0,HEADER_SIZE
    li $t0,DEFAULT_GROW
    bge $s3,$t0,m_grow_ready
    move $s3,$t0
m_grow_ready:
    li $v0,9
    move $a0,$s3
    syscall
    bltz $v0,m_fail
    move $s2,$v0
    lw $t0,sbrk_total
    addu $t0,$t0,$s3
    sw $t0,sbrk_total
    lw $t1,heap_tail
    beq $t1,$zero,m_first
    lw $t2,4($t1)
    beq $t2,$zero,m_extend_tail
    sw $s2,8($t1)
    sw $t1,12($s2)
    sw $zero,8($s2)
    sw $s2,heap_tail
    addiu $t2,$s3,-HEADER_SIZE
    sw $t2,0($s2)
    sw $zero,4($s2)
    b m_select
m_extend_tail:
    lw $t2,0($t1)
    addu $t2,$t2,$s3
    sw $t2,0($t1)
    move $s2,$t1
    b m_select
m_first:
    sw $s2,heap_head
    sw $s2,heap_tail
    sw $zero,8($s2)
    sw $zero,12($s2)
    addiu $t2,$s3,-HEADER_SIZE
    sw $t2,0($s2)
    sw $zero,4($s2)

m_select:
    lw $t0,0($s2)
    addiu $t1,$s0,20
    blt $t0,$t1,m_mark
    addu $t2,$s2,$s0
    addiu $t2,$t2,HEADER_SIZE
    subu $t3,$t0,$s0
    addiu $t3,$t3,-HEADER_SIZE
    sw $t3,0($t2)
    sw $zero,4($t2)
    lw $t4,8($s2)
    sw $t4,8($t2)
    sw $s2,12($t2)
    beq $t4,$zero,m_split_tail
    sw $t2,12($t4)
    sw $t2,8($s2)
    sw $s0,0($s2)
    b m_mark
m_split_tail:
    sw $t2,8($s2)
    sw $t2,heap_tail
    sw $s0,0($s2)
m_mark:
    li $t0,1
    sw $t0,4($s2)
    lw $t1,bytes_in_use
    lw $t2,0($s2)
    addu $t1,$t1,$t2
    sw $t1,bytes_in_use
    lw $t3,peak_bytes
    ble $t1,$t3,m_peak_done
    sw $t1,peak_bytes
m_peak_done:
    lw $t3,malloc_count
    addiu $t3,$t3,1
    sw $t3,malloc_count
    addiu $v0,$s2,HEADER_SIZE
    b m_return
m_zero:
    move $v0,$zero
    b m_return
m_fail:
    move $v0,$zero
m_return:
    lw $s3,12($sp)
    lw $s2,16($sp)
    lw $s1,20($sp)
    lw $s0,24($sp)
    lw $ra,28($sp)
    addiu $sp,$sp,32
    jr $ra

# free($a0=payload pointer) -> 1 released, 0 null, -1 invalid/already free.
# Find an exact live payload pointer before dereferencing caller input.
free:
    move $v0,$zero
    beq $a0,$zero,f_done
    lw $t0,heap_head
f_find:
    beq $t0,$zero,f_invalid
    addiu $t1,$t0,HEADER_SIZE
    beq $t1,$a0,f_found
    lw $t0,8($t0)
    b f_find
f_found:
    lw $t1,4($t0)
    beq $t1,$zero,f_invalid
    li $v0,1
    sw $zero,4($t0)
    lw $t1,bytes_in_use
    lw $t2,0($t0)
    subu $t1,$t1,$t2
    sw $t1,bytes_in_use
    lw $t1,free_count
    addiu $t1,$t1,1
    sw $t1,free_count
    # Forward coalescing.
    lw $t1,8($t0)
    beq $t1,$zero,f_backward
    lw $t2,4($t1)
    bne $t2,$zero,f_backward
    lw $t2,0($t0)
    lw $t3,0($t1)
    addu $t2,$t2,$t3
    addiu $t2,$t2,HEADER_SIZE
    sw $t2,0($t0)
    lw $t2,8($t1)
    sw $t2,8($t0)
    beq $t2,$zero,f_tail
    sw $t0,12($t2)
    b f_backward
f_tail:
    sw $t0,heap_tail
f_backward:
    lw $t1,12($t0)
    beq $t1,$zero,f_done
    lw $t2,4($t1)
    bne $t2,$zero,f_done
    lw $t2,0($t1)
    lw $t3,0($t0)
    addu $t2,$t2,$t3
    addiu $t2,$t2,HEADER_SIZE
    sw $t2,0($t1)
    lw $t2,8($t0)
    sw $t2,8($t1)
    beq $t2,$zero,f_back_tail
    sw $t1,12($t2)
    b f_done
f_back_tail:
    sw $t1,heap_tail
    b f_done
f_invalid:
    li $v0,-1
f_done:
    jr $ra

# heap_dump()
heap_dump:
    li $v0,4
    la $a0,msg_heap
    syscall
    lw $t0,heap_head
hd_loop:
    beq $t0,$zero,hd_done
    li $v0,34
    move $a0,$t0
    syscall
    lw $t1,4($t0)
    beq $t1,$zero,hd_free
    li $v0,4
    la $a0,msg_used
    syscall
    b hd_size
hd_free:
    li $v0,4
    la $a0,msg_free_block
    syscall
hd_size:
    li $v0,1
    lw $a0,0($t0)
    syscall
    li $v0,4
    la $a0,newline
    syscall
    lw $t0,8($t0)
    b hd_loop
hd_done:
    jr $ra

# heap_stats()
heap_stats:
    li $v0,4
    la $a0,msg_stats
    syscall
    la $a0,msg_use
    syscall
    li $v0,1
    lw $a0,bytes_in_use
    syscall
    li $v0,4
    la $a0,msg_bytes
    syscall
    la $a0,msg_peak
    syscall
    li $v0,1
    lw $a0,peak_bytes
    syscall
    li $v0,4
    la $a0,msg_bytes
    syscall
    la $a0,msg_malloc
    syscall
    li $v0,1
    lw $a0,malloc_count
    syscall
    li $v0,4
    la $a0,msg_calls
    syscall
    la $a0,msg_free
    syscall
    li $v0,1
    lw $a0,free_count
    syscall
    li $v0,4
    la $a0,msg_calls
    syscall
    la $a0,msg_sbrk
    syscall
    li $v0,1
    lw $a0,sbrk_total
    syscall
    li $v0,4
    la $a0,msg_bytes
    syscall
    jr $ra

# leak_check() -> $v0=number of used blocks
leak_check:
    addiu $sp,$sp,-16
    sw $ra,12($sp)
    sw $s0,8($sp)
    sw $s1,4($sp)
    move $s0,$zero
    lw $s1,heap_head
    li $v0,4
    la $a0,msg_leaks
    syscall
lc_loop:
    beq $s1,$zero,lc_done
    lw $t0,4($s1)
    beq $t0,$zero,lc_next
    addiu $s0,$s0,1
    li $v0,4
    la $a0,msg_leak
    syscall
    li $v0,1
    lw $a0,0($s1)
    syscall
    li $v0,4
    la $a0,msg_at
    syscall
    li $v0,34
    addiu $a0,$s1,HEADER_SIZE
    syscall
    li $v0,4
    la $a0,newline
    syscall
lc_next:
    lw $s1,8($s1)
    b lc_loop
lc_done:
    li $v0,1
    move $a0,$s0
    syscall
    li $v0,4
    la $a0,msg_found
    syscall
    move $v0,$s0
    lw $s1,4($sp)
    lw $s0,8($sp)
    lw $ra,12($sp)
    addiu $sp,$sp,16
    jr $ra

