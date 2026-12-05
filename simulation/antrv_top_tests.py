from tb.utils.elf_utils import TestConfig

act4_elfs_dir = "riscv-arch-test/work/antrv/elfs/rv32i/I"
firmware_elfs_dir = "../code/build"

tests: dict[str, list[TestConfig]] = {
    "firmware_test": [
        {
            "directory": act4_elfs_dir,
            "pattern": "*.elf",
            "variables": {"*.cpu_verbose": True},
        },
        {
            "directory": firmware_elfs_dir,
            "pattern": "*malloc*.elf",
            "variables": {"*.disable_cpu_scoreboard": True, "*.cpu_verbose": True},
        },
    ],
    "test_gpio": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*gpio*.elf",
            "variables": {"*.disable_cpu_scoreboard": True},
        }
    ],
    "test_uart": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*uart*.elf",
            "variables": {"*.disable_cpu_scoreboard": True, "*.uart_verbose": True},
        }
    ],
    "test_hello_world": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*hello_world*.elf",
            "variables": {"*.disable_cpu_scoreboard": True},
        }
    ],
}
