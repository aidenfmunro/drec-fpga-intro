SIM = icarus

TOPLEVEL_LANG = verilog

COCOTB_TOPLEVEL = sa_dummy_tb

VERILOG_SOURCES = $(wildcard src/*) tb/sa_top_stub.sv
COCOTB_TEST_MODULES = sa_top_cocotb

WAVES = 1

include $(shell cocotb-config --makefiles)/Makefile.sim
