# src/main.s — tinyelf: Minimal Linux x86_64 ELF64 executable generator (zero libc)
# Wraps raw x86_64 machine code in a compact 120-byte ELF64 header (Ehdr+Phdr).
#
# Usage:
#   tinyelf <in.bin> <out.elf> [entry_offset_hex]
#   tinyelf -i <in.bin> -o <out.elf> [-e <entry_offset_hex>]

.equ SYS_READ,   0
.equ SYS_WRITE,  1
.equ SYS_OPEN,   2
.equ SYS_CLOSE,  3
.equ SYS_EXIT,   60
.equ SYS_CHMOD,  90

.equ O_RDONLY,   0
.equ O_WRCREAT,  0x241          # O_WRONLY | O_CREAT | O_TRUNC
.equ MODE_EXEC,  0755

.equ TINYELF_BASE_VADDR,  0x400000
.equ TINYELF_HDR_SIZE,    120
.equ TINYELF_MAX_PAYLOAD, 1048576

.section .rodata
msg_usage:
    .ascii "usage: tinyelf <in.bin> <out.elf> [entry_hex] | tinyelf -i <in> -o <out> [-e <hex>]\n"
.equ msg_usage_len, . - msg_usage

msg_ver:
    .ascii "tinyelf 0.1.0 (pure x86_64 assembly, 120-byte ELF64 header)\n"
.equ msg_ver_len, . - msg_ver

err_open_in:
    .ascii "tinyelf: error: cannot open input file\n"
.equ err_open_in_len, . - err_open_in

err_empty:
    .ascii "tinyelf: error: input payload is empty\n"
.equ err_empty_len, . - err_empty

err_oversize:
    .ascii "tinyelf: error: payload exceeds 1 MiB limit\n"
.equ err_oversize_len, . - err_oversize

err_entry:
    .ascii "tinyelf: error: invalid entry offset\n"
.equ err_entry_len, . - err_entry

err_open_out:
    .ascii "tinyelf: error: cannot create output file\n"
.equ err_open_out_len, . - err_open_out

err_write:
    .ascii "tinyelf: error: failed to write output file\n"
.equ err_write_len, . - err_write

msg_ok:
    .ascii "tinyelf: wrote executable ELF64\n"
.equ msg_ok_len, . - msg_ok

.section .bss
.align 8
tinyelf_hdr:
    .space 120
tinyelf_buf:
    .space 1048577              # 1 MiB + 1 byte for overflow detection

.section .text

# tinyelf_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
tinyelf_write_all:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq  %rdi, %rbx
    movq  %rsi, %r12
    movq  %rdx, %r13
.Lwa_loop:
    testq %r13, %r13
    jz    .Lwa_ok
    movq  $SYS_WRITE, %rax
    movq  %rbx, %rdi
    movq  %r12, %rsi
    movq  %r13, %rdx
    syscall
    cmpq  $0, %rax
    jle   .Lwa_err
    addq  %rax, %r12
    subq  %rax, %r13
    jmp   .Lwa_loop
.Lwa_ok:
    xorq  %rax, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.Lwa_err:
    movq  $-1, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

# tinyelf_parse_hex(rdi=str) -> rax = value, rdx = 0 ok / -1 err
tinyelf_parse_hex:
    xorq  %rax, %rax
    xorq  %rcx, %rcx
    # Skip optional "0x" or "0X"
    cmpb  $'0', 0(%rdi)
    jne   .Lph_loop
    movzbl 1(%rdi), %edx
    cmpb  $'x', %dl
    je    .Lph_skip2
    cmpb  $'X', %dl
    jne   .Lph_loop
.Lph_skip2:
    addq  $2, %rdi
.Lph_loop:
    movzbl (%rdi), %edx
    testb %dl, %dl
    jz    .Lph_done
    cmpb  $'0', %dl
    jb    .Lph_err
    cmpb  $'9', %dl
    jbe   .Lph_dig
    cmpb  $'a', %dl
    jb    .Lph_chk_up
    cmpb  $'f', %dl
    ja    .Lph_err
    subb  $('a' - 10), %dl
    jmp   .Lph_acc
.Lph_chk_up:
    cmpb  $'A', %dl
    jb    .Lph_err
    cmpb  $'F', %dl
    ja    .Lph_err
    subb  $('A' - 10), %dl
    jmp   .Lph_acc
.Lph_dig:
    subb  $'0', %dl
.Lph_acc:
    shlq  $4, %rax
    movzbq %dl, %rdx
    orq   %rdx, %rax
    incq  %rcx
    incq  %rdi
    jmp   .Lph_loop
