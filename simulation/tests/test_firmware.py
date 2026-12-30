import avl
import cocotb
from cocotb.triggers import RisingEdge
from colorama import Fore, Style
from tb.antrv.AntrvEnv import AntrvEnv
from tb.utils.elf_utils import (
    elf_cases,
    get_symbol_address,
    missing_elf_inputs,
    physical_to_local,
)
from tb.utils.test_utils import configure_elf_test, no_logged_errors, run_env

from simulation.antrv_top_tests import tests

TEST_SET = __name__.rsplit(".", maxsplit=1)[-1]
MISSING_TEST_INPUTS = missing_elf_inputs(tests, TEST_SET)


@cocotb.test()
@cocotb.parametrize(case=elf_cases(tests, TEST_SET))
async def test_firmware(dut, case):
    avl.Factory.set_variable("*.sail_ref.config", "act4_config/sail.json")
    elf = configure_elf_test(dut, case)

    with no_logged_errors():
        env = AntrvEnv("env", None)
        itf = env.cfg.interface

        async def drain_time():
            # Let the final instructions retire before ending the test
            for _ in range(2):
                while itf.get_curr_state() == "INSTR":
                    await RisingEdge(itf.clk)
                while itf.get_curr_state() != "INSTR":
                    await RisingEdge(itf.clk)
            await RisingEdge(itf.clk)

        async def wait_for_tohost():
            await env.ready.wait()

            tohost_phys_addr = get_symbol_address(elf, "tohost")
            mem_name, tohost_lcl_addr = physical_to_local(tohost_phys_addr, env.cfg.memory_map)
            assert mem_name.upper() == "RAM", (
                f"{Fore.RED}Expected to find tohost address in RAM but it was found in {mem_name.upper()}{Style.RESET_ALL}"
            )

            while True:
                tohost_data = int(env.cfg.interface.ram[tohost_lcl_addr >> 2].value)

                if tohost_data == 1:
                    await drain_time()
                    env.info(f"{Fore.GREEN}Test passed{Style.RESET_ALL}")
                    break

                elif tohost_data == 3:
                    await drain_time()
                    env.error(f"{Fore.RED}Test failed{Style.RESET_ALL}")
                    break

                await RisingEdge(env.cfg.interface.clk)

        await run_env(env, wait_for_tohost())
