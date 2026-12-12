SIM = icarus

TOPLEVEL_LANG = verilog

COCOTB_TOPLEVEL ?= sa_top_stub
SIM_BUILD ?= sim_build/$(COCOTB_TOPLEVEL)

VERILOG_SOURCES = $(shell cat sources.f)
CUSTOM_COMPILE_DEPS += sources.f
COCOTB_TEST_MODULES = sa_top_cocotb 

WAVES = 1

include $(shell cocotb-config --makefiles)/Makefile.sim
