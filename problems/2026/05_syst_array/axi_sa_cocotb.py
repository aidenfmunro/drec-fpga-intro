import random
from itertools import repeat

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge
from cocotbext.axi import AxiBus, AxiRam

SIZE = 4
MATRIX_BYTES = SIZE * SIZE * 2
BASE_ADDR_A = 0x0000
BASE_ADDR_B = 0x1000
BASE_ADDR_C = 0x2000


def matmul(a, b):
    return [[sum(x * y for x, y in zip(row, col)) & 0xFFFF for col in zip(*b)]
            for row in a]


def pauses(seed):
    rng = random.Random(seed)
    while True:
        yield from repeat(True, rng.randrange(9))
        yield False


class TB:
    def __init__(self, dut):
        self.dut = dut
        self.axi_ram = AxiRam(
            AxiBus.from_prefix(dut, "m_axi"),
            dut.clk,
            dut.rst_n,
            reset_active_level=False,
            size=2**14,
        )
        Clock(dut.clk, 10, unit="ns").start()

    async def reset(self):
        self.dut.i_start_b.value = 0
        self.dut.i_start_c.value = 0
        self.dut.rst_n.value = 0
        await FallingEdge(self.dut.clk)
        self.dut.rst_n.value = 1
        await RisingEdge(self.dut.clk)

    def enable_stalls(self, seed):
        rd, wr = self.axi_ram.read_if, self.axi_ram.write_if

        channels = (rd.ar_channel, rd.r_channel, wr.aw_channel, wr.w_channel, wr.b_channel)

        for i, channel in enumerate(channels, start=1):
            channel.set_pause_generator(pauses(seed + i))

    async def run_command(self, start, ready, *final_transfer):
        dut = self.dut
        await FallingEdge(dut.clk)
        assert ready.value and not dut.o_busy.value
        start.value = 1
        await FallingEdge(dut.clk)
        start.value = 0
        assert dut.o_busy.value

        # Sample the handshake at the rising edge, then check registered o_done.
        transferred = False

        for _ in range(256):
            await RisingEdge(dut.clk)
            transferred |= all(signal.value for signal in final_transfer)
            await FallingEdge(dut.clk)
            if dut.o_done.value:
                assert transferred, "o_done before the final AXI handshake"
                return

        raise AssertionError(f"{start._name}: no o_done after 256 cycles")

    async def load_b(self, b, addr=BASE_ADDR_B):
        dut = self.dut
        columns = [x & 0xFFFF for col in zip(*b) for x in col]
        self.axi_ram.write_words(addr, columns, ws=2)
        dut.i_addr_b.value = addr
        await self.run_command(dut.i_start_b, dut.o_ready_b,
                                dut.m_axi_rvalid, dut.m_axi_rready, dut.m_axi_rlast)

    async def matmul(self, a, addr_a=BASE_ADDR_A, addr_c=BASE_ADDR_C):
        rows = [x & 0xFFFF for row in a for x in row]

        self.axi_ram.write_words(addr_a, rows, ws=2)
        self.axi_ram.write(addr_c, b"\xff" * MATRIX_BYTES)

        self.dut.i_addr_a.value = addr_a
        self.dut.i_addr_c.value = addr_c

        await self.run_command(self.dut.i_start_c, self.dut.o_ready_c, self.dut.m_axi_bvalid, self.dut.m_axi_bready)

        words = self.axi_ram.read_words(addr_c, SIZE * SIZE, ws=2)

        return [words[i:i + SIZE] for i in range(0, len(words), SIZE)]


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

    tb = TB(dut)
    await tb.reset()

    await tb.load_b(b)
    actual = await tb.matmul(a)
    assert actual == b


@cocotb.test()
async def test_matmul_stress_with_axi_stalls(dut):
    seed = 0x67
    rng = random.Random(seed)

    tb = TB(dut)
    await tb.reset()
    tb.enable_stalls(seed)

    def matrix():
        return [[rng.randrange(512) for _ in range(SIZE)] for _ in range(SIZE)]

    def address(base):
        return base + rng.randrange(0, 512, MATRIX_BYTES)

    for case in range(1000):
        if case % 4 == 0:
            b = matrix()
            addr_b = address(BASE_ADDR_B)
            await tb.load_b(b, addr_b)

        a = matrix()
        addr_a, addr_c = address(BASE_ADDR_A), address(BASE_ADDR_C)
        actual = await tb.matmul(a, addr_a, addr_c)

        expected = matmul(a, b)

        assert actual == expected, (
            f"seed={seed:#x}, case={case}, A={addr_a:#x}, B={addr_b:#x}, C={addr_c:#x}: "
            f"expected {expected}, got {actual}"
        )
