import avl
from tb.uart.UartSeqItem import UartSeqItem


class UartTxByteSequence(avl.Sequence):
    def __init__(self, name: str, parent: avl.Component, data: int | None = None) -> None:
        super().__init__(name, parent)

        self.data = data

    async def body(self) -> None:
        data_width = self.get_sequencer().cfg.data_width

        item = UartSeqItem("item", self)
        item.data_width = data_width

        await self.start_item(item)
        item.randomize(data=self.data)
        await self.finish_item(item)
