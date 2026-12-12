# Executed test results

21/21 passed in MARS 4.5.

The 19 allocator cases execute separate MIPS programs with assertions and a structural heap check. The checker validates alignment, links, physical coverage, statuses, no adjacent free blocks, and usage accounting. Both standalone demos also undergo exact-output comparisons; Demo 2 includes its own assertions. A failed assertion exits with code 42; assembly/runtime errors and instruction-limit exhaustion also fail the runner.

| # | Test | Input and expected result | Actual |
|---:|---|---|---|
| 1 | zero_request | Returns 0; one free 1008-byte block; counters unchanged. | [PASS](results/01_zero_request.txt) (exit 0) |
| 2 | alignment | Request 5 has capacity 8 and a word-aligned pointer; tail capacity 984. | [PASS](results/02_alignment.txt) (exit 0) |
| 3 | null_free | free(0) returns 0; no free counted; heap unchanged. | [PASS](results/03_null_free.txt) (exit 0) |
| 4 | first_fit_reuse | New 16-byte allocation equals the first freed payload pointer. | [PASS](results/04_first_fit_reuse.txt) (exit 0) |
| 5 | both_direction_merge | Free A,C,B yields one free 1008-byte block; zero leaks. | [PASS](results/05_both_direction_merge.txt) (exit 0) |
| 6 | exact_fit | Request 1008 consumes one block with no split; in-use 1008. | [PASS](results/06_exact_fit.txt) (exit 0) |
| 7 | tiny_remainder | Request 992 consumes capacity 1008 because 16 spare bytes cannot form a block. | [PASS](results/07_tiny_remainder.txt) (exit 0) |
| 8 | minimum_split | Request 988 leaves a free block with capacity 4. | [PASS](results/08_minimum_split.txt) (exit 0) |
| 9 | growth_free_tail | Request 2000 grows total to 3040; free tail capacity 1008 remains. | [PASS](results/09_growth_free_tail.txt) (exit 0) |
| 10 | growth_used_tail | After exact-fit 1008, request 16 appends 1024 bytes; all free merges to 2032. | [PASS](results/10_growth_used_tail.txt) (exit 0) |
| 11 | payload_boundaries | Writing all 64 payload bytes preserves both headers and neighbor data sentinel. | [PASS](results/11_payload_boundaries.txt) (exit 0) |
| 12 | middle_split_tail | Splitting a freed middle block preserves tail; later growth and full cleanup remain valid. | [PASS](results/12_middle_split_tail.txt) (exit 0) |
| 13 | double_free_merged | Releasing a pointer after backward merge returns -1; counters stay at 2 frees. | [PASS](results/13_double_free_merged.txt) (exit 0) |
| 14 | invalid_pointer | Interior and arbitrary pointers return -1 without changing the live allocation. | [PASS](results/14_invalid_pointer.txt) (exit 0) |
| 15 | invalid_sizes | Negative and overflowing requests return 0 with no heap change. | [PASS](results/15_invalid_sizes.txt) (exit 0) |
| 16 | initial_pool_alignment | Pool 1025 rounds up to 1028 with capacity 1012. | [PASS](results/16_initial_pool_alignment.txt) (exit 0) |
| 17 | invalid_initial_pool | Initial pools 0 and 19 return 0 and preserve existing heap state. | [PASS](results/17_invalid_initial_pool.txt) (exit 0) |
| 18 | name_list_statistics | Reuse succeeds; in-use 16, peak 48, 4 allocations, 3 frees, one 16-byte leak. | [PASS](results/18_name_list_statistics.txt) (exit 0) |
| 19 | seeded_50_operations | 50 mixed operations (seed 240), invariant checks after each; final one free block and zero leaks. | [PASS](results/19_seeded_50_operations.txt) (exit 0) |
| 20 | standalone_demo.asm_output | demo.asm matches demo_expected.txt exactly (ignoring surrounding whitespace). | [PASS](results/20_demo_output.txt) (exit 0) |
| 21 | standalone_demo_growth.asm_output | demo_growth.asm matches demo_growth_expected.txt exactly (ignoring surrounding whitespace). | [PASS](results/21_demo_growth_output.txt) (exit 0) |

See [machine-readable results](results/summary.json) for the source hash and UTC execution timestamp.
