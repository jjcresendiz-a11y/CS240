"""Execute real MIPS assertions in MARS; Python only generates drivers and records output.

Usage: python tests/run_tests.py --java PATH_TO_JAVA --mars PATH_TO_MARS_JAR
No third-party Python packages required. Generated drivers remain in tmp/tests/.
"""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import random
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def alloc(n, reg="$s0"):
    return f"li $a0,{n}\njal malloc\nbeq $v0,$zero,test_fail\nmove {reg},$v0\n"


def release(reg="$s0"):
    return f"move $a0,{reg}\njal free\nexpect ($v0,1)\n"


def value(label, n):
    return f"lw $t9,{label}\nexpect ($t9,{n})\n"


def empty():
    return value("bytes_in_use", 0) + """
lw $t0,heap_head
lw $t1,heap_tail
bne $t0,$t1,test_fail
lw $t2,0($t0)
lw $t3,sbrk_total
addiu $t3,$t3,-16
bne $t2,$t3,test_fail
jal leak_check
expect ($v0,0)
"""


def cases():
    result = []

    def add(name, expected, body, pool=1024):
        result.append(dict(name=name, expected=expected, body=body, pool=pool))

    add("zero_request", "Returns 0; one free 1008-byte block; counters unchanged.",
        "li $a0,0\njal malloc\nexpect ($v0,0)\n" + value("malloc_count", 0) + empty())
    add("alignment", "Request 5 has capacity 8 and a word-aligned pointer; tail capacity 984.",
        alloc(5) + "andi $t0,$s0,3\nexpect ($t0,0)\nlw $t0,-16($s0)\nexpect ($t0,8)\n"
        + value("bytes_in_use", 8) + "lw $t0,heap_tail\nlw $t0,0($t0)\nexpect ($t0,984)\n")
    add("null_free", "free(0) returns 0; no free counted; heap unchanged.",
        "li $a0,0\njal free\nexpect ($v0,0)\n" + value("free_count", 0) + empty())
    add("first_fit_reuse", "New 16-byte allocation equals the first freed payload pointer.",
        alloc(16) + alloc(16, "$s1") + release() + alloc(16, "$s2")
        + "bne $s0,$s2,test_fail\n" + value("sbrk_total", 1024))
    add("both_direction_merge", "Free A,C,B yields one free 1008-byte block; zero leaks.",
        alloc(16) + alloc(16, "$s1") + alloc(16, "$s2")
        + release() + release("$s2") + release("$s1") + empty())
    add("exact_fit", "Request 1008 consumes one block with no split; in-use 1008.",
        alloc(1008) + "lw $t0,heap_head\nlw $t1,heap_tail\nbne $t0,$t1,test_fail\n"
        + value("bytes_in_use", 1008))
    add("tiny_remainder", "Request 992 consumes capacity 1008 because 16 spare bytes cannot form a block.",
        alloc(992) + "lw $t0,-16($s0)\nexpect ($t0,1008)\n" + value("bytes_in_use", 1008))
    add("minimum_split", "Request 988 leaves a free block with capacity 4.",
        alloc(988) + "lw $t0,heap_tail\nlw $t1,0($t0)\nexpect ($t1,4)\n"
        + value("bytes_in_use", 988))
    add("growth_free_tail", "Request 2000 grows total to 3040; free tail capacity 1008 remains.",
        alloc(2000) + value("sbrk_total", 3040) + value("bytes_in_use", 2000)
        + "lw $t0,heap_tail\nlw $t0,0($t0)\nexpect ($t0,1008)\n" + release() + empty())
    add("growth_used_tail", "After exact-fit 1008, request 16 appends 1024 bytes; all free merges to 2032.",
        alloc(1008) + alloc(16, "$s1") + value("sbrk_total", 2048)
        + release() + release("$s1") + empty())
    add("payload_boundaries", "Writing all 64 payload bytes preserves both headers and neighbor data sentinel.",
        alloc(64) + alloc(16, "$s1") + """
li $t0,0x12345678
sw $t0,0($s1)
move $t0,$s0
addiu $t1,$s0,64
li $t2,0x5a
write_loop:
sb $t2,0($t0)
addiu $t0,$t0,1
bne $t0,$t1,write_loop
lw $t0,-16($s0)
expect ($t0,64)
lw $t0,-16($s1)
expect ($t0,16)
lw $t0,0($s1)
expect ($t0,0x12345678)
""")
    add("middle_split_tail", "Splitting a freed middle block preserves tail; later growth and full cleanup remain valid.",
        alloc(128) + alloc(16, "$s1") + release() + alloc(16, "$s2")
        + "bne $s0,$s2,test_fail\n" + alloc(2000, "$s3")
        + release("$s1") + release("$s2") + release("$s3") + empty())
    add("double_free_merged", "Releasing a pointer after backward merge returns -1; counters stay at 2 frees.",
        alloc(16) + alloc(16, "$s1") + release() + release("$s1")
        + "move $a0,$s1\njal free\nexpect ($v0,-1)\n" + value("free_count", 2) + empty())
    add("invalid_pointer", "Interior and arbitrary pointers return -1 without changing the live allocation.",
        alloc(16) + "addiu $a0,$s0,4\njal free\nexpect ($v0,-1)\n"
        + "li $a0,3\njal free\nexpect ($v0,-1)\n" + value("bytes_in_use", 16)
        + value("free_count", 0))
    add("invalid_sizes", "Negative and overflowing requests return 0 with no heap change.",
        "li $a0,-1\njal malloc\nexpect ($v0,0)\n"
        + "li $a0,0x7fffffff\njal malloc\nexpect ($v0,0)\n" + empty())
    add("initial_pool_alignment", "Pool 1025 rounds up to 1028 with capacity 1012.",
        value("sbrk_total", 1028) + empty(), pool=1025)
    add("invalid_initial_pool", "Initial pools 0 and 19 return 0 and preserve existing heap state.",
        "li $a0,0\njal heap_init\nexpect ($v0,0)\n"
        + "li $a0,19\njal heap_init\nexpect ($v0,0)\n" + value("sbrk_total", 1024) + empty())
    add("name_list_statistics", "Reuse succeeds; in-use 16, peak 48, 4 allocations, 3 frees, one 16-byte leak.",
        alloc(16) + alloc(16, "$s1") + alloc(16, "$s2") + release("$s1")
        + alloc(16, "$s3") + "bne $s1,$s3,test_fail\n" + release("$s2") + release("$s3")
        + value("bytes_in_use", 16) + value("peak_bytes", 48) + value("malloc_count", 4)
        + value("free_count", 3) + "jal leak_check\nexpect ($v0,1)\n")
    rng = random.Random(240)
    active = set()
    stress = ""
    for _ in range(50):
        available = sorted(set(range(16)) - active)
        if available and (not active or rng.random() < 0.6):
            slot = rng.choice(available)
            active.add(slot)
            stress += alloc(rng.randint(1, 256)) + f"sw $s0,slots+{slot*4}\n"
        else:
            slot = rng.choice(sorted(active))
            active.remove(slot)
            stress += f"lw $s0,slots+{slot*4}\n" + release()
        stress += "jal verify_heap\nexpect ($v0,1)\n"
    for slot in sorted(active):
        stress += f"lw $s0,slots+{slot*4}\n" + release()
    add("seeded_50_operations", "50 mixed operations (seed 240), invariant checks after each; final one free block and zero leaks.", stress + empty())
    return result


