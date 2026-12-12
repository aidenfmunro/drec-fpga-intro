from itertools import zip_longest
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge


def matrix_product(a, b):
    return [[sum(x * y for x, y in zip(row, col)) for col in zip(*b)] for row in a]


class TB:
    def __init__(self, dut, size, verbose=True):
        self.dut = dut
        self.size = size
        self.verbose = verbose
        self.idle = [0] * size
        self.cycle = 0  # Rising edge 0 is reset.
        top = dut.dut if dut._name == "sa_dummy_tb" else dut
        self.core = top.sa_core
        self.weights = [
            [self.core.gen_col[j].gen_row[i].pe.b for j in range(size)]
            for i in range(size)
        ]
        self.previous_weights = None
        self.received = [[] for _ in range(size)]
        self.output_cycles = [[] for _ in range(size)]

    def log_matrix(self, title, rows):
        lines = ["  [" + " ".join(f"{word!s:>3}" for word in row) + " ]" for row in rows]
        self.dut._log.info("%s\n%s", title, "\n".join(lines))

    def drive(self, words, valid, load=0):
        for lane, word in enumerate(words):
            self.dut.i_data[lane].value = word
        self.dut.i_vld.value = valid
        self.dut.i_load.value = load

    async def reset(self):
        self.dut.rst_n.value = 0
        self.drive(self.idle, valid=0)
        Clock(self.dut.clk, 10, unit="ns").start(start_high=False)
        await RisingEdge(self.dut.clk)
        if self.verbose:
            self.dut._log.info("Cycle %02d - reset\n  o_vld     %s", self.cycle, self.dut.o_vld.value)
        assert int(self.dut.o_vld.value) == 0, "Output valid during reset"
        await FallingEdge(self.dut.clk)
        self.dut.rst_n.value = 1

    def capture_outputs(self, mask):
        outputs = []
        for lane in range(self.size):
            if mask & (1 << lane):
                row = len(self.received[lane])
                value = int(self.dut.o_data[lane].value)
                self.received[lane].append(value)
                self.output_cycles[lane].append(self.cycle)
                outputs.append(f"C[{row},{lane}] = {value}")
        return "\n            ".join(outputs) or "-"

    def log_weight_changes(self):
        snapshot = []
        for pe_row in self.weights:
            values = [reg.value for reg in pe_row]
            snapshot.append([int(v) if v.is_resolvable else "X" for v in values])
        if self.verbose and snapshot != self.previous_weights:
            self.log_matrix(f"B in PE registers after cycle {self.cycle}", snapshot)
            self.previous_weights = snapshot

    async def tick(self, action, words, valid=0, load=0):
        self.cycle += 1
        self.drive(words, valid, load)
        await RisingEdge(self.dut.clk)
        mask = int(self.dut.o_vld.value)
        outputs = self.capture_outputs(mask)
        if self.verbose:
            self.dut._log.info(
            "Cycle %02d - %s\n"
            "  i_data    %s\n"
            "  i_vld     %s\n"
            "  i_load    %s\n"
            "  core_vld  %s\n"
            "  o_vld     %s\n"
            "  output    %s",
            self.cycle, action, list(words), self.dut.i_vld.value, self.dut.i_load.value,
                self.core.o_c_vld.value, self.dut.o_vld.value, outputs,
            )
        self.log_weight_changes()
        await FallingEdge(self.dut.clk)

    async def load_weights(self, b, rng=None):
        await self.tick("start B loading", self.idle, load=1)
        for j, column in enumerate(zip(*b)):
            if rng is not None and rng.random() < 0.35:
                await self.tick("random idle during B load", self.idle)
            await self.tick(f"load B[:,{j}]", column, valid=(1 << self.size) - 1)
        assert not any(self.received), "Loading B produced a valid output"

    async def send_rows(self, a, rng=None):
        row_cycles = []
        for i, row in enumerate(a):
            if rng is not None and rng.random() < 0.35:
                await self.tick("random idle during A input", self.idle)
            await self.tick(f"send A[{i},:]", row, valid=(1 << self.size) - 1)
            print(row)
            row_cycles.append(self.cycle)
        return row_cycles

    def check_results(self, expected, row_cycles):
        if self.verbose:
            self.log_matrix("Received C", zip_longest(*self.received, fillvalue="-"))
        for j, column in enumerate(zip(*expected)):
            assert self.received[j] == list(column), f"Wrong values in C column {j}"

        # Preserve the input bubble and require all columns of each row on the same cycle.
        latency = self.output_cycles[0][0] - row_cycles[0]
        for i, input_cycle in enumerate(row_cycles):
            actual = [cycles[i] for cycles in self.output_cycles]
            assert len(set(actual)) == 1, f"C row {i}: columns arrived on different cycles {actual}"
            assert actual[0] == input_cycle + latency, f"C row {i}: input bubble timing changed"

    async def matmul(self, a, b, expected, rng=None):
        if self.verbose:
            self.log_matrix("A", a)
            self.log_matrix("B", b)
            self.log_matrix("C = A x B", expected)

        self.received = [[] for _ in range(self.size)]
        self.output_cycles = [[] for _ in range(self.size)]
        await self.load_weights(b, rng)
        row_cycles = await self.send_rows(a, rng)
        for _ in range(3 * self.size):
            await self.tick("drain pipeline", self.idle)
        self.check_results(expected, row_cycles)


@cocotb.test()
async def matmul_identity(dut):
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
async def matmul_with_idle(dut):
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
    await tb.matmul(a, b, expected=matrix_product(a, b))


@cocotb.test(skip=True)
async def randomized_1000_matrix_products(dut):
    size = 4
    rng = random.Random(0x5A17)
    tb = TB(dut, size, verbose=False)
    await tb.reset()

    for matrix_index in range(1000):
        a = [[rng.randrange(16) for _ in range(size)] for _ in range(size)]
        b = [[rng.randrange(16) for _ in range(size)] for _ in range(size)]
        expected = matrix_product(a, b)

        try:
            await tb.matmul(a, b, expected, rng=rng)
        except AssertionError as error:
            raise AssertionError(
                f"Random matrix case {matrix_index} failed. A={a}, B={b}, expected C={expected}"
            ) from error
        if matrix_index % 100 == 99:
            dut._log.info("Passed %d randomized matrix products", matrix_index + 1)
