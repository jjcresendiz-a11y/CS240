# MIPS Memory Allocator Specification

## 1. Project concept

The MIPS Memory Allocator is a heap manager written in MIPS assembly for the MARS simulator. It provides the core behavior of C-style `malloc` and `free`: programs request a number of payload bytes, receive a pointer to usable memory, and later return that memory to the allocator.

MIPS provides the `sbrk` syscall to grow the heap, but `sbrk` does not reclaim or reuse memory. This project adds a reusable allocator layer above `sbrk`. The allocator searches for freed blocks before requesting more memory, splits large free blocks when useful, and coalesces adjacent free blocks after a release.

## 2. Scope and goals

The core allocator must:

1. Initialize a heap pool with one free block.
2. Round requests to four-byte alignment.
3. Return zero for a zero-byte request.
4. Reuse the first free block large enough for a request.
5. Split a free block when the remainder can hold a header and a four-byte payload.
6. Grow the heap with `sbrk` when no suitable block exists.
7. Mark allocated blocks as used.
8. Mark released blocks as free.
9. Merge adjacent free blocks in both directions.
10. Print a readable heap dump.
11. Track allocation statistics.
12. Report blocks that remain allocated at the end of a run.

Bitmap visualization, alternative allocation strategies, `realloc`, and double-free detection are stretch features. They should not prevent completion of the core allocator.

## 3. Memory model

Every block consists of a 16-byte header followed by its payload:

```text
+0   size     4 bytes   payload size, excluding the header
+4   status   4 bytes   0 = free, 1 = used
+8   next     4 bytes   address of the next block header, or 0
+12  prev     4 bytes   address of the previous block header, or 0
+16  data               payload returned to the caller
```

Blocks are stored in address order in one doubly linked list. The pointer returned to a caller is the block header address plus 16 bytes. Given a nonzero pointer returned by `malloc`, `free` finds its header by subtracting 16 bytes.

Requested sizes are rounded up to the next multiple of four using `(n + 3) & ~3`. A positive request has a minimum payload size of four bytes. A split is allowed only when the leftover space can hold another 16-byte header and at least four payload bytes.

## 4. Global allocator state

The implementation maintains these values in `.data`:

| Label | Meaning |
|---|---|
| `heap_head` | Address of the first block header |
| `heap_tail` | Address of the last block header |
| `bytes_in_use` | Payload bytes currently allocated |
| `peak_bytes` | Highest value reached by `bytes_in_use` |
| `malloc_count` | Number of successful allocation calls |
| `free_count` | Number of successful releases (null/rejected pointers excluded) |
| `sbrk_total` | Total bytes requested from the operating system |

## 5. Procedure interface

All procedures use the standard MIPS calling convention.

| Procedure | Inputs | Return value | Behavior |
|---|---|---|---|
| `heap_init` | `$a0` = initial pool size | `$v0` = 1 on success, 0 on failure | Requests one pool and creates its first free block |
| `malloc` | `$a0` = requested payload bytes | `$v0` = payload pointer, or 0 | Aligns, searches, optionally splits, and marks a block used |
| `free` | `$a0` = payload pointer | `$v0` = 1 released, 0 null, -1 invalid/already free | Validates a pointer, marks it free, and coalesces neighbors |
| `heap_dump` | none | none | Prints every block in address order |
| `heap_stats` | none | none | Prints current usage, peak usage, call counts, and total `sbrk` bytes |
| `leak_check` | none | `$v0` = number of used blocks | Prints every still-used block and its payload size |

## 6. Allocation behavior

### `heap_init(pool_size)`

The procedure requests `pool_size` bytes with MARS syscall 9. A successful pool contains one free block whose payload size is `pool_size - 16`. The head and tail both point to this block. Counters are reset for a fresh test run.

### `malloc(n)`

1. If `n` is zero, return 0 without changing the heap.
2. Round `n` up to a multiple of four.
3. Walk from `heap_head` and select the first free block with enough payload space.
4. If no block fits, request at least `n + 16` bytes and append a new block at the tail.
5. Split the selected block when the remainder can hold a valid block.
6. Set its status to used.
7. Add its payload size to `bytes_in_use` and update `peak_bytes`.
8. Increment `malloc_count`.
9. Return the address of the payload.