# Independent structural oracle: validate linkage, physical coverage, statuses,
# alignment, accounting, and absence of adjacent free blocks (bounded traversal).
HELPERS = r"""
.macro expect (%reg,%number)
li $t8,%number
bne %reg,$t8,test_fail
.end_macro
.data
slots: .space 64
pass_msg: .asciiz "ASSERTIONS PASS\n"
fail_msg: .asciiz "ASSERTIONS FAIL\n"
.text
verify_heap:
lw $t0,heap_head
move $t1,$zero
move $t2,$zero
move $t3,$zero
li $t4,1
li $t7,1000
vh_loop:
beq $t0,$zero,vh_end
addiu $t7,$t7,-1
beq $t7,$zero,vh_bad
andi $t5,$t0,3
bne $t5,$zero,vh_bad
lw $t5,12($t0)
bne $t5,$t1,vh_bad
lw $t5,0($t0)
blt $t5,4,vh_bad
andi $t6,$t5,3
bne $t6,$zero,vh_bad
addu $t2,$t2,$t5
addiu $t2,$t2,16
lw $t6,4($t0)
beq $t6,$zero,vh_free
bne $t6,1,vh_bad
addu $t3,$t3,$t5
b vh_link
vh_free:
beq $t4,$zero,vh_bad
vh_link:
move $t4,$t6
lw $t6,8($t0)
beq $t6,$zero,vh_last
addu $t5,$t5,$t0
addiu $t5,$t5,16
bne $t5,$t6,vh_bad
vh_last:
move $t1,$t0
move $t0,$t6
b vh_loop
vh_end:
lw $t5,heap_tail
bne $t5,$t1,vh_bad
lw $t5,sbrk_total
bne $t5,$t2,vh_bad
lw $t5,bytes_in_use
bne $t5,$t3,vh_bad
li $v0,1
jr $ra
vh_bad:
move $v0,$zero
jr $ra
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--java", default="java")
    parser.add_argument("--mars", required=True)
    args = parser.parse_args()
    temp = ROOT / "tmp/tests"
    output = ROOT / "tests/results"
    temp.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    records = []
    for i, case in enumerate(cases(), 1):
        path = temp / f"{i:02}_{case['name']}.asm"
        source = HELPERS + f"\n.globl main\nmain:\nli $a0,{case['pool']}\njal heap_init\nexpect ($v0,1)\n"
        source += case["body"] + """
