TOP := $(abspath ../..)
APP_PLATFORM ?= qemuarm64
MESA_ROOT ?= $(abspath $(TOP)/../build/mesa3d-stack-$(APP_PLATFORM)/root)
TARGET_SYSROOT ?= $(abspath $(TOP)/../build/sysroot-$(APP_PLATFORM))
CROSS_COMPILE ?= $(TOP)/cross/aarch64-linux-gnu/bin/aarch64-linux-gnu-
CC = $(CROSS_COMPILE)gcc
CPPFLAGS += -I$(MESA_ROOT)/usr/include
CFLAGS ?= -O2 -g
CFLAGS += -std=c11 -Wall -Wextra -Werror
LDFLAGS += -L$(MESA_ROOT)/usr/lib -Wl,-rpath-link,$(MESA_ROOT)/usr/lib
# Link-time lookup of staged Mesa's indirect dependencies; no host runtime rpath.
DEP_DIRS := $(TARGET_SYSROOT)/lib $(TARGET_SYSROOT)/usr/lib $(TARGET_SYSROOT)/lib64 $(TARGET_SYSROOT)/usr/lib64 $(TARGET_SYSROOT)/lib/aarch64-linux-gnu $(TARGET_SYSROOT)/usr/lib/aarch64-linux-gnu
LDFLAGS += $(foreach d,$(DEP_DIRS),-Wl,-rpath-link,$(d))
CXX_RUNTIME := $(dir $(shell $(CC) -print-file-name=libstdc++.so.6))
LDFLAGS += -Wl,-rpath-link,$(CXX_RUNTIME)
OUT ?= $(if $(filter qemuarm64,$(APP_PLATFORM)),out,out/$(APP_PLATFORM))
.PHONY: all clean install
PROGRAMS := $(addprefix $(OUT)/,test_egl test_vulkan test_display test_triangle)
all: $(PROGRAMS)
$(OUT):
	mkdir -p $@
$(OUT)/test_egl: test_egl.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) $< $(LDFLAGS) -lEGL -o $@
$(OUT)/test_vulkan: test_vulkan.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) $< $(LDFLAGS) -lvulkan -o $@
$(OUT)/test_display: test_display.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) $< $(LDFLAGS) -lEGL -lGLESv2 -o $@
$(OUT)/test_triangle: test_display.c test_triangle.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) -DTRIANGLE $^ $(LDFLAGS) -lEGL -lGLESv2 -lm -o $@
install: all
	install -d $(DESTDIR)/usr/bin
	install -m 755 $(PROGRAMS) $(DESTDIR)/usr/bin/
clean:
	rm -f $(PROGRAMS)
