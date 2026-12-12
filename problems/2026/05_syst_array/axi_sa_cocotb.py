import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge, Timer
from cocotbext.axi import AxiBus, AxiRam


def matmul(a, b):
    return [[sum(x * y for x, y in zip(row, col)) for col in zip(*b)] for row in a]

BASE_ADDR_A = 0x0000
BASE_ADDR_B = 0x1000
BASE_ADDR_C = 0x2000

class TB:
    def __init__(self, dut):
        self.dut = dut
    
        self.axi_ram = AxiRam(
            AxiBus.from_prefix(dut, "m_axi"),
            dut.clk,
            dut.rst_n,
            reset_active_level=False,
            size = 2 ** 14
        )

        cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())

    async def reset(self):
        self.dut.rst_n.setimmediatevalue(0)
        await RisingEdge(self.dut.clk)
        self.dut.rst_n.value = 1
        await RisingEdge(self.dut.clk)


    def load_matrix(self, addr, matrix, *, by_column=False):
        vectors = zip(*matrix) if by_column else matrix

        words = [value & 0xFFFF for vector in vectors for value in vector]

        self.axi_ram.write_words(addr, words, ws=2, byteorder="little")

    def read_matrix(self, addr, size=4):
        return [
            self.axi_ram.read_words(addr + row * size * 2, size, ws=2)
            for row in range(size)
        ]

    async def start_b(self):
        self.dut.i_start_b.value = 1
        await RisingEdge(self.dut.clk)
        self.dut.i_start_b.value = 0

        await FallingEdge(self.dut.o_done)

    async def start_c(self):
        assert 1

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

    tb.dut.i_addr_a.value = BASE_ADDR_A; 
    tb.dut.i_addr_b.value = BASE_ADDR_B;
    tb.dut.i_addr_c.value = BASE_ADDR_C;

    tb.load_matrix(BASE_ADDR_A, a)
    tb.load_matrix(BASE_ADDR_B, b, by_column=True)

    tb.dut.i_start_b.value = 1
    await RisingEdge(tb.dut.clk)
    tb.dut.i_start_b.value = 0

    await RisingEdge(tb.dut.clk)

    assert int(tb.dut.o_busy.value) == 1

    await FallingEdge(tb.dut.o_done) 

    tb.dut.i_start_c.value = 1
    await RisingEdge(tb.dut.clk)
    tb.dut.i_start_c.value = 0

    await RisingEdge(tb.dut.clk)

    assert int(tb.dut.o_busy.value) == 1

    await FallingEdge(tb.dut.o_done) 

    tb.axi_ram.hexdump(BASE_ADDR_C, 64)

    actual = tb.read_matrix(BASE_ADDR_C)

    expected = matmul(a, b)

    assert actual == expected, f"Expected {expected}, got {actual}"


@cocotb.test()
async def test_matmul_stress_with_axi_stalls(dut):
    seed = 0x5A17
    rng = random.Random(seed)
    size = 4
    case_count = 64
    tb = TB(dut)
    dut.i_start_b.value = 0
    dut.i_start_c.value = 0
    await tb.reset()

    def pauses(channel_seed):
        channel_rng = random.Random(channel_seed)
        while True:
            for _ in range(channel_rng.randrange(9)):
                yield True
            yield False

    ram = tb.axi_ram
    channels = (
        ram.read_if.ar_channel,
        ram.read_if.r_channel,
        ram.write_if.aw_channel,
        ram.write_if.w_channel,
        ram.write_if.b_channel,
    )
    for index, channel in enumerate(channels):
        channel.set_pause_generator(pauses(seed + index + 1))

    async def run_command(start, final_transfer, context):
        await FallingEdge(dut.clk)
        assert not int(dut.o_busy.value), f"{context}: DUT is still busy"
        start.value = 1
        await FallingEdge(dut.clk)
        start.value = 0

        transferred = False
        for _ in range(256):
            # Sample the handshake before the rising edge, then sample the FSM outputs.
            transferred |= all(int(signal.value) for signal in final_transfer)
            await RisingEdge(dut.clk)
            await ReadOnly()
            if int(dut.o_done.value):
                assert transferred, f"{context}: o_done before the final AXI handshake"
                await FallingEdge(dut.clk)
                return
            await FallingEdge(dut.clk)
        raise AssertionError(f"{context}: no o_done after 256 cycles")

    def random_matrix():
        return [[rng.randrange(512) for _ in range(size)] for _ in range(size)]

    read_completion = (dut.m_axi_rvalid, dut.m_axi_rready, dut.m_axi_rlast)
    write_completion = (dut.m_axi_bvalid, dut.m_axi_bready)
    matrix_bytes = size * size * 2

    for case in range(case_count):
        context = f"seed=0x{seed:X}, case={case}"
        if case % 4 == 0:
            b = random_matrix()
            addr_b = BASE_ADDR_B + rng.randrange(0, 512, matrix_bytes)
            tb.load_matrix(addr_b, b, by_column=True)
            dut.i_addr_b.value = addr_b
            await run_command(dut.i_start_b, read_completion, f"{context}, load B")

        a = random_matrix()
        addr_a = BASE_ADDR_A + rng.randrange(0, 512, matrix_bytes)
        addr_c = BASE_ADDR_C + rng.randrange(0, 512, matrix_bytes)
        tb.load_matrix(addr_a, a)
        ram.write(addr_c, b"\xFF" * matrix_bytes)
        dut.i_addr_a.value = addr_a
        dut.i_addr_c.value = addr_c
        await run_command(dut.i_start_c, write_completion, f"{context}, write C")

        expected = [[value & 0xFFFF for value in row] for row in matmul(a, b)]
        actual = tb.read_matrix(addr_c, size)
        assert actual == expected, (
            f"{context}: A=0x{addr_a:X}, B=0x{addr_b:X}, C=0x{addr_c:X}; "
            f"expected {expected}, got {actual}"
        )

    dut._log.info("Passed %d matrix products with AXI stalls (seed=0x%X)",
                  case_count, seed)
