from random import randint

import cocotb
from cocotb.triggers import Timer
from colorama import Fore, Style
from tb.antrv.AntrvEnv import AntrvEnv
from tb.gpio.GpioSequence import GpioSequence
from tb.utils.elf_utils import elf_cases, missing_elf_inputs
from tb.utils.test_utils import configure_elf_test, no_logged_errors, run_env

from simulation.antrv_top_tests import tests

TEST_SET = __name__.rsplit(".", maxsplit=1)[-1]
MISSING_TEST_INPUTS = missing_elf_inputs(tests, TEST_SET)


@cocotb.test()
@cocotb.parametrize(elf=elf_cases(tests, TEST_SET))
async def test_gpio(dut, elf):
    configure_elf_test(dut, elf)

    with no_logged_errors():
        env = AntrvEnv("env", None)

        async def stimulus():
            await env.ready.wait()

            for i in range(randint(50, 100)):
                await Timer(randint(1_000, 100_000), unit="ps")

                cocotb.log.info(f"{Fore.BLUE}Iteration {i + 1}{Style.RESET_ALL}")

                seq = GpioSequence("seq", None)
                input_value = randint(0, 0xF)
                seq.data = input_value
                seq.set_sequencer(env.gpio_agt.sqr)
                await seq.start()

                # gpio_c_test.c configures pins [3:0] as inputs and mirrors
                # their value onto pins [7:4].  The sequence has completed
                # here, so the external driver has released pins [3:0].
                expected_output = input_value << 4
                actual_output = int(env.cfg.interface.gpios.value) & 0xF0
                assert actual_output == expected_output, (
                    f"{Fore.RED}GPIO mirror mismatch: drove {input_value:04b}; "
                    f"expected output {expected_output >> 4:04b}, got "
                    f"{actual_output >> 4:04b}{Style.RESET_ALL}"
                )

        await run_env(env, stimulus())
