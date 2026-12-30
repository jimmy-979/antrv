import avl
from tb.gpio.GpioInterface import GpioInterface


class GpioAgentCfg(avl.Object):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        # --------------------------------------------- Number of GPIOs ---------------------------------------------- #
        self.n_gpios = 8

        # ---------------------------------------------- Agent activity ---------------------------------------------- #
        self.is_active = avl.Factory.get_variable(f"{self.get_full_name()}.is_active", True)

        # ------------------------------------------------ Interface ------------------------------------------------- #
        self.interface = GpioInterface("interface", self)
