from random import Random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge
from cocotbext.axi import AxiStreamBus, AxiStreamSink, AxiStreamSource


class TB:
    def __init__(self, dut):
        self.dut = dut

        self.source = AxiStreamSource(
            AxiStreamBus.from_prefix(dut, "s_axis"),
            dut.clk,
            dut.rst_n,
            reset_active_level=False,
            byte_lanes=1,
        )
        self.sink = AxiStreamSink(
            AxiStreamBus.from_prefix(dut, "m_axis"),
            dut.clk,
            dut.rst_n,
            reset_active_level=False,
            byte_lanes=1,
        )

    async def reset(self):
        dut = self.dut
        dut.rst_n.value = 0
        Clock(dut.clk, 10, unit="ns").start()

        await FallingEdge(dut.clk)
        await FallingEdge(dut.clk)
        dut.rst_n.value = 1

    async def expect_words(self, words):
        for index, word in enumerate(words):
            frame = await self.sink.recv()
            assert list(frame.tdata) == [word], f"Word {index}: expected {word}, got {frame.tdata}"

    async def assert_idle(self):
        for _ in range(3):
            await FallingEdge(self.dut.clk)
            assert not int(self.dut.s_axis_tvalid.value), "Source kept driving TVALID"
            assert not int(self.dut.m_axis_tvalid.value), "Unexpected output between transfers"
        assert self.sink.empty(), "Sink received an extra word"


@cocotb.test(timeout_time=2000, timeout_unit="ns")
async def idle(dut):
    tb = TB(dut)
    await tb.reset()
    await tb.assert_idle()

    mask = (1 << len(dut.s_axis_tdata)) - 1
    for value in (0x12, 0x00, 0xA5, 0xFF):
        word = value & mask
        tb.source.pause = True
        await tb.source.send([word])
        await tb.assert_idle()
        tb.source.pause = False

        await tb.expect_words([word])
        await tb.source.wait()

    await tb.assert_idle()


@cocotb.test(timeout_time=2000, timeout_unit="ns")
async def backpressure(dut):
    tb = TB(dut)
    tb.sink.pause = True
    await tb.reset()

    depth = int(dut.DEPTH.value)
    mask = (1 << len(dut.s_axis_tdata)) - 1
    words = [index & mask for index in range(1, depth + 2)]
    await tb.source.send(words[:-1])
    await tb.source.wait()

    pending_word = words[-1]
    await tb.source.send([pending_word])
    await FallingEdge(dut.clk)
    while not int(dut.s_axis_tvalid.value):
        await FallingEdge(dut.clk)

    for _ in range(5):
        assert not int(dut.m_axis_tready.value), "Sink must be paused"
        assert int(dut.s_axis_tvalid.value) and int(dut.s_axis_tdata.value) == pending_word
        assert not int(dut.s_axis_tready.value), "A full FIFO asserted TREADY while the sink was stalled"
        assert int(dut.m_axis_tvalid.value), "Stalled output lost TVALID"
        assert int(dut.m_axis_tdata.value) == words[0], "Stalled output changed TDATA"
        await FallingEdge(dut.clk)

    tb.sink.pause = False
    await tb.expect_words(words)
    await tb.source.wait()
    await tb.assert_idle()


def random_pauses(seed):
    rng = Random(seed)
    while True:
        yield bool(rng.getrandbits(1))


@cocotb.test(timeout_time=3000, timeout_unit="ns")
async def stress(dut):
    tb = TB(dut)
    await tb.reset()
    tb.source.set_pause_generator(random_pauses(1))
    tb.sink.set_pause_generator(random_pauses(2))

    rng = Random(42)
    words = [rng.getrandbits(len(dut.s_axis_tdata)) for _ in range(32)]
    await tb.source.send(words)
    await tb.expect_words(words)
    await tb.source.wait()

    tb.sink.clear_pause_generator()
    tb.sink.pause = False
    await tb.assert_idle()
