from enum import Enum

import avl


class State(Enum):
    INSTR = 0
    PC = 1
    ALU = 2
    LATCH_RF = 3


class AntrvInterface(avl.Object):
    def __init__(self, name: str, parent: avl.Component) -> None:
        super().__init__(name, parent)

        self.hdl = avl.Factory.get_variable(f"{self.get_full_name()}.hdl")

        self.clk = self.hdl.clk
        self.rstn = self.hdl.rst_n

        self.rom = self.hdl.inst_antrv.inst_rom.mem

        self.ram_we = self.hdl.inst_antrv.inst_ram.we_i
        self.ram_phys_waddr = self.hdl.inst_antrv.inst_cpu.dmem_addr_o
        self.ram_lcl_waddr = self.hdl.inst_antrv.inst_ram.waddr_i
        self.ram = self.hdl.inst_antrv.inst_ram.mem

        self.pc = self.hdl.inst_antrv.inst_cpu.pc
        self.instruction = self.hdl.inst_antrv.instr

        self.rf_we = self.hdl.inst_antrv.inst_cpu.inst_regfile.we_i
        self.rf_waddr = self.hdl.inst_antrv.inst_cpu.inst_regfile.waddr_i
        self.regs = self.hdl.inst_antrv.inst_cpu.inst_regfile.mem
        self.fp_we = self.hdl.inst_antrv.inst_cpu.fp_we
        self.fp_waddr = self.hdl.inst_antrv.inst_cpu.rd
        self.fp_flags_we = self.hdl.inst_antrv.inst_cpu.fp_flags_we
        self.fp_exception_flags = self.hdl.inst_antrv.inst_cpu.fp_exception_flags
        self.csr_fcsr = self.hdl.inst_antrv.inst_cpu.csr_fcsr

        self.csr_we = self.hdl.inst_antrv.inst_cpu.csr_we
        self.csr_write_data = self.hdl.inst_antrv.inst_cpu.csr_write_data
        self.csr_mstatus_fs = self.hdl.inst_antrv.inst_cpu.csr_mstatus_fs

        self.state = self.hdl.inst_antrv.inst_cpu.state

        self.gpios = self.hdl.gpio_pins
        self.gpio_drive_data = self.hdl.gpio_drive_data
        self.gpio_drive_enable = self.hdl.gpio_drive_enable

        self.uart_rx = self.hdl.uart_rx
        self.uart_tx = self.hdl.uart_tx

    @property
    def fp_regs(self):
        return self.hdl.inst_antrv.inst_cpu.gen_fp_regs.inst_fp_regfile.mem

    def get_curr_state(self) -> str:
        return State(self.state.value).name
