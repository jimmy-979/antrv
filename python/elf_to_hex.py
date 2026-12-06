import argparse
import sys
from pathlib import Path

from elftools.common.exceptions import ELFError
from elftools.elf.elffile import ELFFile

ROM_BASE = 0x80000000
RAM_BASE = 0x80100000
DEFAULT_ROM_SIZE = 0x100000
DEFAULT_RAM_SIZE = 0x80000


def memory_images(
    path: Path,
    rom_size: int = DEFAULT_ROM_SIZE,
    ram_size: int = DEFAULT_RAM_SIZE,
) -> dict[str, bytearray]:
    """Load ELF segments after validating them against the selected memory sizes."""
    memory_map = {"rom": (ROM_BASE, rom_size), "ram": (RAM_BASE, ram_size)}
    images = {name: bytearray(size) for name, (_, size) in memory_map.items()}
    load_segments = 0

    with path.open("rb") as stream:
        elf = ELFFile(stream)
        if (
            elf.elfclass != 32
            or not elf.little_endian
            or elf["e_machine"] != "EM_RISCV"
            or elf["e_type"] != "ET_EXEC"
        ):
            raise ValueError("Expected an executable RV32 little-endian ELF")
        if elf["e_entry"] != ROM_BASE:
            raise ValueError("ELF entry must match the CPU reset address 0x80000000")

        for segment in elf.iter_segments():
            if segment["p_type"] != "PT_LOAD":
                continue

            address = segment["p_paddr"]
            filesz = segment["p_filesz"]
            memsz = segment["p_memsz"]
            if filesz > memsz:
                raise ValueError("ELF load segment file size exceeds memory size")
            if memsz == 0:
                continue

            for name, (base, size) in memory_map.items():
                if base <= address and address + memsz <= base + size:
                    data = segment.data()
                    if len(data) != filesz:
                        raise ValueError("Truncated ELF load segment")
                    offset = address - base
                    images[name][offset : offset + memsz] = data + bytes(memsz - filesz)
                    load_segments += 1
                    break
            else:
                raise ValueError(
                    f"ELF load segment does not fit ROM or RAM: "
                    f"0x{address:08x} + 0x{memsz:x} bytes"
                )

    if load_segments == 0:
        raise ValueError("ELF contains no nonempty load segments")
    return images


def write_hex(path: Path, data: bytearray) -> None:
    """Write little-endian 32-bit words, indexed relative to each memory base."""
    with path.open("w", encoding="ascii") as stream:
        stream.write("@00000000\n")
        for offset in range(0, len(data), 4):
            word = int.from_bytes(data[offset : offset + 4], byteorder="little")
            stream.write(f"{word:08x}\n")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Convert ELF to ROM/RAM readmemh files"
    )
    parser.add_argument("elf", type=Path)
    parser.add_argument("--rom", type=Path, required=True)
    parser.add_argument("--ram", type=Path, required=True)
    parser.add_argument("--rom-size", type=int, default=DEFAULT_ROM_SIZE)
    parser.add_argument("--ram-size", type=int, default=DEFAULT_RAM_SIZE)
    args = parser.parse_args()

    try:
        images = memory_images(args.elf, args.rom_size, args.ram_size)
        write_hex(args.rom, images["rom"])
        write_hex(args.ram, images["ram"])
    except (OSError, ELFError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