.Lph_done:
    testq %rcx, %rcx
    jz    .Lph_err
    xorq  %rdx, %rdx
    ret
.Lph_err:
    movq  $-1, %rdx
    ret

# tinyelf_build_header(rdi=payload_size, rsi=entry_offset)
# Writes 120-byte ELF64 header (64B Ehdr + 56B Phdr) into tinyelf_hdr.
.globl tinyelf_build_header
tinyelf_build_header:
    leaq  tinyelf_hdr(%rip), %r8
    # Zero 120 bytes (15 qwords)
    xorq  %rcx, %rcx
.Lbh_z:
    movq  $0, (%r8,%rcx,8)
    incq  %rcx
    cmpq  $15, %rcx
    jb    .Lbh_z

    # Elf64_Ehdr (64 bytes)
    movl  $0x464c457f, 0(%r8)       # \x7fELF
    movb  $2, 4(%r8)                # ELFCLASS64
    movb  $1, 5(%r8)                # ELFDATA2LSB
    movb  $1, 6(%r8)                # EV_CURRENT
    movw  $2, 16(%r8)               # ET_EXEC
    movw  $62, 18(%r8)              # EM_X86_64
    movl  $1, 20(%r8)               # e_version = 1
    leaq  TINYELF_BASE_VADDR + TINYELF_HDR_SIZE(%rsi), %rax
    movq  %rax, 24(%r8)             # e_entry
    movq  $64, 32(%r8)              # e_phoff = 64
    movw  $64, 52(%r8)              # e_ehsize = 64
    movw  $56, 54(%r8)              # e_phentsize = 56
    movw  $1, 56(%r8)               # e_phnum = 1

    # Elf64_Phdr at offset 64 (56 bytes)
    movl  $1, 64(%r8)               # p_type = PT_LOAD
    movl  $5, 68(%r8)               # p_flags = PF_R | PF_X
    movq  $0, 72(%r8)               # p_offset = 0
    movq  $TINYELF_BASE_VADDR, 80(%r8)  # p_vaddr
    movq  $TINYELF_BASE_VADDR, 88(%r8)  # p_paddr
    leaq  TINYELF_HDR_SIZE(%rdi), %rax
    movq  %rax, 96(%r8)             # p_filesz
    movq  %rax, 104(%r8)            # p_memsz
    movq  $0x1000, 112(%r8)         # p_align = 4096
    ret

.globl _start
_start:
    movq  0(%rsp), %r12             # argc
    leaq  8(%rsp), %r13             # argv
    xorq  %r14, %r14                # in_path
    xorq  %r15, %r15                # out_path
    xorq  %rbp, %rbp                # entry_offset = 0

    cmpq  $2, %r12
    jb    .Lusage

    # Check --help / -h / --version / -V
    movq  8(%r13), %rdi
    cmpb  $'-', 0(%rdi)
    jne   .Lpos_args
    cmpb  $'h', 1(%rdi)
    je    .Lusage_ok
    cmpb  $'V', 1(%rdi)
    je    .Lshow_ver
    cmpb  $'-', 1(%rdi)
    jne   .Lflag_parse
    cmpb  $'h', 2(%rdi)
    je    .Lusage_ok
    cmpb  $'v', 2(%rdi)
    je    .Lshow_ver
    jmp   .Lusage

.Lflag_parse:
    movq  $1, %rbx
.Lfl_loop:
    cmpq  %r12, %rbx
    jae   .Largs_ready
    movq  (%r13,%rbx,8), %rdi
    cmpb  $'-', 0(%rdi)
    jne   .Lusage
    movzbl 1(%rdi), %eax
    cmpb  $0, 2(%rdi)
    jne   .Lusage
    incq  %rbx
    cmpq  %r12, %rbx
    jae   .Lusage
    movq  (%r13,%rbx,8), %rsi
    incq  %rbx
    cmpb  $'i', %al
    je    .Lfl_in
    cmpb  $'o', %al
    je    .Lfl_out
    cmpb  $'e', %al
    je    .Lfl_ent
    jmp   .Lusage
.Lfl_in:
    movq  %rsi, %r14
    jmp   .Lfl_loop
.Lfl_out:
    movq  %rsi, %r15
    jmp   .Lfl_loop
.Lfl_ent:
    movq  %rsi, %rdi
    call  tinyelf_parse_hex
    testq %rdx, %rdx
    jnz   .Lerr_ent
    movq  %rax, %rbp
    jmp   .Lfl_loop

