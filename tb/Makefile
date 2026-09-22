SIM ?= icarus
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/../rtl/alu.v
VERILOG_SOURCES += $(PWD)/../rtl/regfile.v
VERILOG_SOURCES += $(PWD)/../rtl/decoder.v
VERILOG_SOURCES += $(PWD)/../rtl/branch_unit.v
VERILOG_SOURCES += $(PWD)/../rtl/riscv3_core.v
VERILOG_SOURCES += $(PWD)/../sim/imem.v
VERILOG_SOURCES += $(PWD)/../sim/dmem.v
VERILOG_SOURCES += $(PWD)/../sim/soc_top.v

COMPILE_ARGS += -I$(PWD)/../rtl

TOPLEVEL = soc_top
MODULE   = test_riscv3_core

include $(shell cocotb-config --makefiles)/Makefile.sim
