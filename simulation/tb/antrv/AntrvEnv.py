import avl
from cocotb import start_soon
from cocotb.triggers import Event
from tb.antrv.AntrvEnvCfg import AntrvEnvCfg
from tb.antrv.AntrvMonitor import AntrvMonitor
from tb.components.ElfLoader import ElfLoader
from tb.components.SailReference import SailReference
from tb.components.Scoreboard import Scoreboard
from tb.gpio.GpioAgent import GpioAgent
from tb.uart.UartAgent import UartAgent


class AntrvEnv(avl.Env):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        self.ready = Event()
        self._create_components()
        self._configure_components()
        self._connect_components()

    def _create_components(self) -> None:
        # The shared configuration owns the DUT interface and memory map.
        self.cfg = AntrvEnvCfg("cfg", self)
        self.elf_loader = ElfLoader("elf_loader", self)

        # Peripheral agents create drivers and sequencers only when active.
        self.gpio_agt = GpioAgent("gpio_agt", self)
        self.uart_agt = UartAgent("uart_agt", self)

        # Create CPU and UART scoreboards only when their comparisons are configured.
        self.cpu_mon = AntrvMonitor("cpu_mon", self)
        if not self.cfg.disable_cpu_scoreboard:
            self.sail_ref = SailReference("sail_ref", self, self.cfg.elf)
            self.cpu_scb = Scoreboard("cpu_scb", self)

        if self.uart_agt.cfg.is_active:
            self.uart_scb = Scoreboard("uart_scb", self)

    def _configure_components(self) -> None:
        # Give the ELF loader access to the DUT memories described by the config.
        self.elf_loader.elf = self.cfg.elf
        self.elf_loader.memories_map = self.cfg.memory_map
        self.elf_loader.rom = self.cfg.interface.rom
        self.elf_loader.ram = self.cfg.interface.ram

        # Connect the agents and CPU monitor to the shared DUT interface/config.
        self.gpio_agt.cfg.interface = self.cfg.interface
        self.uart_agt.cfg.interface = self.cfg.interface
        self.cpu_mon.cfg = self.cfg

    def _connect_components(self) -> None:
        # Compare Sail's reference transactions against transactions observed on the CPU.
        if not self.cfg.disable_cpu_scoreboard:
            self.sail_ref.item_export.connect(self.cpu_scb.before_port)
            self.cpu_mon.item_export.connect(self.cpu_scb.after_port)

        if self.uart_agt.cfg.is_active:
            # Compare UART sequences sent to the DUT against transactions observed by its monitor.
            self.uart_agt.sqr.seq_item_export.connect(self.uart_scb.before_port)
            self.uart_agt.mon.item_export.connect(self.uart_scb.after_port)

    async def run_phase(self):
        start_soon(self.timeout(self.cfg.timeout_ms, "ms"))
        start_soon(self.ticker(5, ".", "ms"))
        # Setup clock
        start_soon(self.clock(self.cfg.interface.clk, self.cfg.clk_freq_mhz))
        await start_soon(self.async_reset(self.cfg.interface.rstn, self.cfg.rst_duration_ns, "ns", False))

        # Load elf to DUT memory
        self.elf_loader.load()
        self.ready.set()
