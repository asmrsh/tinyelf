.ifndef TINYELF_INC
.equ TINYELF_INC, 1

.equ TINYELF_BASE_VADDR,  0x400000
.equ TINYELF_HDR_SIZE,    120       # 64-byte Elf64_Ehdr + 56-byte Elf64_Phdr
.equ TINYELF_MAX_PAYLOAD, 1048576   # 1 MiB max raw payload

.endif