.Lpos_args:
    cmpq  $3, %r12
    jb    .Lusage
    movq  8(%r13), %r14             # in_path
    movq  16(%r13), %r15            # out_path
    cmpq  $4, %r12
    jb    .Largs_ready
    movq  24(%r13), %rdi
    call  tinyelf_parse_hex
    testq %rdx, %rdx
    jnz   .Lerr_ent
    movq  %rax, %rbp

.Largs_ready:
    testq %r14, %r14
    jz    .Lusage
    testq %r15, %r15
    jz    .Lusage

    # Open input raw code file
    movq  $SYS_OPEN, %rax
    movq  %r14, %rdi
    movq  $O_RDONLY, %rsi
    xorq  %rdx, %rdx
    syscall
    testq %rax, %rax
    js    .Lerr_open_in
    movq  %rax, %rbx                # in_fd

    # Read up to TINYELF_MAX_PAYLOAD + 1 bytes
    xorq  %r12, %r12                # total bytes read
.Lrd_loop:
    movq  $TINYELF_MAX_PAYLOAD + 1, %rdx
    subq  %r12, %rdx
    jz    .Lrd_done
    movq  $SYS_READ, %rax
    movq  %rbx, %rdi
    leaq  tinyelf_buf(%rip), %rsi
    addq  %r12, %rsi
    syscall
    cmpq  $0, %rax
    jle   .Lrd_done
    addq  %rax, %r12
    jmp   .Lrd_loop
.Lrd_done:
    movq  $SYS_CLOSE, %rax
    movq  %rbx, %rdi
    syscall

    testq %r12, %r12
    jz    .Lerr_empty
    cmpq  $TINYELF_MAX_PAYLOAD, %r12
    ja    .Lerr_oversize
    cmpq  %r12, %rbp
    jae   .Lerr_ent

    # Build 120-byte ELF64 header
    movq  %r12, %rdi
    movq  %rbp, %rsi
    call  tinyelf_build_header

    # Open output file with 0755
    movq  $SYS_OPEN, %rax
    movq  %r15, %rdi
    movq  $O_WRCREAT, %rsi
    movq  $MODE_EXEC, %rdx
    syscall
    testq %rax, %rax
    js    .Lerr_open_out
    movq  %rax, %rbx                # out_fd

    # Write 120-byte header
    movq  %rbx, %rdi
    leaq  tinyelf_hdr(%rip), %rsi
    movq  $TINYELF_HDR_SIZE, %rdx
    call  tinyelf_write_all
    testq %rax, %rax
    js    .Lerr_write

    # Write raw payload
    movq  %rbx, %rdi
    leaq  tinyelf_buf(%rip), %rsi
    movq  %r12, %rdx
    call  tinyelf_write_all
    testq %rax, %rax
    js    .Lerr_write

    movq  $SYS_CLOSE, %rax
    movq  %rbx, %rdi
    syscall

    # Ensure executable permission bits
    movq  $SYS_CHMOD, %rax
    movq  %r15, %rdi
    movq  $MODE_EXEC, %rsi
    syscall

    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_ok(%rip), %rsi
    movq  $msg_ok_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lshow_ver:
    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_ver(%rip), %rsi
    movq  $msg_ver_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lusage_ok:
    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_usage(%rip), %rsi
    movq  $msg_usage_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lusage:
    leaq  msg_usage(%rip), %rsi
    movq  $msg_usage_len, %rdx
    jmp   .Ldie
.Lerr_open_in:
    leaq  err_open_in(%rip), %rsi
    movq  $err_open_in_len, %rdx
    jmp   .Ldie
.Lerr_empty:
    leaq  err_empty(%rip), %rsi
    movq  $err_empty_len, %rdx
    jmp   .Ldie
.Lerr_oversize:
    leaq  err_oversize(%rip), %rsi
    movq  $err_oversize_len, %rdx
    jmp   .Ldie
.Lerr_ent:
    leaq  err_entry(%rip), %rsi
    movq  $err_entry_len, %rdx
    jmp   .Ldie
.Lerr_open_out:
    leaq  err_open_out(%rip), %rsi
    movq  $err_open_out_len, %rdx
    jmp   .Ldie
.Lerr_write:
    leaq  err_write(%rip), %rsi
    movq  $err_write_len, %rdx
.Ldie:
    movq  $SYS_WRITE, %rax
    movq  $2, %rdi
    syscall
    movq  $SYS_EXIT, %rax
    movq  $1, %rdi
    syscall
