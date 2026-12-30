import avl
from tb.gpio.GpioAgentCfg import GpioAgentCfg
from tb.gpio.GpioDriver import GpioDriver
from tb.gpio.GpioMonitor import GpioMonitor
from tb.gpio.GpioSequencer import GpioSequencer


class GpioAgent(avl.Agent):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        self.cfg = GpioAgentCfg("cfg", self)

        self.mon = GpioMonitor("mon", self)
        self.mon.cfg = self.cfg

        if self.cfg.is_active:
            self.drv = GpioDriver("drv", self)
            self.sqr = GpioSequencer("seq", self)

            self.drv.cfg = self.cfg
            self.sqr.cfg = self.cfg
            self.sqr.seq_item_export.connect(self.drv.seq_item_port)
