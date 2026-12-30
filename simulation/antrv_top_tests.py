from tb.utils.elf_utils import TestConfig

act4_elfs_dir = "riscv-arch-test/work/antrv_rv32i_Zicsr/elfs/rv32i"
firmware_elfs_dir = "../code/build"

tests: dict[str, list[TestConfig]] = {
    "test_firmware": [
        {
            "directory": act4_elfs_dir,
            "pattern": "**/*.elf",
            "variables": {"env.cfg.verbose": True, "*.disable_cpu_scoreboard": False},
        },
        {
            "directory": firmware_elfs_dir,
            "pattern": "*malloc*.elf",
        },
    ],
    "test_gpio": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*gpio*.elf",
        }
    ],
    "test_uart": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*uart*.elf",
            "variables": {"env.uart_agt.cfg.verbose": True},
        }
    ],
    "test_hello_world": [
        {
            "directory": firmware_elfs_dir,
            "pattern": "*hello_world*.elf",
        }
    ],
}
