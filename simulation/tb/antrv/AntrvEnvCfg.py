import avl
from tb.antrv.AntrvInterface import AntrvInterface


class AntrvEnvCfg(avl.Object):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        # ------------------------------------------ Clock frequency in MHz ------------------------------------------ #
        self.clk_freq_mhz = 25

        # ------------------------------------------- Reset duration in ns ------------------------------------------- #
        self.rst_duration_ns = 160

        # -------------------------------------------- Timeout time in ms -------------------------------------------- #
        self.timeout_ms = 80

        # ------------------------------------------------ ELF input ------------------------------------------------- #
        self.elf = avl.Factory.get_variable(f"{self.get_full_name()}.elf")

        # --------------------------------------- CPU configuration parameters --------------------------------------- #
        self.verbose = avl.Factory.get_variable(f"{self.get_full_name()}.verbose", False)
        self.disable_cpu_scoreboard = avl.Factory.get_variable(f"{self.get_full_name()}.disable_cpu_scoreboard", True)

        # ------------------------------------------------ Interface ------------------------------------------------- #
        self.interface = AntrvInterface("interface", self)

        # ------------------------------------------------ Memory map ------------------------------------------------ #
        self.memory_map = {
            "rom": {
                "base": 0x80000000,
                "size": 0x100000,
                "permissions": "x",
            },
            "ram": {
                "base": 0x80100000,
                "size": 0x80000,
                "permissions": "rw",
            },
        }
