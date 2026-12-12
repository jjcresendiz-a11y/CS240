# Demonstration walkthroughs

These are the two Route 2 scenarios for the final submission. Both run the actual MIPS allocator in MARS 4.5, with default memory settings and delayed branching disabled. Expected-output files are checked against executed console output by `tests/run_tests.py`.

## Example 1: reuse and deliberate leak

Run `src/demo.asm`. Its input is the fixed sequence of procedure calls in `main`, rather than keyboard input. Records represent names; this driver does not store name strings or offer interactive name entry.

| Input, in order | Expected result | Recorded result |
|---|---|---|
| Initialize 1024; allocate Alice=16, Bob=16, Charlie=16 | Three used records; peak payload usage 48 | Peak 48 bytes |
| Free Bob; allocate Dana=16 | Dana reuses Bob; four allocations total | Pointer equality verified by allocator test 18; four calls printed |
| Free Charlie; free Dana | Free neighbors coalesce, Alice remains live | Final `[USED 16][FREE 976]` |
| Dump, statistics, leak check | Usage 16, peak 48, four allocations, three frees, 1024 arena bytes, one 16-byte leak | All match; leak payload address `0x10040010` |

The remaining free payload is 976, because the arena contains two 16-byte headers plus Alice's 16-byte payload: `1024 - 32 - 16 = 976`. The leak is deliberate so the audience can see leak detection working.

[Expected output](../tests/demo_expected.txt) and [actual console output](../tests/results/20_demo_output.txt).

## Example 2: fragmentation, coalescing, growth, and full cleanup

Run `src/demo_growth.asm`. It prints each fixed input sequence, its expected heap layout, and the actual heap dump. It stores `0x12345678` in C and checks that this live data survives unrelated allocation changes.

| Input checkpoint | Expected layout or behavior | Recorded result |
|---|---|---|
| Initialize 384; allocate A=64, B=96, C=64; free A | `[FREE 64][USED 96][USED 64][FREE 96]` | Exact layout matches |
| Free B | `[FREE 176][USED 64][FREE 96]` | Exact layout matches |
| Allocate D=128 | `[USED 128][FREE 32][USED 64][FREE 96]`; D equals A's former pointer; no growth | Exact layout and checks pass; total arena bytes stay 384 |
| Allocate E=512 | `[USED 128][FREE 32][USED 64][USED 512][FREE 592]`; heap grows | Exact layout matches; arena size 1408; usage and peak 704 |
| Free D, C, E | `[FREE 1392]`, zero usage, five allocations, five frees, zero leaks | All match; demo prints `DEMO 2 PASS` |

At checkpoint 1, the free payload totals 160 bytes but the largest contiguous free payload is only 96 bytes. Neither existing hole could satisfy a 128-byte request. This illustrates external fragmentation; the demo attempts that request only after freeing B.

Coalescing A and B recovers the removed header: `64 + 16 + 96 = 176`. Splitting that block for D leaves `176 - 128 - 16 = 32` free payload bytes.

For E, the allocator requests `max(512 + 16, 1024) = 1024` new bytes. Total arena size becomes `384 + 1024 = 1408`. Extending the old free tail gives `96 + 1024 = 1120` bytes of free payload; allocating 512 and splitting leaves `1120 - 512 - 16 = 592`. The final single free block has `1408 - 16 = 1392` payload bytes. Memory is retained for reuse rather than returned to the operating system.

The second demo's internal assertions check pointer reuse, live-data preservation, growth totals, counters, final linkage, and zero leaks. Its complete console output is compared against the independently specified expected-output file.

[Expected output](../tests/demo_growth_expected.txt) and [actual console output](../tests/results/21_demo_growth_output.txt).
