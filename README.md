# `tinyelf`

Ultra-compact Linux x86_64 ELF64 executable generator in **100% pure GAS assembly** (zero libc). Wraps raw x86_64 machine code in a minimal **120-byte** ELF64 header (64B `Elf64_Ehdr` + 56B `Elf64_Phdr`) — producing ~165-byte runnable Linux executables instead of ~10 KiB `ld` outputs.

## Usage

```sh
asmr x tinyelf -- -i payload.bin -o hello.elf
./hello.elf
```

Or install globally:

```sh
asmr install tinyelf
tinyelf payload.bin hello.elf [entry_offset_hex]
```

## Build & Test

```sh
asmr sync
asmr build
bash tests/test_tinyelf.sh
```

## Documentation

[Project documentation](https://asmrsh.github.io/tinyelf/) is generated from the package manifest and assembly source. Run `asmr docs` to open the same reference locally.
