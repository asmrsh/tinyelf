#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build

# 1. Assemble tiny raw x86_64 machine-code payload: print "hello from tinyelf!\n" & exit(42)
cat > build/payload.s << 'EOF'
.section .text
    movq  $1, %rax
    movq  $1, %rdi
    leaq  msg(%rip), %rsi
    movq  $20, %rdx
    syscall
    movq  $60, %rax
    movq  $42, %rdi
    syscall
msg:
    .ascii "hello from tinyelf!\n"
EOF
as build/payload.s -o build/payload.o
objcopy -O binary -j .text build/payload.o build/payload.bin

# 2. Wrap into ultra-compact ELF64 executable
./build/tinyelf -i build/payload.bin -o build/hello.elf
SIZE=$(stat -c%s build/hello.elf)
echo "Generated ELF64 size: ${SIZE} bytes (120B header + $(stat -c%s build/payload.bin)B code)"
test "$SIZE" -lt 200

# 3. Execute generated ELF64 and verify stdout + exit code 42
set +e
OUT=$(./build/hello.elf)
RC=$?
set -e
test "$OUT" = "hello from tinyelf!"
test "$RC" -eq 42

# 4. Verify error diagnostics on missing input
if ./build/tinyelf /nonexistent/file.bin build/nope.elf 2>/dev/null; then
  echo "ERROR: expected failure on missing input"
  exit 1
fi

truncate -s 0 build/empty.bin
if ./build/tinyelf build/empty.bin build/rejected.elf 2>build/input-error; then
  exit 1
fi
grep -Fq 'input payload is empty' build/input-error

truncate -s 1048576 build/max.bin
./build/tinyelf build/max.bin build/max.elf
test "$(stat -c%s build/max.elf)" -eq 1048696
truncate -s 1048577 build/max.bin
if ./build/tinyelf build/max.bin build/rejected.elf 2>build/input-error; then
  exit 1
fi
grep -Fq 'payload exceeds 1 MiB limit' build/input-error

echo "✓ tinyelf test passed: ${SIZE}-byte ELF64 printed '$OUT' and exited with $RC"
