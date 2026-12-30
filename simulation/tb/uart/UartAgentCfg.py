import avl
from tb.uart.UartInterface import UartInterface


class UartAgentCfg(avl.Object):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        # -------------------------------------- UART configuration parameters --------------------------------------- #
        self.data_width = 8  # Number of data bits per frame (5, 6, 7, 8, 9)
        self.baud_rate = 115200  # Communication speed (9600, 38400, 115200, etc.)
        self.verbose = avl.Factory.get_variable(f"{self.get_full_name()}.verbose", False)

        # ---------------------------------------------- Agent activity ---------------------------------------------- #
        self.is_active = avl.Factory.get_variable(f"{self.get_full_name()}.is_active", True)

        # ------------------------------------------------ Interface ------------------------------------------------- #
        self.interface = UartInterface("interface", self)
