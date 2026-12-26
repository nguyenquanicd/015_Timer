# 015_Timer - RTL lint, rule check and regression.
# Run with GNU make (MSYS2/Git Bash on Windows). OSS CAD Suite is used for Verilator/slang/iverilog.
PY       ?= python
SKILL    ?= $(HOME)/.claude/skills/vlsit-rtl-generator/scripts
# Folder of OSS CAD Suite; leave it empty when the tools are already on PATH.
OSSCAD   ?=

# Put OSS CAD Suite bin/ and lib/ on PATH so iverilog/vvp find their DLLs.
ifneq ($(strip $(OSSCAD)),)
  ifneq ($(wildcard $(OSSCAD)/bin),)
    OSSCAD_P := $(or $(shell cygpath -u "$(OSSCAD)" 2>/dev/null),$(OSSCAD))
    PATHSEP  := $(if $(findstring ;,$(PATH)),;,:)
    export PATH := $(OSSCAD_P)/bin$(PATHSEP)$(OSSCAD_P)/lib$(PATHSEP)$(PATH)
  endif
endif

IVERILOG ?= iverilog
VVP      ?= vvp

FLIST    := rtl/filelist.f
TOP      := m_vlsit_timer
TB_TOP   := tb_timer_dma_reqack
TB_SRCS  := ../verification/env/verificationtb_timer_dma_reqack.sv
# Work folder of the simulations
BUILD    ?= build

.PHONY: help lint rule verify dma

help:
	@echo "make lint    - Verilator lint of $(FLIST)"
	@echo "make rule    - VLSIT RTL rule check (v2)"
	@echo "make verify  - top-level tests in eleven configurations (iverilog)"
	@echo "make dma     - DMA block test, 32-bit records (iverilog)"

lint:
	$(PY) $(SKILL)/vlsit_lint_rtl.py lint $(FLIST) --top $(TOP) --tool verilator

rule:
	$(PY) $(SKILL)/vlsit_rtl_check.py check rtl

verify:
	$(PY) verification/env/run_timer_top.py --work $(BUILD)/top

dma:
	@mkdir -p $(BUILD)
	cd rtl && $(IVERILOG) -g2012 -s $(TB_TOP) -o $(abspath $(BUILD))/dma.vvp m_vlsit_timer_dma.sv m_vlsit_timer_rec_mem.sv m_vlsit_timer_rec_path.sv ../../002_SyncFIFO/rtl/m_vlsit_sfifo_mem.sv $(TB_SRCS)
	$(VVP) -n $(BUILD)/dma.vvp
