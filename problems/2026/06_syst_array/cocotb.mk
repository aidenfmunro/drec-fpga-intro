SIM ?= icarus
TOPLEVEL_LANG = verilog
COCOTB_TOPLEVEL = sa_accel
COCOTB_TEST_MODULES = sa_accel_cocotb

export PYTHONPATH := $(abspath ../05_syst_array):$(PYTHONPATH)
VERILOG_SOURCES := $(shell cat sources.f)
CUSTOM_COMPILE_DEPS += sources.f

include $(shell cocotb-config --makefiles)/Makefile.sim
