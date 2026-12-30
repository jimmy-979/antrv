from random import randint

import cocotb
from cocotb.triggers import Timer
from colorama import Fore, Style
from tb.antrv.AntrvEnv import AntrvEnv
from tb.uart.UartSequence import UartTxByteSequence
from tb.utils.elf_utils import elf_cases, missing_elf_inputs
from tb.utils.test_utils import configure_elf_test, no_logged_errors, run_env

from simulation.antrv_top_tests import tests

TEST_SET = __name__.rsplit(".", maxsplit=1)[-1]
MISSING_TEST_INPUTS = missing_elf_inputs(tests, TEST_SET)


@cocotb.test()
@cocotb.parametrize(elf=elf_cases(tests, TEST_SET))
async def test_uart(dut, elf):
    configure_elf_test(dut, elf)

    with no_logged_errors():
        env = AntrvEnv("env", None)

        async def stimulus():
            await env.ready.wait()

            for i in range(randint(100, 200)):
                await Timer(randint(0, 100_000), unit="ps")

                cocotb.log.info(f"{Fore.BLUE}Iteration {i + 1}{Style.RESET_ALL}")

                seq = UartTxByteSequence("seq", None)
                seq.set_sequencer(env.uart_agt.sqr)
                await seq.start()

        await run_env(env, stimulus())
