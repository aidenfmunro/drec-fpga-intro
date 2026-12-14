import cocotb
from cocotb.triggers import FallingEdge, RisingEdge
from cocotbext.axi import AxiLiteBus, AxiLiteMaster, AxiResp

from axi_sa_cocotb import (
    BASE_ADDR_A, BASE_ADDR_B, BASE_ADDR_C, MATRIX_BYTES, SIZE, TB as AxiTB, matmul,
)

CTRL, STATUS, ADDR_A, ADDR_B, ADDR_C = 0x00, 0x04, 0x08, 0x0C, 0x10
START_B, START_C = 1, 2
READY_B, READY_C, BUSY = 1, 2, 4

IDENTITY = [[1, 0, 0, 0],
            [0, 1, 0, 0],
            [0, 0, 1, 0],
            [0, 0, 0, 1]]

B = [[ 1,  2,  3,  4],
     [ 5,  6,  7,  8],
     [ 9, 10, 11, 12],
     [13, 14, 15, 16]]


class TB(AxiTB):
    def __init__(self, dut):
        super().__init__(dut)  

        self.axil = AxiLiteMaster(
            AxiLiteBus.from_prefix(dut, "s_axil"),
            dut.clk, 
            dut.rst_n, 
            reset_active_level=False,
        )

    async def reset(self):
        self.dut.rst_n.value = 0
        await FallingEdge(self.dut.clk)
        self.dut.rst_n.value = 1
        await RisingEdge(self.dut.clk)

    async def write_reg(self, addr, value):
        resp = await self.axil.write(addr, value.to_bytes(4, "little"))
        assert resp.resp == AxiResp.OKAY, f"Write failed at {addr:#x}"

    async def read_reg(self, addr):
        resp = await self.axil.read(addr, 4)
        assert resp.resp == AxiResp.OKAY, f"Read failed at {addr:#x}"
        return int.from_bytes(resp.data, "little")

    async def wait_idle(self):
        while (await self.read_reg(STATUS)) & BUSY:
            pass

    async def load_b(self, b):
        columns = [x for col in zip(*b) for x in col]
        self.axi_ram.write_words(BASE_ADDR_B, columns, ws=2)
        await self.write_reg(ADDR_B, BASE_ADDR_B)
        assert (await self.read_reg(STATUS)) & READY_B
        await self.write_reg(CTRL, START_B)
        await self.wait_idle()

    async def start_c(self, a, addr_a, addr_c):
        rows = [x for row in a for x in row]
        self.axi_ram.write_words(addr_a, rows, ws=2)
        await self.write_reg(ADDR_A, addr_a)
        await self.write_reg(ADDR_C, addr_c)
        assert (await self.read_reg(STATUS)) & READY_C
        await self.write_reg(CTRL, START_C)

    def read_c(self, addr):
        words = self.axi_ram.read_words(addr, SIZE * SIZE, ws=2)
        return [words[i:i + SIZE] for i in range(0, len(words), SIZE)]


@cocotb.test(timeout_time=5, timeout_unit="us")
async def test_registers(dut):
    tb = TB(dut)
    await tb.reset()
    assert await tb.read_reg(STATUS) == READY_B | READY_C

    for reg in (ADDR_A, ADDR_B, ADDR_C):
        assert await tb.read_reg(reg) == 0
    await tb.write_reg(ADDR_A, 0x12345678)
    await tb.write_reg(ADDR_B, 0x1000)
    await tb.write_reg(ADDR_C, 0x2000)
    assert await tb.read_reg(ADDR_A) == 0x12345678
    assert await tb.read_reg(ADDR_B) == 0x1000
    assert await tb.read_reg(ADDR_C) == 0x2000

    resp = await tb.axil.write(ADDR_A, b"\xab")
    assert resp.resp == AxiResp.OKAY
    assert await tb.read_reg(ADDR_A) == 0x123456AB


@cocotb.test(timeout_time=5, timeout_unit="us")
async def test_invalid_access(dut):
    tb = TB(dut)
    await tb.reset()
    assert (await tb.axil.read(CTRL, 4)).resp == AxiResp.SLVERR
    assert (await tb.axil.write(STATUS, bytes(4))).resp == AxiResp.SLVERR
    assert (await tb.axil.write(CTRL, b"\x03")).resp == AxiResp.SLVERR


@cocotb.test(timeout_time=5, timeout_unit="us")
async def test_matmul_identity(dut):
    tb = TB(dut)
    await tb.reset()
    await tb.load_b(B)
    await tb.start_c(IDENTITY, BASE_ADDR_A, BASE_ADDR_C)
    await tb.wait_idle()
    assert tb.read_c(BASE_ADDR_C) == B


@cocotb.test(timeout_time=5, timeout_unit="us")
async def test_two_outstanding(dut):
    tb = TB(dut)
    await tb.reset()
    await tb.load_b(B)

    tb.axi_ram.write_if.b_channel.pause = True
    await tb.start_c(IDENTITY, BASE_ADDR_A, BASE_ADDR_C)
    assert (await tb.read_reg(STATUS)) & BUSY
    a = B[::-1]
    await tb.start_c(a, BASE_ADDR_A + MATRIX_BYTES, BASE_ADDR_C + MATRIX_BYTES)
    assert (await tb.read_reg(STATUS)) & BUSY
    tb.axi_ram.write_if.b_channel.pause = False

    await tb.wait_idle()
    assert tb.read_c(BASE_ADDR_C) == B
    assert tb.read_c(BASE_ADDR_C + MATRIX_BYTES) == matmul(a, B)
