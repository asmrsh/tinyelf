# `tinyelf`

<!-- readmeter:views -->
![README](https://github.com/LIghtJUNction/gh-readmeter/releases/download/portfolio-readmeters/repo-1479896149.gif)![README views (estimated)](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fapi.github.com%2Frepos%2FLIghtJUNction%2Fgh-readmeter%2Freleases%2Fassets%2F872175383&query=%24.download_count&label=README%20%E6%9F%A5%E7%9C%8B%E6%AC%A1%E6%95%B0%EF%BC%88%E4%BC%B0%E7%AE%97%EF%BC%89&style=flat-square&labelColor=24292f&color=087f70)
<!-- /readmeter:views -->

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
