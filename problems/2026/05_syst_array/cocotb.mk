SIM = icarus

TOPLEVEL_LANG = verilog

COCOTB_TOPLEVEL ?= axi_sa_stub 
# SIM_BUILD ?= sim_build/$(COCOTB_TOPLEVEL)

VERILOG_SOURCES = $(shell cat sources.f)
CUSTOM_COMPILE_DEPS += sources.f
COCOTB_TEST_MODULES = axi_sa_cocotb 

WAVES = 1

include $(shell cocotb-config --makefiles)/Makefile.sim
