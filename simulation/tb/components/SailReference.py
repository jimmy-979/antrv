import os
from pathlib import Path

import avl
from avl import Port
from tb.components.InstructionTransaction import InstructionTransaction
from tb.utils.sail_utils import parse_sail_trace, run_sail


class SailReference(avl.Component):
    def __init__(self, name, parent, elf):
        super().__init__(name, parent)

        # Get the Sail configuration file.
        sail_config = avl.Factory.get_variable(f"{self.get_full_name()}.config")

        # Get trace from Sail
        trace = run_sail(elf, sail_config)

        # Save trace log (optional)
        trace_dir = Path(f"{os.getenv('SIM_BUILD')}/trace")
        trace_dir.mkdir(parents=True, exist_ok=True)
        Path(trace_dir / f"{Path(elf).stem}.log").write_text(trace)

        # Parse trace log
        self.parsed = parse_sail_trace(trace)
        self.debug(f"Sail trace metadata: {self.parsed['metadata']}")

        self.item_export = Port("item_export", self)

    async def run_phase(self):
        for insn in self.parsed["instructions"]:
            pc = insn["pc"]
            instruction = insn["word"]
            register_writes = insn["register_writes"]
            csr_writes = insn["csr_writes"]
            csr_address = instruction >> 20
            if instruction & 0x7F == 0x73 and (instruction >> 12) & 7 and csr_address in (1, 2, 3):
                # mstatush is not implemented; mstatus and the addressed CSR are checked.
                csr_writes = [write for write in csr_writes if write["address"] in (0x300, csr_address)]
            elif (
                instruction & 0xFFF0707F == 0xF0000053
                or instruction & 0x707F == 0x2007
                or instruction & 0xFE00007F == 0x20000053
            ):
                csr_writes = [write for write in csr_writes if write["address"] != 0x310]
            elif instruction & 0x7F in (0x43, 0x47, 0x4B, 0x4F) or instruction & 0xFE00007F in (
                0x00000053,
                0x08000053,
                0x10000053,
                0x18000053,
                0x28000053,
                0x58000053,
                0xA0000053,
                0xC0000053,
                0xD0000053,
            ):
                last_writes = {write["address"]: write for write in csr_writes}
                csr_writes = [last_writes[address] for address in (0x300, 0x001) if address in last_writes] + [
                    write for write in csr_writes if write["address"] not in (0x001, 0x003, 0x300, 0x310)
                ]

            memory_writes = []
            for memory_access in insn["memory_accesses"]:
                if memory_access["kind"] == "W":
                    memory_writes.append(
                        {
                            "address": memory_access["address"],
                            "value": memory_access["value"],
                        }
                    )

            tr = InstructionTransaction(
                "tr",
                None,
                pc,
                instruction,
                register_writes,
                memory_writes,
                csr_writes,
            )
            self.item_export.write(tr)