jal verify_heap
expect ($v0,1)
jal heap_dump
jal heap_stats
jal leak_check
li $v0,4
la $a0,pass_msg
syscall
li $a0,0
li $v0,17
syscall
test_fail:
li $v0,4
la $a0,fail_msg
syscall
li $a0,42
li $v0,17
syscall
.include "../../src/allocator.asm"
"""
        path.write_text(source, encoding="utf-8")
        command = [args.java, "-Djava.awt.headless=true", "-jar", str(Path(args.mars).resolve()),
                   "nc", "sm", "ae2", "se3", "1000000", str(path)]
        run = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=30)
        actual = run.stdout + run.stderr
        passed = run.returncode == 0 and "ASSERTIONS PASS" in actual and "ASSERTIONS FAIL" not in actual
        (output / f"{i:02}_{case['name']}.txt").write_text(actual, encoding="utf-8")
        record = dict(number=i, name=case["name"], expected=case["expected"],
                      passed=passed, exit_code=run.returncode,
                      transcript=f"results/{i:02}_{case['name']}.txt")
        records.append(record)
        print(f"{'PASS' if passed else 'FAIL'} {i:02} {case['name']}", flush=True)
        if not passed:
            print(actual)
    for number, source_name, expected_name, transcript in [
        (20, "demo.asm", "demo_expected.txt", "20_demo_output.txt"),
        (21, "demo_growth.asm", "demo_growth_expected.txt", "21_demo_growth_output.txt"),
    ]:
        demo = subprocess.run([args.java, "-Djava.awt.headless=true", "-jar",
                               str(Path(args.mars).resolve()), "nc", "sm", "ae2", "se3",
                               "1000000", str(ROOT / "src" / source_name)],
                              cwd=ROOT, capture_output=True, text=True, timeout=30)
        actual = demo.stdout + demo.stderr
        (output / transcript).write_text(actual, encoding="utf-8")
        expected = (ROOT / "tests" / expected_name).read_text(encoding="utf-8")
        passed = demo.returncode == 0 and actual.strip() == expected.strip()
        records.append(dict(number=number, name=f"standalone_{source_name}_output",
                            expected=f"{source_name} matches {expected_name} exactly (ignoring surrounding whitespace).",
                            passed=passed, exit_code=demo.returncode, transcript=f"results/{transcript}"))
        print(f"{'PASS' if passed else 'FAIL'} {number} standalone_{source_name}_output", flush=True)
        if not passed:
            print(actual)
    summary = dict(executed_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                   simulator="MARS 4.5, default memory configuration, delayed branching disabled",
                   allocator_sha256=hashlib.sha256((ROOT / "src/allocator.asm").read_bytes()).hexdigest(),
                   demo_sha256={name: hashlib.sha256((ROOT / "src" / name).read_bytes()).hexdigest()
                                for name in ("demo.asm", "demo_growth.asm")},
                   passed=sum(r["passed"] for r in records), total=len(records), tests=records)
    (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    report = f"# Executed test results\n\n{summary['passed']}/{len(records)} passed in MARS 4.5.\n\n"
    report += "The 19 allocator cases execute separate MIPS programs with assertions and a structural heap check. "
    report += "The checker validates alignment, links, physical coverage, statuses, no adjacent free blocks, and usage accounting. "
    report += "Both standalone demos also undergo exact-output comparisons; Demo 2 includes its own assertions. "
    report += "A failed assertion exits with code 42; assembly/runtime errors and instruction-limit exhaustion also fail the runner.\n\n"
    report += "| # | Test | Input and expected result | Actual |\n|---:|---|---|---|\n"
    for r in records:
        report += f"| {r['number']} | {r['name']} | {r['expected']} | [{'PASS' if r['passed'] else 'FAIL'}]({r['transcript']}) (exit {r['exit_code']}) |\n"
    report += "\nSee [machine-readable results](results/summary.json) for the source hash and UTC execution timestamp.\n"
    (ROOT / "tests/RESULTS.md").write_text(report, encoding="utf-8")
    raise SystemExit(0 if summary["passed"] == len(records) else 1)


if __name__ == "__main__":
    main()
