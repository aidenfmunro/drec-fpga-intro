SIM ?= icarus
TOPLEVEL_LANG = verilog

COCOTB_TOPLEVEL = axis_fifo_stub
COCOTB_TEST_MODULES = axis_fifo_cocotb
VERILOG_SOURCES := $(shell cat sources.f)
CUSTOM_COMPILE_DEPS += sources.f

include $(shell cocotb-config --makefiles)/Makefile.sim
