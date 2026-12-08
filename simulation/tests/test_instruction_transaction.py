import unittest
from unittest.mock import patch

from tb.components.InstructionTransaction import InstructionTransaction


class InstructionTransactionTest(unittest.TestCase):
    def test_csr_writes_are_compared(self):
        expected_write = {"name": "mepc", "address": 0x341, "value": 4}
        expected = InstructionTransaction("tr", None, 0, 0, [], [], [expected_write])

        for writes, matches in (
            ([expected_write.copy()], True),
            ([{**expected_write, "value": 8}], False),
            ([{**expected_write, "address": 0x342}], False),
            ([], False),
        ):
            with self.subTest(writes=writes):
                actual = InstructionTransaction("tr", None, 0, 0, [], [], writes)
                with patch.object(expected, "error"):
                    self.assertEqual(
                        expected.compare(actual, bidirectional=False), matches
                    )


if __name__ == "__main__":
    unittest.main()
