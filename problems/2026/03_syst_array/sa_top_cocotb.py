import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly, Timer


def matrix_product(a, b):
    return [[sum(x * y for x, y in zip(row, col)) for col in zip(*b)] for row in a]


class TB:
    def __init__(self, dut, size):
        self.dut = dut
        self.size = size
        self.lane_width = len(dut.i_data) // size
        self.lane_mask = (1 << self.lane_width) - 1
        self.cycle = 0
        self.received = []
        self.output_cycles = []

    async def reset(self):
        self.dut.rst_n.value = 0
        self.dut.i_load.value = 0
        self.dut.i_data.value = 0
        self.dut.i_vld.value = 0
        self.dut.i_rdy.value = 1
        Clock(self.dut.clk, 10, unit="ns").start(start_high=False)
        await FallingEdge(self.dut.clk)
        self.dut.rst_n.value = 1

    async def tick(self, words=None, load=False):
        self.cycle += 1
        self.dut.i_load.value = load
        self.dut.i_vld.value = words is not None
        self.dut.i_data.value = (
            sum(word << (lane * self.lane_width) for lane, word in enumerate(words))
            if words is not None
            else 0
        )
        await Timer(1, unit="ns")
        await ReadOnly()

        input_ready = bool(self.dut.o_rdy.value)
        if self.dut.o_vld.value and self.dut.i_rdy.value:
            packed_row = int(self.dut.o_data.value)
            self.received.append(
                [(packed_row >> (lane * self.lane_width)) & self.lane_mask
                 for lane in range(self.size)]
            )
            self.output_cycles.append(self.cycle)

        await FallingEdge(self.dut.clk)
        return input_ready

    async def send(self, words):
        for _ in range(4 * self.size):
            if await self.tick(words):
                return
        raise AssertionError(f"sa_top did not accept {words}")

    async def load_weights(self, b, b_idles):
        await self.tick(load=True)
        for column, words in enumerate(zip(*b)):
            if column in b_idles:
                await self.tick()
            await self.send(words)
        assert not self.received, "Loading B produced a valid output"

    async def send_rows(self, a, a_idles):
        row_cycles = []
        for index, row in enumerate(a):
            if index in a_idles:
                await self.tick()
            await self.send(row)
            row_cycles.append(self.cycle)
        return row_cycles

    async def matmul(self, a, b, expected, *, b_idles=(), a_idles=()):
        self.received.clear()
        self.output_cycles.clear()
        await self.load_weights(b, b_idles)
        row_cycles = await self.send_rows(a, a_idles)
        for _ in range(3 * self.size):
            await self.tick()

        assert self.received == expected, f"Expected C={expected}, got {self.received}"
        latency = self.output_cycles[0] - row_cycles[0]
        assert self.output_cycles == [cycle + latency for cycle in row_cycles], (
            f"Input idle timing changed: input cycles {row_cycles}, "
            f"output cycles {self.output_cycles}"
        )


@cocotb.test()
async def test_matmul_identity(dut):
    a = [[ 1,  0,  0,  0],
         [ 0,  1,  0,  0],
         [ 0,  0,  1,  0],
         [ 0,  0,  0,  1]]

    b = [[ 1,  2,  3,  4],
         [ 5,  6,  7,  8],
         [ 9, 10, 11, 12],
         [13, 14, 15, 16]]

    tb = TB(dut, len(b))
    await tb.reset()
    await tb.matmul(a, b, expected=b)


@cocotb.test()
async def test_matmul_with_idle(dut):
    a = [[1, 2, 3, 4],
         [0, 1, 0, 2],
         [4, 3, 2, 1],
         [2, 0, 1, 3]]

    b = [[2, 0, 1, 3],
         [1, 2, 4, 0],
         [3, 1, 0, 2],
         [0, 4, 2, 1]]

    tb = TB(dut, len(b))
    await tb.reset()
    await tb.matmul(a, b, expected=matrix_product(a, b), b_idles=(1,), a_idles=(1,))


@cocotb.test(skip=True)
async def test_rnd_matmul_1000(dut):
    size = 4
    rng = random.Random(0x5A17)
    tb = TB(dut, size)
    await tb.reset()

    for matrix_index in range(1000):
        a = [[rng.randrange(16) for _ in range(size)] for _ in range(size)]
        b = [[rng.randrange(16) for _ in range(size)] for _ in range(size)]
        b_idles = [index for index in range(size) if rng.random() < 0.35]
        a_idles = [index for index in range(size) if rng.random() < 0.35]

        try:
            await tb.matmul(a, b, matrix_product(a, b), b_idles=b_idles, a_idles=a_idles)
        except AssertionError as error:
            raise AssertionError(
                f"Random matrix case {matrix_index} failed. A={a}, B={b}"
            ) from error
        if matrix_index % 100 == 99:
            dut._log.info("Passed %d randomized matrix products", matrix_index + 1)


@cocotb.test()
async def test_credit_fifo_backpressure(dut):
    size = 4
    fifo_depth = 8  
    identity = [[int(row == column) for column in range(size)] for row in range(size)]
    rows = [[index + 1] * size for index in range(fifo_depth)]

    tb = TB(dut, size)
    await tb.reset()
    dut.i_rdy.value = 0
    assert await tb.tick(), "sa_top should be ready with an empty output FIFO"
    await tb.load_weights(identity, b_idles=())
    await tb.send_rows(rows, a_idles=())

    assert int(dut.o_rdy.value) == 0, "The eighth A row must reserve the last credit"
    dut._log.info("Cycle %d: o_rdy=0 after accepting the eighth A row", tb.cycle)

    pending_row = [fifo_depth + 1] * size
    for _ in range(3):
        assert not await tb.tick(pending_row), "sa_top accepted a ninth row with no credit"

    dut.i_rdy.value = 1
    await tb.send(pending_row)
    for _ in range(3 * size):
        await tb.tick()
    assert tb.received == rows + [pending_row], (
        f"Expected eight original rows and one retried row, got {tb.received}"
    )
