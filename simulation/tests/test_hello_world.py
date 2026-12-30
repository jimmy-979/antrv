import cocotb
from avl import List
from colorama import Fore, Style
from tb.antrv.AntrvEnv import AntrvEnv
from tb.utils.elf_utils import elf_cases, missing_elf_inputs
from tb.utils.test_utils import configure_elf_test, no_logged_errors, run_env

from simulation.antrv_top_tests import tests

TEST_SET = __name__.rsplit(".", maxsplit=1)[-1]
MISSING_TEST_INPUTS = missing_elf_inputs(tests, TEST_SET)


@cocotb.test()
@cocotb.parametrize(elf=elf_cases(tests, TEST_SET))
async def test_hello_world(dut, elf):
    configure_elf_test(dut, elf)

    with no_logged_errors():
        env = AntrvEnv("env", None)

        tx_item_port = List()
        env.uart_agt.mon.tx_item_export.connect(tx_item_port)

        async def stimulus():
            await env.ready.wait()

            expected_msg = b"Hello, world!\n"
            actual_msg = b""
            while len(actual_msg) < len(expected_msg):
                item = await tx_item_port.blocking_get()
                actual_msg += bytes([item.data])

            assert actual_msg == expected_msg, (
                f"{Fore.RED}UART message mismatch: expected {expected_msg!r}, got {actual_msg!r}{Style.RESET_ALL}"
            )

        await run_env(env, stimulus())
