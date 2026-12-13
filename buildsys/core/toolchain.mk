# Keep SDK settings recursive. Only check exports them to the probe.
ifeq ($(APP_BUILD),aarch64)
AARCH64_TOOLCHAIN_PATH ?= $(BUILDSYS_ROOT)/tool/gcc-aarch64
TOOLCHAIN_PATH ?= $(AARCH64_TOOLCHAIN_PATH)
ifdef AARCH64_CROSS_COMPILE
CROSS_COMPILE ?= $(AARCH64_CROSS_COMPILE)
endif
endif