### `free(ptr)`

1. If `ptr` is zero, return immediately.
2. Search the live block list for an exact payload pointer equal to `header + 16`; reject unrecognized or already-free pointers with -1 before dereferencing caller input.
3. Mark the header free and subtract its payload size from `bytes_in_use`.
4. Increment `free_count`.
5. Merge with a free next block, if present.
6. Merge with a free previous block, if present.

After coalescing, two adjacent free blocks must never remain in the linked list.

## 7. Output formats

The text dump uses one line per block and includes the block address, state, and payload size:

```text
--- HEAP ---
0x10040000 USED 16
0x10040020 FREE 32
```

The compact form is:

```text
[USED 16][FREE 32]
```

Statistics use this format:

```text
--- STATS ---
In use: <bytes> bytes
Peak: <bytes> bytes
malloc: <count> calls
free: <count> calls
From sbrk: <bytes> bytes
```

Leak checking prints each remaining used block and finishes with the number of leaks:

```text
--- LEAK CHECK ---
LEAK: <bytes> bytes at <address>
<count> leak(s) found
```

## 8. Demonstration scenarios

The final demo will show at least two nontrivial scenarios. The approved Part I scenario is a name list that allocates one 16-byte record per name:

1. Initialize a 1,024-byte pool.
2. Add Alice, Bob, and Charlie.
3. Remove Bob.
4. Add Dana and show that Bob's freed block is reused.
5. Remove Charlie and Dana and show coalescing.
6. Leave Alice allocated intentionally and show one leak.

Expected final values for that scenario:

| Result | Expected value |
|---|---:|
| Bytes in use | 16 |
| Peak bytes | 48 |
| `malloc` calls | 4 |
| `free` calls | 3 |
| Bytes requested from `sbrk` | 1,024 |
| Leaks | 1 block of 16 bytes |

A second implemented scenario (`src/demo_growth.asm`) initializes 384 bytes and allocates A=64, B=96, and C=64. Freeing A leaves two separated holes (64 and 96 bytes). Freeing B merges the first two blocks into 176 free payload bytes. A 128-byte request reuses that address and leaves a 32-byte remainder. A subsequent 512-byte request grows the arena by the minimum 1,024 bytes, bringing total arena size to 1,408 bytes and peak usage to 704 bytes. Releasing all live allocations yields one 1,392-byte free payload, five successful allocations/releases, and no leaks. The demo checks that a sentinel stored in C survives reuse and growth. See `docs/DEMONSTRATIONS.md` and the recorded output for the input/expected/actual checkpoints.

## 9. Acceptance tests

Each test starts with a fresh `heap_init(1024)` unless otherwise noted.

| # | Test | Expected result |
|---:|---|---|
| 1 | `malloc(0)` | Returns 0; heap is unchanged |
| 2 | `malloc(5)` | Payload is rounded to 8 bytes and pointer is four-byte aligned |
| 3 | `free(0)` | No state change and no crash |
| 4 | Allocate A and B, free A, allocate the same size | New allocation reuses A's address |
| 5 | Allocate A, B, C; free A, C, B | All blocks coalesce into one free block |
| 6 | Exact-fit allocation | No invalid tiny remainder block is created |
| 7 | `malloc(2000)` from a 1,024-byte pool | Heap grows and returns a valid pointer |
| 8 | Write throughout a payload | Neighboring headers remain unchanged |
| 9 | 50 mixed allocations and releases | Final usage is zero and no leaks remain |
| 10 | Free the same pointer twice | Returns -1 instead of corrupting the list (implemented stretch behavior) |

## 10. Limitations

The implementation targets MARS default memory settings with delayed branching disabled. Only this allocator may call `sbrk`, and initialization occurs once per run. Pools round up to four-byte alignment and require at least 20 bytes. Zero, negative, and overflowing allocation requests are rejected. MARS may terminate when memory is exhausted rather than returning a recoverable allocation failure. List-based validation rejects invalid and already-free pointers, including pointers removed by coalescing, but cannot identify a stale pointer once its address is reused. Concurrent access and payload buffer overflows are outside scope. Bitmap graphics, `realloc`, and alternative allocation strategies are not implemented. See `tests/RESULTS.md` for the expanded executed suite.
