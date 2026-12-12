# MIPS Memory Allocator

MIPS/MARS implementation of a small heap memory manager modeled after `malloc` and `free`.

## Project status

This repository is being completed in stages. The current stage records the approved Part I design and acceptance criteria before implementation begins.

## Goal

The allocator manages a linked list of heap blocks in MIPS assembly. It reuses freed blocks, splits oversized blocks, merges adjacent free blocks, and reports memory usage and leaks.

## Planned features

- `heap_init`
- `malloc`
- `free`
- First-fit free-block search
- Four-byte payload alignment
- Block splitting
- Forward and backward coalescing
- Text heap dump
- Allocation statistics
- Leak detection
- Optional bitmap heap visualization
- Name-list demonstration program

## Intended environment

The implementation targets the MARS MIPS simulator and follows the standard MIPS calling convention:

- Arguments: `$a0`-`$a1`
- Return value: `$v0`
- Saved registers used by procedures are preserved on the stack

## Repository plan

- `SPECIFICATION.md` - approved design and behavioral requirements
- `src/` - MIPS implementation and demonstration program
- `tests/` - test inputs and expected results
- `docs/` - final report and presentation source files

## Running the project

Run the MIPS source files in MARS after the implementation stage is complete. The final README will include exact file names, MARS settings, and the demonstrated commands.

