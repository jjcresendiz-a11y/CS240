# MIPS Memory Allocator

Route 2 assembly project for MARS 4.5: first-fit allocation, four-byte alignment, splitting, coalescing, heap growth, text heap dumps, statistics, and leak detection.

## Status

The core allocator and both demonstrations execute in MARS. The suite runs 19 allocator scenarios plus two standalone demo output comparisons. See [executed results](tests/RESULTS.md). The video, slides, and report are later stages.

## Run the demo

Requirements: Java and [MARS 4.5](https://github.com/dpetersanderson/MARS/releases/tag/v.4.5.1).

1. Open `src/demo.asm` in MARS.
2. Disable **Assemble all files in directory** and **Delayed branching** in Settings. The demo includes its allocator automatically.
3. Assemble (F3), then run (F5).

Or run this command from the project folder, replacing the JAR path with yours (quote paths with spaces):

```text
java -jar /path/to/Mars4_5.jar nc sm ae2 se3 1000000 src/demo.asm
```

The demo initializes a 1024-byte pool, allocates three 16-byte records representing Alice/Bob/Charlie, frees Bob, reuses that block for Dana, then frees Charlie and Dana. Alice remains allocated intentionally. This driver models the record lifecycle; names are comments rather than an interactive name-entry interface.

Expected final heap: `[USED 16][FREE 976]`. Expected statistics: 16 bytes in use, peak 48, four successful allocations, three successful frees, 1024 bytes from sbrk, and one 16-byte leak. Compare [expected output](tests/demo_expected.txt) with [actual output](tests/results/20_demo_output.txt).

## Second demo: fragmentation and heap growth

Open `src/demo_growth.asm` in MARS with the same settings, assemble, and run. Or:

```text
java -jar /path/to/Mars4_5.jar nc sm ae2 se3 1000000 src/demo_growth.asm
```

This demo prints input, expected layout, and actual heap at five checkpoints. It shows separated free blocks, coalescing, reuse with splitting, growth for a larger request, and complete cleanup. Assertions check pointer reuse, preserved live data, counters, and the final zero-leak state. Compare [expected output](tests/demo_growth_expected.txt) with [actual output](tests/results/21_demo_growth_output.txt).

See [both demonstration walkthroughs](docs/DEMONSTRATIONS.md) for inputs, expected results, actual results, and the header-size arithmetic.

## Run the tests

Requirements: Python 3.9+ (standard library only), Java, and MARS 4.5. From this folder:

```text
python tests/run_tests.py --java java --mars /path/to/Mars4_5.jar
```

If Java is not on PATH, pass its full executable path through `--java`. The runner generates inspectable MIPS assertion drivers in `tmp/tests/`, runs each in a fresh MARS process, and saves `tests/RESULTS.md`, JSON results, and console transcripts. Failed assertions, assembly/runtime errors, and exhausted instruction budgets fail the suite. The 50-operation sequence uses seed 240.

## Interface

| Procedure | Input | Result |
|---|---|---|
| heap_init | $a0: pool bytes (at least 20) | $v0: 1 success, 0 invalid size |
| malloc | $a0: requested payload bytes | $v0: pointer or 0 |
| free | $a0: payload pointer | $v0: 1 released, 0 null, -1 invalid/already free |
| heap_dump | none | Prints header addresses, states, capacities |
| heap_stats | none | Prints usage, peak, and counters |
| leak_check | none | Prints live payload addresses; $v0: leak count |

Saved registers are preserved; temporary and argument registers are caller-saved. Each block has a 16-byte header. Pools and positive requests round up to four-byte alignment. Usage counts actual capacity, including unsplittable remainders. Only successful allocations and releases count.

## Limitations

- MARS default memory configuration, pseudo-instructions enabled, delayed branching disabled.
- The allocator exclusively owns sbrk (syscall 9). Caller programs must not call it themselves.
- Initialize once per program run. A new initialization abandons any previous arena; MARS cannot return it to the OS.
- List-based validation rejects invalid/repeated frees. A stale pointer whose address has been reallocated cannot be distinguished from the new allocation.
- Requests outside 1 through 0x7fffffec return zero. MARS may terminate on memory exhaustion instead of returning a recoverable failure.
- Single-threaded educational allocator; writes beyond payload bounds are not protected.
- Bitmap graphics, realloc, and alternative allocation strategies are not implemented.

## Files

- [Specification](SPECIFICATION.md): design, algorithms, acceptance criteria.
- `src/allocator.asm`: allocator library.
- `src/demo.asm`: first scenario.
- `src/demo_growth.asm`: fragmentation, coalescing, growth, and cleanup scenario.
- `docs/DEMONSTRATIONS.md`: input/expected/actual walkthroughs for both demos.
- `tests/run_tests.py`: assertion runner with an independent structural heap checker.
- `tests/RESULTS.md`, `tests/results/`: executed results.

## Acknowledgments

The design follows the approved Part I MIPS Memory Allocator proposal. Code, tests, and documentation were developed with OpenAI Codex assistance; contributors should review and understand the implementation before presenting it.

Simulator reference: [MARS command-line guide](https://dpetersanderson.github.io/Help/MarsHelpCommand.html) and [syscall reference](https://dpetersanderson.github.io/Help/SyscallHelp.html). Local Java/MARS testing binaries are excluded from the repository.
