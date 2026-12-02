#------------------------------------
#
include builder/proj.mk
-include site.mk

export SHELL=/bin/bash

ifeq ("$(MAKELEVEL)","20")
$(error Maybe endless loop, MAKELEVEL: $(MAKELEVEL))
endif

.DEFAULT_GOAL=help

PARALLEL_BUILD?=$(or $(1),-j)20

PKGDIR=$(PROJDIR)/package
PKGDIR2=$(abspath $(PROJDIR)/..)
BUILDDIR2=$(abspath $(PROJDIR)/../build)

# target ubuntu/host
# - ub20
APP_ATTR_ub20?=ub20

# target beagleplay
# - bp wl18xx powervr ti_linux bb_linux powervr gdbserver aic8800d80
APP_ATTR_bp?=bp wl18xx powervr gdbserver

# target qemu arm64
# - qemuarm64 aic8800d80
APP_ATTR_qemuarm64?=qemuarm64

# default build target
APP_PLATFORM?=bp

# build target options
APP_ATTR?=$(APP_ATTR_$(APP_PLATFORM)) coreutils

# build architecture, build components which shared across target
ifneq ($(strip $(filter bp qemuarm64,$(APP_PLATFORM))),)
APP_BUILD=aarch64
else ifneq ($(strip $(filter bbb xm,$(APP_PLATFORM))),)
APP_BUILD=arm
else
APP_BUILD=$(APP_PLATFORM)
endif

# toolchain aarch64
AARCH64_TOOLCHAIN_PATH?=$(firstword $(wildcard \
    $(PROJDIR)/tool/gcc-aarch64))
AARCH64_TOOLCHAIN_BIN_PATH?=$(dir $(firstword $(wildcard \
    $(AARCH64_TOOLCHAIN_PATH)/*-gcc \
    $(AARCH64_TOOLCHAIN_PATH)/bin/*-gcc)))
AARCH64_CROSS_COMPILE?=$(shell $(AARCH64_TOOLCHAIN_BIN_PATH)/*-gcc -dumpmachine)-
PATH_PUSH+=$(AARCH64_TOOLCHAIN_BIN_PATH)

# toolchain arm
ARM_TOOLCHAIN_PATH?=$(PROJDIR)/tool/gcc-arm
ARM_TOOLCHAIN_BIN_PATH?=$(dir $(firstword $(wildcard \
    $(ARM_TOOLCHAIN_PATH)/*-gcc \
	$(ARM_TOOLCHAIN_PATH)/bin/*-gcc)))
ARM_CROSS_COMPILE?=$(shell $(ARM_TOOLCHAIN_BIN_PATH)/*-gcc -dumpmachine)-
PATH_PUSH+=$(ARM_TOOLCHAIN_BIN_PATH)

# toolchain llvm
LLVM_TOOLCHAIN_PATH?=$(PROJDIR)/tool/llvm
PATH_PUSH+=$(LLVM_TOOLCHAIN_PATH)/bin

ENSURE_VAR_EXIST=$(if $(strip $(1)),,$(error $(or $(2),Missing variable)))
ENSURE_PATH_EXIST=$(if $(wildcard $(1)),,$(error $(or $(2),Missing path $(1))))

# toolchain and bundled sysroot
ifneq ($(strip $(filter bp qemuarm64,$(APP_PLATFORM))),)
TOOLCHAIN_PATH?=$(AARCH64_TOOLCHAIN_PATH)
CROSS_COMPILE?=$(AARCH64_CROSS_COMPILE)
TOOLCHAIN_SYSROOT?=$(abspath $(shell $(AARCH64_TOOLCHAIN_BIN_PATH)/$(CROSS_COMPILE)gcc -print-sysroot))
$(call ENSURE_PATH_EXIST,$(TOOLCHAIN_PATH),Missing aarch64 toolchain)
else ifneq ($(strip $(filter bbb xm,$(APP_PLATFORM))),)
TOOLCHAIN_PATH?=$(ARM_TOOLCHAIN_PATH)
CROSS_COMPILE?=$(ARM_CROSS_COMPILE)
TOOLCHAIN_SYSROOT?=$(abspath $(shell $(ARM_TOOLCHAIN_BIN_PATH)/$(CROSS_COMPILE)gcc -print-sysroot))
$(call ENSURE_PATH_EXIST,$(TOOLCHAIN_PATH),Missing arm toolchain)
else
TOOLCHAIN_SYSROOT?=$(abspath $(shell $(CROSS_COMPILE)gcc -print-sysroot))
endif

# rootfs for build time
BUILD_SYSROOT?=$(BUILDDIR2)/sysroot-$(or $1,$(APP_PLATFORM))
$(call ENSURE_VAR_EXIST,$(BUILD_SYSROOT),Missing BUILD_SYSROOT)

# extra root for build time
BUILD_STAGINGROOT+=

# general c/c++ header/library directory
ifneq ($(strip $(BUILD_SYSROOT)),)
BUILD_INCDIR+=$(addprefix $(BUILD_SYSROOT)/,usr/include include)
BUILD_LIBDIR+=$(addprefix $(BUILD_SYSROOT)/,usr/lib64 lib64 usr/lib lib)
endif

ifneq ($(strip $(BUILD_STAGINGROOT)),)
BUILD_INCDIR+=$(foreach dir,$(BUILD_STAGINGROOT),$(addprefix $(dir)/,usr/include include))
BUILD_LIBDIR+=$(foreach dir,$(BUILD_STAGINGROOT),$(addprefix $(dir)/,usr/lib64 lib64 usr/lib lib))
endif

# config from site.mk
BUILD_INCDIR+=$(BUILD_INCDIR_SITE)
BUILD_LIBDIR+=$(BUILD_LIBDIR_SITE)

# 0 remove .pc and .la after build
# 1 remove .la after build
BUILD_PKGCFG_USAGE=2

# pkg-config for BUILD_SYSROOT; ub20 use host pkg-config
ifneq ($(strip $(filter-out ub20,$(APP_PLATFORM))),)
BUILD_PKGCFG_LIBDIR+=$(addprefix $(BUILD_SYSROOT)/,$(addsuffix /pkgconfig, usr/lib usr/share lib share))
BUILD_PKGCFG_ENV+=PKG_CONFIG_SYSROOT_DIR="$(BUILD_SYSROOT)" \
    PKG_CONFIG_LIBDIR="$(call ENVPATH,$(BUILD_PKGCFG_LIBDIR) $(PKG_CONFIG_LIBDIR))"
endif

export PATH:=$(call ENVPATH,$(PROJDIR)/tool/bin $(PATH_PUSH) $(PATH))

PYVENVDIR=$(PROJDIR)/.venv

GENDIR:=
GENPYVENV:=

# example: make V=1 -> $(call CLIARGS_VAL,V) -> 1
CLIARGS_VAL=$(if $(filter x"command line",x"$(strip $(origin $(1)))"),$($(1)))
CLIARGS_VERBOSE=$(call CLIARGS_VAL,V)

RSYNC_VERBOSE+=--debug=FILTER

ifeq ($(strip $(CLIARGS_VERBOSE)),1)
RSYNC_VERBOSE+=-v
CP_VERBOSE+=-v
MV_VERBOSE+=-v
LN_VERBOSE+=-v
PATCH_VERBOSE=--verbose
ELFSTRIP_VERBOSE+=-v
MESON_VERBOSE+=-v

# for the cmake generated Makefile
CMAKE_MAKE_VERBOSE+=VERBOSE=1
endif

#------------------------------------
#
help: help_ansicolor
help_ansicolor:
	@echo ""
	@echo -e "Ansi color: $(strip $(foreach i, \
	    RED GREEN BLUE CYAN YELLOW MAGENTA, \
	    $(ANSI_$(i))$(i))$(ANSI_NORMAL))"

help: help_buildattr
help_buildattr:
	@echo ""
	@echo "Build attributes"
	$(foreach i,APP_ATTR CROSS_COMPILE, \
	  @echo "  $(i): $($(i))"$(NEWLINE))
	@echo "  AARCH64 build target: $$($(AARCH64_CROSS_COMPILE)gcc -dumpmachine)"
	@echo "  ARM build target: $$($(ARM_CROSS_COMPILE)gcc -dumpmachine)"
	$(foreach i,TOOLCHAIN_SYSROOT BUILD_SYSROOT BUILD_STAGINGROOT, \
	  @echo "  $(i): $($(i))"$(NEWLINE))

meson_arm $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini: NEEDS_EXE_WRAPPER=true
# meson_arm $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini: LLVM_CONFIG=llvm-config
meson_arm $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini: | $(firstword $(wildcard $(PROJDIR)/builder/meson-arm-$(APP_PLATFORM).ini $(PROJDIR)/builder/meson-arm.ini))
	rsync -a $(RSYNC_VERBOSE) $(firstword $(wildcard $(PROJDIR)/builder/meson-arm-$(APP_PLATFORM).ini $(PROJDIR)/builder/meson-arm.ini)) \
	    $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini
	sed -i "s|\$${BUILD_SYSROOT}|$(BUILD_SYSROOT)|" $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini
	sed -i "s|\$${ARM_CROSS_COMPILE}|$(ARM_CROSS_COMPILE)|" $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini
# 	sed -i "s|\$${NEEDS_EXE_WRAPPER}|$(if $(NEEDS_EXE_WRAPPER),needs_exe_wrapper = true)|" $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini
	sed -i "s|\$${NEEDS_EXE_WRAPPER}|$(NEEDS_EXE_WRAPPER:%=needs_exe_wrapper = %)|" $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini
	sed -i "s|\$${LLVM_CONFIG}|$(LLVM_CONFIG:%=llvm-config = '%')|" $(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini

meson_aarch64 $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini: NEEDS_EXE_WRAPPER=true
# meson_aarch64 $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini: LLVM_CONFIG=llvm-config
meson_aarch64 $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini: | $(firstword $(wildcard $(PROJDIR)/builder/meson-aarch64-$(APP_PLATFORM).ini $(PROJDIR)/builder/meson-aarch64.ini))
	rsync -a $(RSYNC_VERBOSE) $(firstword $(wildcard $(PROJDIR)/builder/meson-aarch64-$(APP_PLATFORM).ini $(PROJDIR)/builder/meson-aarch64.ini)) \
	    $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	sed -i "s|\$${BUILD_SYSROOT}|$(BUILD_SYSROOT)|" $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	sed -i "s|\$${AARCH64_CROSS_COMPILE}|$(AARCH64_CROSS_COMPILE)|" $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
# 	sed -i "s|\$${NEEDS_EXE_WRAPPER}|$(if $(NEEDS_EXE_WRAPPER),needs_exe_wrapper = true)|" $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	sed -i "s|\$${NEEDS_EXE_WRAPPER}|$(NEEDS_EXE_WRAPPER:%=needs_exe_wrapper = %)|" $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	sed -i "s|\$${LLVM_CONFIG}|$(LLVM_CONFIG:%=llvm-config = '%')|" $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini

cmake_aarch64 $(BUILDDIR)/cross-aarch64.cmake: | $(PROJDIR)/builder/cross-aarch64.cmake
	rsync -a $(RSYNC_VERBOSE) $(PROJDIR)/builder/cross-aarch64.cmake \
	    $(BUILDDIR)/cross-aarch64.cmake
	sed -i "s|\$${BUILD_SYSROOT}|$(TOOLCHAIN_SYSROOT)|" $(BUILDDIR)/cross-aarch64.cmake
	sed -i "s|\$${AARCH64_CROSS_COMPILE}|$(AARCH64_CROSS_COMPILE)|" $(BUILDDIR)/cross-aarch64.cmake
	sed -i "s|\$${BUILD_ROOTPATH}|$(BUILD_SYSROOT)|" $(BUILDDIR)/cross-aarch64.cmake

cmake_arm $(BUILDDIR)/cross-arm.cmake: | $(PROJDIR)/builder/cross-aarch64.cmake
	rsync -a $(RSYNC_VERBOSE) $(PROJDIR)/builder/cross-aarch64.cmake \
	    $(BUILDDIR)/cross-arm.cmake
	sed -i "s|\$${BUILD_SYSROOT}|$(TOOLCHAIN_SYSROOT)|" $(BUILDDIR)/cross-arm.cmake
	sed -i "s|\$${AARCH64_CROSS_COMPILE}|$(ARM_CROSS_COMPILE)|" $(BUILDDIR)/cross-arm.cmake
	sed -i "s|\$${BUILD_ROOTPATH}|$(BUILD_SYSROOT)|" $(BUILDDIR)/cross-arm.cmake

CMD_DEPSHOW_RULE=echo "$(1): $(2)";
CMD_DEPSHOW_DOT=$(if $(2),$(foreach iter,$(2),echo "  $(iter) -> $(1)";),echo "  $(1)";)
CMD_DEPSHOW=$(if $($(1)_DEP), \
  $(foreach iter,$($(1)_DEP),$(call CMD_DEPSHOW,$(iter),$(2))) \
  $(call $(or $(2),CMD_DEPSHOW_RULE),$(1),$($(1)_DEP)), \
  $(call $(or $(2),CMD_DEPSHOW_RULE),$(1)))

DEPDOT_ID=$(if $(word 2,$(1)),_$(words $(1))more,$(1))

GENDIR+=$(BUILDDIR)

depgraph: DEPDOT_PKGS+=tmux mmcutils mtdutils wpasup mosquitto
depgraph: DEPDOT_PKGS+=coreutils
depgraph: DEPDOT_PKGS+=dbus
# depgraph: DEPDOT_PKGS+=glib systemd bluez
depgraph: DEPDOT_ID2=$(call DEPDOT_ID,$(sort $(DEPDOT_PKGS)))
depgraph: | $(BUILDDIR)
depgraph:
	@{ \
	  echo "digraph $(DEPDOT_ID2) {" \
	  && $(foreach iter,$(sort $(DEPDOT_PKGS)),$(call CMD_DEPSHOW,$(iter),CMD_DEPSHOW_DOT)) \
	  echo "}"; \
	} >$(BUILDDIR)/dep-$(DEPDOT_ID2).dot
	dot -Tsvg $(BUILDDIR)/dep-$(DEPDOT_ID2).dot >$(BUILDDIR)/dep-$(DEPDOT_ID2).svg
	xdg-open $(BUILDDIR)/dep-$(DEPDOT_ID2).svg

depgraph_%:
	$(MAKE) DEPDOT_PKGS="$(@:depgraph_%=%)" depgraph

help: help_depgraph
help_depgraph:
	@echo ""
	@echo "Command exmaple to generate depencency diagram"
	@echo "  make depgraph_wpasup"

#------------------------------------
#
ifneq ($(strip $(wildcard $(TOOLCHAIN_SYSROOT)/../lib64/libstdc++.so)),)
CMD_RSYNC_TOOLCHAIN_STDCXX=$(call ENSURE_VAR_EXIST,$(1),"CMD_RSYNC_TOOLCHAIN_STDCXX invalid argument") \
  cd $(TOOLCHAIN_SYSROOT)/.. \
    && rsync -aR --ignore-missing-args $(RSYNC_VERBOSE) \
        $(foreach i,*.a *.o *.la *.py,--exclude="${i}") \
        lib64 \
        $(1)
else
CMD_RSYNC_TOOLCHAIN_STDCXX=true
endif

ifneq ($(strip $(TOOLCHAIN_SYSROOT)),)
CMD_RSYNC_TOOLCHAIN_SYSROOT=$(call ENSURE_VAR_EXIST,$(1)"CMD_RSYNC_TOOLCHAIN_SYSROOT invalid argument") \
  cd $(TOOLCHAIN_SYSROOT) \
    && rsync -aR --ignore-missing-args $(RSYNC_VERBOSE) \
        $(foreach ex,audit/ gconv/ locale/ libasan.* libgfortran.* libubsan.* \
            *.a *.o *.la,--exclude="${ex}") \
        lib lib64 usr/lib usr/lib64 \
        $(1) \
    && rsync -aR --ignore-missing-args $(RSYNC_VERBOSE) \
        $(foreach ex,sbin/sln usr/bin/gdbserver,--exclude="${ex}") \
        sbin usr/bin usr/sbin \
        $(1) \
  && $(call CMD_RSYNC_TOOLCHAIN_STDCXX,$(1))
else
CMD_RSYNC_TOOLCHAIN_SYSROOT=true
endif

GENDIR+=$(BUILD_SYSROOT)

build_sysroot_defconfig_$(APP_PLATFORM): $(BUILD_SYSROOT)

build_sysroot_defconfig: $(BUILD_SYSROOT)
	$(call CMD_RSYNC_TOOLCHAIN_SYSROOT,$(BUILD_SYSROOT)/)
	$(MAKE) build_sysroot_defconfig_$(APP_PLATFORM)

#------------------------------------
#
atf_DIR?=$(PKGDIR2)/arm-trusted-firmware
atf_BUILDDIR=$(BUILDDIR2)/atf-$(APP_PLATFORM)
atf_MAKE=$(MAKE) BUILD_BASE=$(atf_BUILDDIR) $(atf_MAKEARGS-$(APP_PLATFORM)) \
    -C $(atf_DIR)

atf_MAKEARGS-bp+=ARCH=aarch64 PLAT=k3 TARGET_BOARD=lite SPD=opteed \
    K3_PM_SYSTEM_SUSPEND=1 DEBUG=1 CROSS_COMPILE=$(AARCH64_CROSS_COMPILE)

atf:
	$(atf_MAKE) $(PARALLEL_BUILD) all

atf_%:
	$(atf_MAKE) $(PARALLEL_BUILD) $(@:atf_%=%)

#------------------------------------
# for build doc: pip install pyelftools cryptography
#
optee_DIR?=$(PKGDIR2)/optee_os
optee_BUILDDIR=$(BUILDDIR2)/optee-$(APP_PLATFORM)
optee_MAKE=$(MAKE) O=$(optee_BUILDDIR) $(optee_MAKEARGS-$(APP_PLATFORM)) \
    -C $(optee_DIR)

optee_MAKEARGS-bp+=CFG_ARM64_core=y PLATFORM=k3-am62x CFG_TEE_CORE_LOG_LEVEL=2 \
    CFG_TEE_CORE_DEBUG=y CFG_WITH_SOFTWARE_PRNG=y \
    CROSS_COMPILE=$(ARM_CROSS_COMPILE) CROSS_COMPILE64=$(AARCH64_CROSS_COMPILE)

optee: | $(PYVENVDIR)
	. $(PYVENVDIR)/bin/activate \
	  && $(optee_MAKE) $(PARALLEL_BUILD)

optee_%:
	. $(PYVENVDIR)/bin/activate \
	  && $(optee_MAKE) $(PARALLEL_BUILD) $(@:optee_%=%)

GENPYVENV+=pyelftools cryptography

#------------------------------------
# git clong -b ti-linux-firmware git://git.ti.com/processor-firmware/ti-linux-firmware.git
#
ti-linux-fw_DIR?=$(PKGDIR2)/ti-linux-firmware

#------------------------------------
# apt install libssl-dev device-tree-compiler swig python3-distutils libgnutls28-dev
# apt install python3-dev python3-setuptools
# for build doc: pip install yamllint jsonschema
#
# qemu-system-aarch64 -machine virt,virtualization=on,secure=off -cpu max \
#   -bios ../build/uboot-qemuarm64/u-boot.bin -nographic
#
uboot_DIR?=$(PKGDIR2)/u-boot
# uboot_DIR?=$(PKGDIR2)/u-boot-bp
uboot_BUILDDIR=$(BUILDDIR2)/uboot-$(or $1,$(APP_PLATFORM))

uboot_MAKE=$(MAKE) O=$(uboot_BUILDDIR) $(uboot_MAKEARGS-$(APP_PLATFORM)) \
    -C $(uboot_DIR)

uboot_defconfig-bp-r5=am62x_beagleplay_r5_defconfig
uboot_MAKEARGS-bp-r5+=BINMAN_INDIRS=$(ti-linux-fw_DIR) \
    ARCH=arm CROSS_COMPILE=$(ARM_CROSS_COMPILE)

uboot_configfile-bp-a53=uboot-bp-a53.defconfig
uboot_defconfig-bp-a53=am62x_beagleplay_a53_defconfig
uboot_MAKEARGS-bp-a53+=BINMAN_INDIRS=$(ti-linux-fw_DIR) \
    BL31=$(firstword $(wildcard $(atf_BUILDDIR)/k3/lite/release/bl31.bin \
        $(atf_BUILDDIR)/k3/lite/debug/bl31.bin)) \
    TEE=$(optee_BUILDDIR)/core/tee-raw.bin \
	ARCH=arm CROSS_COMPILE=$(AARCH64_CROSS_COMPILE)

uboot_configfile-bp-a53-emmc=uboot-bp-a53-emmc.defconfig
uboot_defconfig-bp-a53-emmc=$(uboot_defconfig-bp-a53)
uboot_MAKEARGS-bp-a53-emmc=$(uboot_MAKEARGS-bp-a53)

uboot_configfile-qemuarm64=uboot-qemuarm64.defconfig
uboot_defconfig-qemuarm64=qemu_arm64_defconfig
uboot_MAKEARGS-qemuarm64+=CROSS_COMPILE=$(AARCH64_CROSS_COMPILE)

UBOOT_TOOLS+=dumpimage fdtgrep gen_eth_addr gen_ethaddr_crc \
    mkenvimage mkimage proftool spl_size_limit

CMD_UENV=$(PROJDIR)/tool/bin/mkenvimage \
    $$([ x"$$($(call CMD_SED_KEYVAL1,CONFIG_SYS_REDUNDAND_ENVIRONMENT) $(uboot_BUILDDIR)/.config)" = x"y" ] && echo -r) \
    -s $$($(call CMD_SED_KEYVAL1,CONFIG_ENV_SIZE) $(uboot_BUILDDIR)/.config) \
    -o $(or $(2),$(DESTDIR)/uboot.env) \
	$(or $(1),ubootenv-$(APP_PLATFORM).txt) \
  && chmod a+r $(or $(2),$(DESTDIR)/uboot.env)

ifneq ($(strip $(filter bp,$(APP_PLATFORM))),)
# bp runs uboot for 2 different core, pass APP_PLATFORM for specified core to else
#
$(addprefix uboot_,menuconfig htmldocs tools tools_install envtools):
	$(MAKE) APP_PLATFORM=bp-a53 atf_BUILDDIR=$(atf_BUILDDIR) \
	    optee_BUILDDIR=$(optee_BUILDDIR) uboot_$(@:uboot_%=%)

ubootenv: DESTDIR=$(BUILDDIR)
ubootenv: $(PROJDIR)/tool/bin/mkenvimage
ubootenv:
	$(MAKE) APP_PLATFORM=bp-a53-emmc $@
	mv $(MV_VERBOSE) $(DESTDIR)/uboot.env $(DESTDIR)/uboot-bp-a53-emmc.env
	$(MAKE) APP_PLATFORM=bp-a53 $@
	mv $(MV_VERBOSE) $(DESTDIR)/uboot.env $(DESTDIR)/uboot-bp-a53.env

uboot_envtools_install: DESTDIR=$(BUILD_SYSROOT)
uboot_envtools_install: uboot_envtools
	[ -d $(DESTDIR)/bin ] || $(MKDIR) $(DESTDIR)/bin
	rsync -a $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-a53)/tools/env/fw_printenv \
	  $(DESTDIR)/sbin/
	ln -sfn $(LN_VERBOSE) fw_printenv $(DESTDIR)/sbin/fw_setenv

uboot:
	$(MAKE) APP_PLATFORM=bp-r5 uboot
	$(MAKE) APP_PLATFORM=bp-a53 atf_BUILDDIR=$(atf_BUILDDIR) \
	    optee_BUILDDIR=$(optee_BUILDDIR) \
	    uboot
	$(MAKE) APP_PLATFORM=bp-a53-emmc atf_BUILDDIR=$(atf_BUILDDIR) \
	    optee_BUILDDIR=$(optee_BUILDDIR) \
	    uboot

uboot_%:
	$(MAKE) APP_PLATFORM=bp-r5 uboot_$(@:uboot_%=%)
	$(MAKE) APP_PLATFORM=bp-a53 atf_BUILDDIR=$(atf_BUILDDIR) \
	    optee_BUILDDIR=$(optee_BUILDDIR) \
	    uboot_$(@:uboot_%=%)
	$(MAKE) APP_PLATFORM=bp-a53-emmc atf_BUILDDIR=$(atf_BUILDDIR) \
	    optee_BUILDDIR=$(optee_BUILDDIR) \
		APP_uboot_DEFCONFIG=$(APP_uboot_DEFCONFIG) \
	    uboot_$(@:uboot_%=%)
else
# normal case

uboot_defconfig $(uboot_BUILDDIR)/.config: | $(uboot_BUILDDIR)
	if [ -f "$(uboot_configfile-$(APP_PLATFORM))" ]; then \
	  echo "Apply $(uboot_configfile-$(APP_PLATFORM))"; \
	  rsync -aL $(RSYNC_VERBOSE) $(uboot_configfile-$(APP_PLATFORM)) $(uboot_BUILDDIR)/.config \
	    && yes "" | $(uboot_MAKE) oldconfig; \
	elif [ -n "$(uboot_defconfig-$(APP_PLATFORM))" ]; then \
	  echo "Apply $(uboot_defconfig-$(APP_PLATFORM))"; \
	  $(uboot_MAKE) $(uboot_defconfig-$(APP_PLATFORM)); \
	else \
	  echo "Unknown how to defconfig uboot"; \
	  false; \
	fi

$(addprefix uboot_,help):
	$(uboot_MAKE) $(PARALLEL_BUILD) $(@:uboot_%=%)

$(addprefix uboot_,htmldocs): | $(PYVENVDIR) $(uboot_BUILDDIR)
	. $(PYVENVDIR)/bin/activate \
	  && $(uboot_MAKE) $(PARALLEL_BUILD) $(@:uboot_%=%)

uboot_tools_install: DESTDIR=$(PROJDIR)/tool
uboot_tools_install: uboot_tools
	[ -d $(DESTDIR)/bin ] || $(MKDIR) $(DESTDIR)/bin
	for i in $(UBOOT_TOOLS); do \
	  rsync -a $(RSYNC_VERBOSE) $(uboot_BUILDDIR)/tools/$$i $(DESTDIR)/bin/; \
	done

uboot_envtools_install: DESTDIR=$(BUILD_SYSROOT)
uboot_envtools_install: uboot_envtools
	[ -d $(DESTDIR)/bin ] || $(MKDIR) $(DESTDIR)/bin
	rsync -a $(RSYNC_VERBOSE) $(uboot_BUILDDIR)/tools/env/fw_printenv \
	  $(DESTDIR)/sbin/
	ln -sfn $(LN_VERBOSE) fw_printenv $(DESTDIR)/sbin/fw_setenv

$(addprefix uboot_,menuconfig savedefconfig oldconfig): | $(uboot_BUILDDIR)/.config
	$(uboot_MAKE) $(PARALLEL_BUILD) $(@:uboot_%=%)

ubootenv: DESTDIR=$(BUILDDIR)
ubootenv: $(PROJDIR)/tool/bin/mkenvimage
	$(call CMD_UENV)

uboot: | $(uboot_BUILDDIR)/.config $(PYVENVDIR)
	. $(PYVENVDIR)/bin/activate \
	  && $(uboot_MAKE) $(PARALLEL_BUILD)

uboot_%: | $(uboot_BUILDDIR)/.config $(PYVENVDIR)
	. $(PYVENVDIR)/bin/activate \
	  && $(uboot_MAKE) $(PARALLEL_BUILD) $(@:uboot_%=%)

GENPYVENV+=setuptools pyyaml yamllint jsonschema swig

# for tools_install
GENDIR+=$(PROJDIR)/tool/bin

GENDIR+=$(uboot_BUILDDIR)

# for htmldocs
GENPYVENV+=sphinx sphinx_rtd_theme six sphinx-prompt

# end of uboot APP_PLATFORM
endif

$(addprefix $(PROJDIR)/tool/bin/,$(UBOOT_TOOLS)):
	$(MAKE) DESTDIR=$(PROJDIR)/tool uboot_tools_install

#------------------------------------
#
wlregdb_DIR?=$(PKGDIR2)/wireless-regdb

#------------------------------------
# for install: make with variable INSTALL_HDR_PATH, INSTALL_MOD_PATH
#
linux_DIR?=$(PKGDIR2)/linux
linux_BUILDDIR?=$(BUILDDIR2)/linux-$(APP_PLATFORM)

linux_CONFIGFILE_bp=linux-bp.config
linux_DEFCONFIG_bp=defconfig
linux_MAKEARGS_bp+=ARCH=arm64 CROSS_COMPILE=$(AARCH64_CROSS_COMPILE)

linux_CONFIGFILE_qemuarm64=linux-qemuarm64.config
linux_DEFCONFIG_qemuarm64=defconfig
linux_MAKEARGS_qemuarm64+=ARCH=arm64 CROSS_COMPILE=$(AARCH64_CROSS_COMPILE)

# linux_MAKEARGS_qemuarm64+=CONFIG_INITRAMFS_SOURCE="$(CONFIG_INITRAMFS_SOURCE)"

linux_MAKE=$(MAKE) O=$(linux_BUILDDIR) $(linux_MAKEARGS_$(APP_PLATFORM)) -C $(linux_DIR)

GENDIR+=$(linux_BUILDDIR)

linux_defconfig $(linux_BUILDDIR)/.config: | $(linux_BUILDDIR)
	if [ -f "$(linux_CONFIGFILE_$(APP_PLATFORM))" ]; then \
	  echo "Apply $(linux_CONFIGFILE_$(APP_PLATFORM))"; \
	  rsync -aL $(RSYNC_VERBOSE) $(linux_CONFIGFILE_$(APP_PLATFORM)) $(linux_BUILDDIR)/.config \
	    && yes "" | $(linux_MAKE) oldconfig; \
	  $(linux_MAKE) prepare; \
	else \
	  echo "Apply $(linux_DEFCONFIG_$(APP_PLATFORM))"; \
	  $(linux_MAKE) $(linux_DEFCONFIG_$(APP_PLATFORM)); \
	fi

$(addprefix linux_,help):
	$(linux_MAKE) $(PARALLEL_BUILD) $(@:linux_%=%)

linux: | $(linux_BUILDDIR)/.config
	$(linux_MAKE) $(PARALLEL_BUILD)

linux_%: | $(linux_BUILDDIR)/.config
	$(linux_MAKE) $(PARALLEL_BUILD) $(@:linux_%=%)

kernelrelease=$(BUILDDIR)/kernelrelease-$(APP_PLATFORM)
GENDIR+=$(dir $(kernelrelease))

kernelrelease $(kernelrelease): | $(dir $(kernelrelease))
	@$(linux_MAKE) -s --no-print-directory kernelrelease >$(kernelrelease)
	@echo "linux kernelrelease: $$(cat $(kernelrelease))"

#------------------------------------
# for install: make with variable CONFIG_PREFIX
#
busybox_DIR?=$(PKGDIR2)/busybox
busybox_BUILDDIR?=$(BUILDDIR2)/busybox-$(APP_BUILD)

busybox_MAKEARGS_bp+=ARCH=arm64
busybox_MAKEARGS_qemuarm64+=ARCH=arm64

busybox_CONFIGFILE=busybox.config
busybox_DEFCONFIG=defconfig

busybox_MAKE=$(MAKE) $(busybox_MAKEARGS) $(busybox_MAKEARGS_$(APP_PLATFORM)) \
    CROSS_COMPILE=$(CROSS_COMPILE) O=$(busybox_BUILDDIR) -C $(busybox_DIR)

GENDIR+=$(busybox_BUILDDIR)

busybox_defconfig $(busybox_BUILDDIR)/.config: | $(busybox_BUILDDIR)
	if [ -f "$(busybox_CONFIGFILE)" ]; then \
	  echo "Apply $(busybox_CONFIGFILE)"; \
	  rsync -aL $(RSYNC_VERBOSE) $(busybox_CONFIGFILE) $(busybox_BUILDDIR)/.config \
	    && yes "" | $(busybox_MAKE) oldconfig; \
	else \
	  echo "Apply $(busybox_DEFCONFIG)"; \
	  $(busybox_MAKE) $(busybox_DEFCONFIG); \
	fi

busybox_install: DESTDIR=$(BUILD_SYSROOT)
busybox_install: | $(busybox_BUILDDIR)/.config
	$(busybox_MAKE) CONFIG_PREFIX=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,busybox))

busybox: | $(busybox_BUILDDIR)/.config
	$(busybox_MAKE) $(PARALLEL_BUILD)

busybox_%: $(busybox_BUILDDIR)/.config
	$(busybox_MAKE) $(PARALLEL_BUILD) $(@:busybox_%=%)

#------------------------------------
#
dtwko_DIR?=$(PKGDIR)/dtwko
dtwko_BUILDDIR?=$(BUILDDIR)/dtwko-$(APP_PLATFORM)
dtwko_MAKE=$(MAKE) $(dtwko_MAKEARGS_$(APP_PLATFORM)) -C $(linux_BUILDDIR) \
  M=$(or $(dtwko_DIR),$(error miss dtwko_DIR)) MO=$(dtwko_BUILDDIR)
dtwko_MAKE+=V=1

dtwko_MAKEARGS_bp+=ARCH=arm64 CROSS_COMPILE=$(CROSS_COMPILE)
dtwko_MAKEARGS_qemuarm64+=ARCH=arm64 CROSS_COMPILE=$(CROSS_COMPILE)

GENDIR+=$(dtwko_BUILDDIR)

.PHONY: dtwko
dtwko: | $(dtwko_BUILDDIR)
	$(dtwko_MAKE)

dtwko_%: 
	$(dtwko_MAKE) $(@:dtwko_%=%)

#------------------------------------
#
aic8800d80_DIR?=$(PKGDIR2)/aic8800d80
aic8800d80_BUILDDIR?=$(BUILDDIR2)/aic8800d80-$(APP_PLATFORM)
aic8800d80_MAKE=$(MAKE) $(aic8800d80_MAKEARGS_$(APP_PLATFORM)) -C $(linux_BUILDDIR) \
  M=$(or $(aic8800d80_DIR)/drivers/aic8800,$(error miss aic8800d80_DIR/drivers/aic8800)) MO=$(aic8800d80_BUILDDIR)
aic8800d80_MAKE+=V=1

aic8800d80_MAKEARGS_bp+=ARCH=arm64 CROSS_COMPILE=$(CROSS_COMPILE)
aic8800d80_MAKEARGS_qemuarm64+=ARCH=arm64 CROSS_COMPILE=$(CROSS_COMPILE)

GENDIR+=$(aic8800d80_BUILDDIR)

.PHONY: aic8800d80
aic8800d80: | $(aic8800d80_BUILDDIR)
	$(aic8800d80_MAKE)

CMD_AIC8800D80_INSTALL_KO=$(if $(1),,$(error "CMD_AIC8800D80_INSTALL_KO invalid argument")) \
  rsync -a --ignore-missing-args $(RSYNC_VERBOSE) \
      $(aic8800d80_BUILDDIR)/aic_zlp_quirk/aic_zlp_quirk.ko \
      $(aic8800d80_BUILDDIR)/aic8800_fdrv/aic8800_fdrv.ko \
      $(aic8800d80_BUILDDIR)/aic_load_fw/aic_load_fw.ko \
      $(1)/

CMD_AIC8800D80_INSTALL_FW=$(if $(1),,$(error "CMD_AIC8800D80_INSTALL_FW invalid argument")) \
  $(MKDIR) $(1)/lib/firmware \
    && cd $(aic8800d80_DIR)/fw \
	&& rsync -aR --ignore-missing-args $(RSYNC_VERBOSE) \
	    aic8800D80 \
		$(1)/lib/firmware/

aic8800d80_destpkg $(aic8800d80_BUILDDIR)-destpkg.tar.xz:
	$(RMTREE) $(aic8800d80_BUILDDIR)-destpkg
	$(MKDIR) $(aic8800d80_BUILDDIR)-destpkg
	$(call CMD_AIC8800D80_INSTALL_KO,$(aic8800d80_BUILDDIR)-destpkg)
	$(call CMD_AIC8800D80_INSTALL_FW,$(aic8800d80_BUILDDIR)-destpkg)
	tar -Jcvf $(aic8800d80_BUILDDIR)-destpkg.tar.xz \
	    -C $(dir $(aic8800d80_BUILDDIR)-destpkg) \
	    $(notdir $(aic8800d80_BUILDDIR)-destpkg)
# 	$(RMTREE) $(aic8800d80_BUILDDIR)-destpkg

aic8800d80_%:
	$(MAKE) -C $(aic8800d80_DIR)/drivers/aic8800 clean
	$(aic8800d80_MAKE) $(@:aic8800d80_%=%)

#------------------------------------
#
cjson_DIR=$(PKGDIR2)/cjson
cjson_BUILDDIR=$(BUILDDIR2)/cjson-$(APP_BUILD)
cjson_MAKE=$(MAKE) CC=$(CC) -C $(cjson_BUILDDIR)

GENDIR+=$(cjson_BUILDDIR)

cjson_defconfig $(cjson_BUILDDIR)/Makefile: | $(cjson_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) $(cjson_DIR)/* $(cjson_BUILDDIR)/

cjson_install: DESTDIR=$(BUILD_SYSROOT)
cjson_install: cjson | $(cjson_BUILDDIR)/Makefile
	$(cjson_MAKE) DESTDIR=$(DESTDIR) PREFIX= install

$(eval $(call DEF_DESTDEP,cjson))

cjson: | $(cjson_BUILDDIR)/Makefile
	$(cjson_MAKE) $(PARALLEL_BUILD) static
	$(cjson_MAKE) $(PARALLEL_BUILD) shared

cjson_%: | $(cjson_BUILDDIR)/Makefile
	$(cjson_MAKE) $(PARALLEL_BUILD) $(@:cjson_%=%)

#------------------------------------
#
jsonc_DIR=$(PKGDIR2)/json-c
jsonc_BUILDDIR=$(BUILDDIR2)/json-c-test-$(APP_BUILD)
jsonc_MAKE=$(MAKE) -C $(jsonc_BUILDDIR)

jsonc_cross_cmake_aarch64=$(BUILDDIR)/cross-aarch64.cmake

GENDIR+=$(jsonc_BUILDDIR)

jsonc_defconfig $(jsonc_BUILDDIR)/Makefile: | $(jsonc_cross_cmake_$(APP_BUILD)) $(jsonc_BUILDDIR)
	cd $(jsonc_BUILDDIR) \
	  && cmake \
	      $(jsonc_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE=%) \
		  -DCMAKE_INSTALL_PREFIX:PATH=/ \
	      -DCMAKE_INSTALL_LIBDIR:PATH=/lib \
	      -DCMAKE_INSTALL_INCLUDEDIR:PATH=/include \
	      -DINSTALL_PKGCONFIG_DIR:PATH=/lib/pkgconfig \
		  $(jsonc_DIR)

jsonc_install: DESTDIR=$(BUILD_SYSROOT)
jsonc_install: jsonc | $(jsonc_BUILDDIR)/Makefile
	$(jsonc_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,json-c)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,jsonc))

jsonc: | $(jsonc_BUILDDIR)/Makefile
	$(jsonc_MAKE)

#------------------------------------
#
attr_DIR=$(PKGDIR2)/attr
attr_BUILDDIR=$(BUILDDIR2)/attr-$(APP_BUILD)
attr_MAKE=$(MAKE) -C $(attr_BUILDDIR)

$(attr_DIR)/configure: | $(attr_DIR)/autogen.sh
	cd $(attr_DIR) \
	  && ./autogen.sh

GENDIR+=$(attr_BUILDDIR)

attr_defconfig $(attr_BUILDDIR)/Makefile: | $(attr_DIR)/configure $(attr_BUILDDIR)
	cd $(attr_BUILDDIR) \
	  && $(attr_DIR)/configure \
	  --host=`$(CC) -dumpmachine` --prefix=

attr_install: DESTDIR=$(BUILD_SYSROOT)
attr_install: | $(attr_BUILDDIR)/Makefile
	$(attr_MAKE) DESTDIR=$(DESTDIR) install

ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libattr)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libattr)
endif
	$(call CMD_RM_EMPTYDIR,--ignore-fail-on-non-empty $(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,attr))

attr: | $(attr_BUILDDIR)/Makefile
	$(attr_MAKE) $(PARALLEL_BUILD)

attr_%: | $(attr_BUILDDIR)/Makefile
	$(attr_MAKE) $(PARALLEL_BUILD) $(@:attr_%=%)

#------------------------------------
#
libcap_DIR=$(PKGDIR2)/libcap
libcap_BUILDDIR = $(BUILDDIR2)/libcap-$(APP_BUILD)
libcap_MAKE=$(MAKE) prefix="" lib=lib GOLANG="" CROSS_COMPILE=$(CROSS_COMPILE) \
    BUILD_CC=gcc -C $(libcap_BUILDDIR)

libcap_defconfig $(libcap_BUILDDIR)/Makefile:
	git clone --depth=1 $(libcap_DIR) $(libcap_BUILDDIR)
	cd $(libcap_BUILDDIR) \
	  && for i in $$($(call CMD_SORT_WS_SEP,$(wildcard $(PROJDIR)/libcap-*.patch))); do \
	      patch -p1 $(PATCH_VERBOSE) <$${i}; \
	  done

libcap_install: DESTDIR=$(BUILD_SYSROOT)
libcap_install: | $(libcap_BUILDDIR)/Makefile
	$(libcap_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libcap libpsx)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libcap))

libcap: | $(libcap_BUILDDIR)/Makefile
	$(libcap_MAKE)

libcap_%: | $(libcap_BUILDDIR)/Makefile
	$(libcap_MAKE) $(@:libcap_%=%)

#------------------------------------
#
acl_DEP=attr
acl_DIR=$(PKGDIR2)/acl
acl_BUILDDIR=$(BUILDDIR2)/acl-$(APP_BUILD)
acl_MAKE=$(MAKE) -C $(acl_BUILDDIR)

acl_INCDIR+=$(BUILD_INCDIR)
acl_LIBDIR+=$(BUILD_LIBDIR)

acl_INCDIR+=$(BUILD_SYSROOT)/include/ncursesw

GENDIR+=$(acl_BUILDDIR)

$(acl_DIR)/configure: | $(acl_DIR)/autogen.sh
	cd $(acl_DIR) \
	  && ./autogen.sh

acl_defconfig $(acl_BUILDDIR)/Makefile: | $(acl_DIR)/configure $(acl_BUILDDIR)
	cd $(acl_BUILDDIR) \
	  && $(acl_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CPPFLAGS="$(addprefix -I,$(acl_INCDIR)) $(acl_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(acl_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(addprefix -L,$(acl_LIBDIR)) $(acl_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
	      $(acl_ACARGS_$(APP_PLATFORM))

acl_install: DESTDIR=$(BUILD_SYSROOT)
acl_install: | $(acl_BUILDDIR)/Makefile
	$(acl_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libacl)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libacl)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,acl))

acl: | $(acl_BUILDDIR)/Makefile
	$(acl_MAKE) $(PARALLEL_BUILD)

acl_%: | $(acl_BUILDDIR)/Makefile
	$(acl_MAKE) $(PARALLEL_BUILD) $(@:acl_%=%)

#------------------------------------
#
libxcrypt_DIR=$(PKGDIR2)/libxcrypt
libxcrypt_BUILDDIR=$(BUILDDIR2)/libxcrypt-$(APP_BUILD)
libxcrypt_MAKE=$(MAKE) -C $(libxcrypt_BUILDDIR)

$(libxcrypt_DIR)/configure: | $(libxcrypt_DIR)/autogen.sh
	cd $(libxcrypt_DIR) \
	  && ./autogen.sh

GENDIR+=$(libxcrypt_BUILDDIR)

libxcrypt_defconfig $(libxcrypt_BUILDDIR)/Makefile: | $(libxcrypt_DIR)/configure $(libxcrypt_BUILDDIR)
	cd $(libxcrypt_BUILDDIR) \
	  && $(libxcrypt_DIR)/configure \
	  --host=`$(CC) -dumpmachine` --prefix=

libxcrypt_install: DESTDIR=$(BUILD_SYSROOT)
libxcrypt_install: | $(libxcrypt_BUILDDIR)/Makefile
	$(libxcrypt_MAKE) DESTDIR=$(DESTDIR) install

ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libcrypt)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libcrypt)
endif
	$(call CMD_RM_EMPTYDIR,--ignore-fail-on-non-empty $(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libxcrypt))

libxcrypt: | $(libxcrypt_BUILDDIR)/Makefile
	$(libxcrypt_MAKE) $(PARALLEL_BUILD)

libxcrypt_%: | $(libxcrypt_BUILDDIR)/Makefile
	$(libxcrypt_MAKE) $(PARALLEL_BUILD) $(@:libxcrypt_%=%)

#------------------------------------
# build released tar file
# dep: apt gperf
#
coreutils_DEP+=libcap
coreutils_DIR=$(PKGDIR2)/coreutils
coreutils_BUILDDIR=$(BUILDDIR2)/coreutils-$(APP_BUILD)
coreutils_MAKE=$(MAKE) -C $(coreutils_BUILDDIR)

coreutils_INCDIR+=$(BUILD_INCDIR)
coreutils_LIBDIR+=$(BUILD_LIBDIR)

GENDIR+=$(coreutils_BUILDDIR)

# if the bootstrap failed, maybe download the released tar ball instead of git repo
$(coreutils_DIR)/configure:
	cd $(coreutils_DIR) \
	  && ./bootstrap --gen

coreutils_defconfig $(coreutils_BUILDDIR)/Makefile: | $(coreutils_DIR)/configure $(coreutils_BUILDDIR)
	cd $(coreutils_BUILDDIR) \
	  && $(coreutils_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CPPFLAGS="$(coreutils_INCDIR:%=-I%)" \
	      LDFLAGS="$(coreutils_LIBDIR:%=-L%)" \
		  LIBS="$(coreutils_LIBS:%=-l%)" \
	      $(coreutils_ACARGS_$(APP_PLATFORM))

coreutils_install: DESTDIR=$(DESTDIR)
coreutils_install: | $(coreutils_BUILDDIR)/Makefile
	$(coreutils_MAKE) DESTDIR=$(DESTDIR) $(PARALLEL_BUILD) install

$(eval $(call DEF_DESTDEP,coreutils))

coreutils: | $(coreutils_BUILDDIR)/Makefile
	$(coreutils_MAKE) $(PARALLEL_BUILD)

coreutils_%: | $(coreutils_BUILDDIR)/Makefile
	$(coreutils_MAKE) $(PARALLEL_BUILD) $(@:coreutils_%=%)


#------------------------------------
# apply utilinux libuuid, libblkid
#
e2fsprogs_DEP=utilinux
e2fsprogs_DIR=$(PKGDIR2)/e2fsprogs
e2fsprogs_BUILDDIR=$(BUILDDIR2)/e2fsprogs-$(APP_BUILD)
e2fsprogs_MAKE=$(MAKE) -C $(e2fsprogs_BUILDDIR)

e2fsprogs_INCDIR+=$(BUILD_INCDIR)
e2fsprogs_LIBDIR+=$(BUILD_LIBDIR)

ifneq ($(strip $(filter utilinux,$(e2fsprogs_DEP))),)
e2fsprogs_LIBS+=blkid
e2fsprogs_ACARGS_$(APP_PLATFORM)+=--disable-libuuid --disable-libblkid
endif

GENDIR+=$(e2fsprogs_BUILDDIR)

e2fsprogs_defconfig $(e2fsprogs_BUILDDIR)/Makefile: | $(e2fsprogs_BUILDDIR)
	cd $(e2fsprogs_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(e2fsprogs_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --enable-elf-shlibs \
	      CPPFLAGS="$(e2fsprogs_INCDIR:%=-I%)" \
	      LDFLAGS="$(e2fsprogs_LIBDIR:%=-L%)" \
		  LIBS="$(e2fsprogs_LIBS:%=-l%)" \
	      $(e2fsprogs_ACARGS_$(APP_PLATFORM))


e2fsprogs_install: DESTDIR=$(BUILD_SYSROOT)
e2fsprogs_install: | $(e2fsprogs_BUILDDIR)/scrub/e2scrub.conf
	$(e2fsprogs_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    blkid com_err e2p ext2fs ss uuid)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,e2fsprogs))

$(e2fsprogs_BUILDDIR)/scrub/e2scrub.conf: e2fsprogs

e2fsprogs: | $(e2fsprogs_BUILDDIR)/Makefile
	$(e2fsprogs_MAKE) $(PARALLEL_BUILD)

e2fsprogs_%: | $(e2fsprogs_BUILDDIR)/Makefile
	$(e2fsprogs_MAKE) $(PARALLEL_BUILD) $(@:e2fsprogs_%=%)

#------------------------------------
#
mmcutils_DIR=$(PKGDIR2)/mmc-utils
mmcutils_BUILDDIR=$(BUILDDIR2)/mmcutils-$(APP_BUILD)
mmcutils_MAKE=$(MAKE) CC=$(CC) C= -C $(mmcutils_BUILDDIR)

GENDIR+=$(mmcutils_BUILDDIR)

mmcutils_defconfig $(mmcutils_BUILDDIR)/Makefile: | $(mmcutils_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) $(mmcutils_DIR)/* $(mmcutils_BUILDDIR)/

mmcutils_install: DESTDIR=$(BUILD_SYSROOT)
mmcutils_install: | $(mmcutils_BUILDDIR)/Makefile
	$(mmcutils_MAKE) DESTDIR=$(DESTDIR) prefix= install

$(eval $(call DEF_DESTDEP,mmcutils))

mmcutils: | $(mmcutils_BUILDDIR)/Makefile
	$(mmcutils_MAKE) $(PARALLEL_BUILD)

mmcutils_%: | $(mmcutils_BUILDDIR)/Makefile
	$(mmcutils_MAKE) $(PARALLEL_BUILD) $(@:mmcutils_%=%)

#------------------------------------
#
libgpiod_DIR=$(PKGDIR2)/libgpiod
libgpiod_BUILDDIR=$(BUILDDIR2)/libgpiod-$(APP_BUILD)
libgpiod_MAKE=$(MAKE) -C $(libgpiod_BUILDDIR)

ifeq (1,1)
# libgpiod2
libgpiod_MESON=. $(PYVENVDIR)/bin/activate && meson

libgpiod_CROSSFILE_bp=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
libgpiod_CROSSFILE_qemuarm64=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini

GENDIR+=$(libgpiod_BUILDDIR)

libgpiod_defconfig $(libgpiod_BUILDDIR)/build.ninja: | $(libgpiod_BUILDDIR) $(libgpiod_CROSSFILE_$(APP_PLATFORM))
	$(libgpiod_MESON) setup \
	    $(libgpiod_CROSSFILE_$(APP_PLATFORM):%=--cross-file=%) \
	    --prefix=/ \
	    --buildtype=release \
	    --default-library=both \
	    --libdir=lib \
	    -Dtools=enabled \
	    -Dtests=disabled \
		-Dbindings-glib=disabled \
	    $(libgpiod_ACARGS_$(APP_PLATFORM)) \
	    $(libgpiod_BUILDDIR) $(libgpiod_DIR)

libgpiod_install: DESTDIR=$(BUILD_SYSROOT)
libgpiod_install: | $(libgpiod_BUILDDIR)/build.ninja
	$(libgpiod_MESON) compile $(MESON_VERBOSE) -C $(libgpiod_BUILDDIR)
	$(libgpiod_MESON) install --destdir=$(DESTDIR) -C $(libgpiod_BUILDDIR)

$(eval $(call DEF_DESTDEP,libgpiod))

libgpiod: | $(libgpiod_BUILDDIR)/build.ninja
	$(libgpiod_MESON) compile $(MESON_VERBOSE) -C $(libgpiod_BUILDDIR)

else ifeq (1,1)
# old
GENDIR+=$(libgpiod_BUILDDIR)

$(libgpiod_DIR)/configure:
	cd $(dir $(@)) \
	  && NOCONFIGURE=1 ./autogen.sh

libgpiod_defconfig $(libgpiod_BUILDDIR)/Makefile: | $(libgpiod_BUILDDIR) $(libgpiod_DIR)/configure
	cd $(libgpiod_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libgpiod_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  --enable-tools \
	      $(libgpiod_ACARGS_$(APP_PLATFORM))

libgpiod_install: DESTDIR=$(BUILD_SYSROOT)
libgpiod_install: | $(libgpiod_BUILDDIR)/Makefile
	$(libgpiod_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,liblibgpiod)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libgpiod)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libgpiod))

libgpiod: | $(libgpiod_BUILDDIR)/Makefile
	$(libgpiod_MAKE) $(PARALLEL_BUILD)

libgpiod_%: | $(libgpiod_BUILDDIR)/Makefile
	$(libgpiod_MAKE) $(PARALLEL_BUILD) $(@:libgpiod_%=%)

# end of libgpiod
endif

#------------------------------------
#
zlib_DIR=$(PKGDIR2)/zlib
zlib_BUILDDIR?=$(BUILDDIR2)/zlib-$(APP_BUILD)
zlib_MAKE=$(MAKE) DESTDIR=$(DESTDIR) -C $(zlib_BUILDDIR)

GENDIR+=$(zlib_BUILDDIR)

zlib_defconfig $(zlib_BUILDDIR)/configure.log: | $(zlib_BUILDDIR)
	cd $(zlib_BUILDDIR) \
	  && prefix= CROSS_PREFIX=$(CROSS_COMPILE) \
	      CFLAGS="$(zlib_CFLAGS_$(APP_PLATFORM))" \
	      $(zlib_DIR)/configure $(zlib_ACARGS_$(APP_PLATFORM))

zlib_install: DESTDIR=$(BUILD_SYSROOT)
zlib_install: | $(zlib_BUILDDIR)/configure.log
	$(zlib_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,zlib)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,zlib))

zlib_distclean:
	$(RMTREE) $(zlib_BUILDDIR)

zlib: | $(zlib_BUILDDIR)/configure.log
	$(zlib_MAKE) $(PARALLEL_BUILD)

zlib_%: | $(zlib_BUILDDIR)/configure.log
	$(zlib_MAKE) $(PARALLEL_BUILD) $(patsubst _%,%,$(@:zlib%=%))

#------------------------------------
#
lzo_DIR=$(PKGDIR2)/lzo
lzo_BUILDDIR=$(BUILDDIR2)/lzo-$(APP_BUILD)
lzo_MAKE=$(MAKE) -C $(lzo_BUILDDIR)

GENDIR+=$(lzo_BUILDDIR)

lzo_defconfig $(lzo_BUILDDIR)/Makefile: | $(lzo_BUILDDIR)
	cd $(lzo_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(lzo_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      --enable-shared

lzo_install: DESTDIR=$(BUILD_SYSROOT)
lzo_install: | $(lzo_BUILDDIR)/Makefile
	$(lzo_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,liblzo2)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,lzo2)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,lzo))

lzo: | $(lzo_BUILDDIR)/Makefile
	$(lzo_MAKE) $(PARALLEL_BUILD)

lzo_%: | $(lzo_BUILDDIR)/Makefile
	$(lzo_MAKE) $(PARALLEL_BUILD) $(@:lzo_%=%)

#------------------------------------
#
gnulib_DIR=$(PKGDIR2)/gnulib

#------------------------------------
#
tar_DEP=
tar_DIR=$(PKGDIR2)/tar
tar_BUILDDIR=$(BUILDDIR2)/tar-$(APP_BUILD)
tar_MAKE=$(MAKE) -C $(tar_BUILDDIR)

tar_INCDIR=$(BUILD_INCDIR)
tar_LIBDIR=$(BUILD_LIBDIR)

GENDIR+=$(tar_BUILDDIR)

tar_ACPREREQS+=$(tar_DIR)/configure $(tar_DIR)/paxutils/Make.rules \
    $(tar_DIR)/gnulib/Makefile

tar_configure $(tar_ACPREREQS): | $(wildcard $(tar_DIR)/bootstrap)
	cd $(tar_DIR) \
	  && ./bootstrap --skip-po --copy \
	      $(if $(wildcard $(gnulib_DIR)/gnulib-tool),--gnulib-refdir=$(gnulib_DIR))

tar_defconfig $(tar_BUILDDIR)/Makefile: | $(tar_ACPREREQS) $(tar_BUILDDIR)
	cd $(tar_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(tar_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix=

tar_install: DESTDIR=$(BUILD_SYSROOT)
tar_install: | $(tar_BUILDDIR)/Makefile
	$(tar_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,tar))

tar: | $(tar_BUILDDIR)/Makefile
	$(tar_MAKE) $(PARALLEL_BUILD)

tar_%: | $(tar_BUILDDIR)/Makefile
	$(tar_MAKE) $(PARALLEL_BUILD) $(@:tar_%=%)

#------------------------------------
# ubifs dep: e2fsprogs,lzo
# jfss2 dep: acl
# dep: zlib openssl
#
mtdutils_DEP=zlib acl lzo e2fsprogs openssl
mtdutils_DIR=$(PKGDIR2)/mtd-utils
mtdutils_BUILDDIR=$(BUILDDIR2)/mtdutils-$(APP_BUILD)
mtdutils_MAKE=$(MAKE) -C $(mtdutils_BUILDDIR)

mtdutils_INCDIR=$(BUILD_SYSROOT)/include
mtdutils_LIBDIR=$(BUILD_SYSROOT)/lib $(BUILD_SYSROOT)/lib64

$(mtdutils_DIR)/configure: | $(mtdutils_DIR)/autogen.sh
	cd $(mtdutils_DIR) \
	  && ./autogen.sh

GENDIR+=$(mtdutils_BUILDDIR)

# add --without-crypto, openssl remove the support
mtdutils_defconfig $(mtdutils_BUILDDIR)/Makefile: | $(mtdutils_DIR)/configure $(mtdutils_BUILDDIR)
	cd $(mtdutils_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(mtdutils_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  --without-zstd --without-selinux \
		  --without-tests \
		  --without-crypto \
	      CFLAGS="$(addprefix -I,$(mtdutils_INCDIR))" \
	      LDFLAGS="$(addprefix -L,$(mtdutils_LIBDIR))"

mtdutils_install: DESTDIR=$(BUILD_SYSROOT)
mtdutils_install: | $(mtdutils_BUILDDIR)/Makefile
	$(mtdutils_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,mtdutils))

mtdutils: | $(mtdutils_BUILDDIR)/Makefile
	$(mtdutils_MAKE) $(PARALLEL_BUILD)

mtdutils_%: | $(mtdutils_BUILDDIR)/Makefile
	$(mtdutils_MAKE) $(PARALLEL_BUILD) $(@:mtdutils_%=%)

#------------------------------------
#
popt_DEP=
popt_DIR=$(PKGDIR2)/popt
popt_BUILDDIR=$(BUILDDIR2)/popt-$(APP_BUILD)
popt_MAKE=$(MAKE) -C $(popt_BUILDDIR)

popt_INCDIR=$(BUILD_INCDIR)
popt_LIBDIR=$(BUILD_LIBDIR)

popt_ac $(popt_DIR)/configure: | $(wildcard $(popt_DIR)/autogen.sh)
	cd $(popt_DIR) \
	  && ./autogen.sh

GENDIR+=$(popt_BUILDDIR)

popt_defconfig $(popt_BUILDDIR)/Makefile: | $(popt_DIR)/configure $(popt_BUILDDIR)
	cd $(popt_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(popt_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CFLAGS="$(popt_INCDIR:%=-I%)" \
	      LDFLAGS="$(popt_LIBDIR:%=-L%)"

popt_install: DESTDIR=$(BUILD_SYSROOT)
popt_install: | $(popt_BUILDDIR)/Makefile
	$(popt_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,popt))

popt: | $(popt_BUILDDIR)/Makefile
	$(popt_MAKE) $(PARALLEL_BUILD)

popt_%: | $(popt_BUILDDIR)/Makefile
	$(popt_MAKE) $(PARALLEL_BUILD) $(@:popt_%=%)

#------------------------------------
#
libaio_DEP=
libaio_DIR=$(PKGDIR2)/libaio
libaio_BUILDDIR=$(BUILDDIR2)/libaio-$(APP_BUILD)
libaio_MAKE=$(MAKE) \
    $(foreach i,CC AR RANLIB,$(i)=$($(i))) \
    -C $(libaio_BUILDDIR)

libaio_INCDIR=$(BUILD_INCDIR)
libaio_LIBDIR=$(BUILD_LIBDIR)

GENDIR+=$(libaio_BUILDDIR)

libaio_defconfig $(libaio_BUILDDIR)/Makefile: | $(libaio_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) --ignore-missing-args $(libaio_DIR)/* $(libaio_BUILDDIR)/

libaio_install: DESTDIR=$(BUILD_SYSROOT)
libaio_install: | $(libaio_BUILDDIR)/Makefile
	$(libaio_MAKE) DESTDIR=$(DESTDIR) prefix=/ install

$(eval $(call DEF_DESTDEP,libaio))

libaio: | $(libaio_BUILDDIR)/Makefile
	$(libaio_MAKE) $(PARALLEL_BUILD)

libaio_%: | $(libaio_BUILDDIR)/Makefile
	$(libaio_MAKE) $(PARALLEL_BUILD) $(@:libaio_%=%)

#------------------------------------
#
lvm2_DEP=libaio
lvm2_DIR=$(PKGDIR2)/lvm2
lvm2_BUILDDIR=$(BUILDDIR2)/lvm2-$(APP_BUILD)
lvm2_MAKE=$(MAKE) -C $(lvm2_BUILDDIR)

lvm2_INCDIR=$(BUILD_INCDIR)
lvm2_LIBDIR=$(BUILD_LIBDIR)

GENDIR+=$(lvm2_BUILDDIR)

# bug in upstream - inproper reference source while build out of tree
lvm2_defconfig $(lvm2_BUILDDIR)/Makefile: | $(lvm2_DIR)/configure $(lvm2_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) --ignore-missing-args $(lvm2_DIR)/* $(lvm2_BUILDDIR)/
	cd $(lvm2_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) ./configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CFLAGS="$(lvm2_INCDIR:%=-I%)" \
	      LDFLAGS="$(lvm2_LIBDIR:%=-L%)"

lvm2_install: DESTDIR=$(BUILD_SYSROOT)
lvm2_install: | $(lvm2_BUILDDIR)/Makefile
	$(lvm2_MAKE) DESTDIR=$(DESTDIR) install
	$(MAKE) -C $(lvm2_BUILDDIR)/libdm DESTDIR=$(DESTDIR) install_pkgconfig

$(eval $(call DEF_DESTDEP,lvm2))

lvm2: | $(lvm2_BUILDDIR)/Makefile
	$(lvm2_MAKE) $(PARALLEL_BUILD)

lvm2_%: | $(lvm2_BUILDDIR)/Makefile
	$(lvm2_MAKE) $(PARALLEL_BUILD) $(@:lvm2_%=%)

#------------------------------------
#
cryptsetup_DEP=popt lvm2 jsonc openssl utilinux
cryptsetup_DIR=$(PKGDIR2)/cryptsetup
cryptsetup_BUILDDIR=$(BUILDDIR2)/cryptsetup-$(APP_PLATFORM)
cryptsetup_MESON=. $(PYVENVDIR)/bin/activate && $(1) meson

cryptsetup_INCDIR=$(BUILD_INCDIR)
cryptsetup_LIBDIR=$(BUILD_LIBDIR)

cryptsetup_CROSSFILE-bp=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
cryptsetup_CROSSFILE-qemuarm64=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
cryptsetup_CROSSFILE-air192=$(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini

GENDIR+=$(BUILDDIR) $(cryptsetup_BUILDDIR)

ifneq ($(cryptsetup_CROSSFILE-$(APP_PLATFORM)),)
cryptsetup_cross_file: $(cryptsetup_CROSSFILE-$(APP_PLATFORM))
endif

# Configure needs the target headers, libraries and pkg-config metadata first.
.PHONY: cryptsetup_dependencies cryptsetup_defconfig cryptsetup cryptsetup_install
cryptsetup_dependencies:
	$(MAKE) $(addsuffix _destdep_install,$(cryptsetup_DEP))
	$(MAKE) -C $(lvm2_BUILDDIR)/libdm DESTDIR=$(BUILD_SYSROOT) install_pkgconfig

cryptsetup_defconfig $(cryptsetup_BUILDDIR)/build.ninja: | cryptsetup_dependencies $(cryptsetup_BUILDDIR) $(PYVENVDIR) $(cryptsetup_CROSSFILE-$(APP_PLATFORM))
	$(call cryptsetup_MESON,$(BUILD_PKGCFG_ENV)) setup $(if $(wildcard $(cryptsetup_BUILDDIR)/build.ninja),--reconfigure) \
	    $(cryptsetup_CROSSFILE-$(APP_PLATFORM):%=--cross-file %) \
	    --prefix=/ \
	    --libdir=lib \
	    -Dasciidoc=disabled \
	    -Dssh-token=false \
		-Dc_args="$(cryptsetup_INCDIR:%=-I%)" \
		-Dcpp_args="$(cryptsetup_INCDIR:%=-I%)" \
		-Dc_link_args="$(cryptsetup_LIBDIR:%=-L%) $(cryptsetup_LIBDIR:%=-Wl,-rpath-link=%)" \
		-Dcpp_link_args="$(cryptsetup_LIBDIR:%=-L%) $(cryptsetup_LIBDIR:%=-Wl,-rpath-link=%)" \
	    $(cryptsetup_BUILDDIR) $(cryptsetup_DIR)

cryptsetup_install: DESTDIR=$(BUILD_SYSROOT)
cryptsetup_install: | $(cryptsetup_BUILDDIR)/build.ninja
	$(call cryptsetup_MESON) compile $(MESON_VERBOSE) -C $(cryptsetup_BUILDDIR)
	$(call cryptsetup_MESON) install --destdir=$(DESTDIR) -C $(cryptsetup_BUILDDIR)

$(eval $(call DEF_DESTDEP,cryptsetup))

cryptsetup: | $(cryptsetup_BUILDDIR)/build.ninja
	$(call cryptsetup_MESON) compile $(MESON_VERBOSE) -C $(cryptsetup_BUILDDIR)

#------------------------------------
# currently build for ub20
# https://gitlab.com/qemu-project/qemu.git
#
qemu_DEP=mtdutils glib
qemu_DIR=$(PKGDIR2)/qemu
qemu_BUILDDIR=$(BUILDDIR2)/qemu-$(APP_BUILD)
qemu_MAKE=. $(PYVENVDIR)/bin/activate && $(MAKE) -C $(qemu_BUILDDIR)

qemu_INCDIR=$(BUILD_INCDIR)
qemu_LIBDIR=$(BUILD_LIBDIR)

qemu_TARGET+=aarch64-softmmu arm-softmmu x86_64-softmmu
qemu_TARGET+=aarch64-linux-user arm-linux-user x86_64-linux-user

GENDIR+=$(qemu_BUILDDIR)

qemu_defconfig $(qemu_BUILDDIR)/Makefile: | $(qemu_DIR)/configure $(qemu_BUILDDIR)
	cd $(qemu_BUILDDIR) \
	  && . $(PYVENVDIR)/bin/activate \
	  && $(BUILD_PKGCFG_ENV) $(qemu_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix=/ \
		  --target-list="$(qemu_TARGET)" \
	      CFLAGS="$(addprefix -I,$(qemu_INCDIR))" \
	      LDFLAGS="$(addprefix -L,$(qemu_LIBDIR))" \

qemu_install: DESTDIR=$(BUILD_SYSROOT)
qemu_install: | $(qemu_BUILDDIR)/Makefile
	$(qemu_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,qemu))

qemu: | $(qemu_BUILDDIR)/Makefile
	$(qemu_MAKE) $(PARALLEL_BUILD)

qemu_%: | $(qemu_BUILDDIR)/Makefile
	$(qemu_MAKE) $(PARALLEL_BUILD) $(@:qemu_%=%)



#------------------------------------
# dep: libubootenv-dev libconfig-dev liblua5.4-dev libubi-dev libmtd-dev
#
swupdate_DIR?=$(PROJDIR)/package/swupdate-2020.04
swupdate_BUILDDIR?=$(swupdate_DIR)
swupdate_MAKE=$(MAKE) -C $(swupdate_BUILDDIR)

GENDIR+=$(swupdate_BUILDDIR)

swupdate_defconfig $(swupdate_BUILDDIR)/.config: | $(swupdate_BUILDDIR)
	cp $(CP_VERBOSE) $(PROJDIR)/package/br2/swupdate/hc1703.config $(swupdate_BUILDDIR)/.config
	yes "" | $(swupdate_MAKE) oldconfig

$(addprefix swupdate_,mrproper distclean clean):
	$(swupdate_MAKE) $(@:swupdate_%=%)

swupdate: | $(swupdate_BUILDDIR)/.config
	$(swupdate_MAKE)

swupdate_%: | $(swupdate_BUILDDIR)/.config
	$(swupdate_MAKE) $*

#------------------------------------
#
include builder/ncursesw.mk

#------------------------------------
#
procps_DEPS+=ncursesw
procps_DIR=$(PKGDIR2)/procps
procps_BUILDDIR=$(BUILDDIR2)/procps-$(APP_BUILD)
procps_MAKE=$(MAKE) -C $(procps_BUILDDIR)

$(procps_DIR)/configure: | $(procps_DIR)/autogen.sh
	cd $(procps_DIR) \
	  && ./autogen.sh

GENDIR+=$(procps_BUILDDIR)

procps_defconfig $(procps_BUILDDIR)/Makefile: | $(procps_DIR)/configure $(procps_BUILDDIR)
	cd $(procps_BUILDDIR) \
	  && $(procps_DIR)/configure \
	  --host=`$(CC) -dumpmachine` --prefix=

procps_install: DESTDIR=$(BUILD_SYSROOT)
procps_install: | $(procps_BUILDDIR)/Makefile
	$(procps_MAKE) DESTDIR=$(DESTDIR) install

ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libprocps)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libprocps)
endif
	$(call CMD_RM_EMPTYDIR,--ignore-fail-on-non-empty $(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,procps))

procps: | $(procps_BUILDDIR)/Makefile
	$(procps_MAKE) $(PARALLEL_BUILD)

procps_%: | $(procps_BUILDDIR)/Makefile
	$(procps_MAKE) $(PARALLEL_BUILD) $(@:procps_%=%)

#------------------------------------
#
readline_DEP=ncursesw
readline_DIR=$(PKGDIR2)/readline
readline_BUILDDIR=$(BUILDDIR2)/readline-$(APP_PLATFORM)
readline_INCDIR+=$(BUILD_INCDIR)
readline_LIBDIR+=$(BUILD_LIBDIR)

readline_MAKE=$(MAKE) -C $(readline_BUILDDIR)

GENDIR+=$(readline_BUILDDIR)

readline_defconfig $(readline_BUILDDIR)/Makefile: | $(readline_BUILDDIR)
	cd $(readline_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(readline_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  CPPFLAGS="$(addprefix -I,$(readline_INCDIR))" \
		  LDFLAGS="$(addprefix -L,$(readline_LIBDIR))"

readline_install: DESTDIR=$(BUILD_SYSROOT)
readline_install: | $(readline_BUILDDIR)/Makefile
	$(readline_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,readline))

readline_distclean:
	$(RMTREE) $(readline_BUILDDIR)

readline: | $(readline_BUILDDIR)/Makefile
	$(readline_MAKE) $(PARALLEL_BUILD)

readline_%: | $(readline_BUILDDIR)/Makefile
	$(readline_MAKE) $(PARALLEL_BUILD) $(@:readline_%=%)

#------------------------------------
#
TOOLCHAIN_I18NPATH=$(TOOLCHAIN_SYSROOT)/usr/share/i18n
CMD_LOCALE_BASE=I18NPATH=$(TOOLCHAIN_I18NPATH) localedef
CMD_LOCALE_COMPILE=$(if $(2),,$(error "CMD_LOCALE_COMPILE invalid argument")) \
    $(CMD_LOCALE_BASE) -i $1 -f $2 $(or $(3),$(1).$(2))
CMD_LOCALE_AR=$(if $(2),,$(error "CMD_LOCALE_AR invalid argument")) \
    $(CMD_LOCALE_BASE) --add-to-archive --replace --prefix=$(1) $(2)
CMD_LOCALE_LIST=$(if $(1),,$(error "CMD_LOCALE_LIST invalid argument")) \
    $(CMD_LOCALE_BASE) --list-archive --prefix=$(1)
CMD_CHARMAP_INST=rsync -a $(RSYNC_VERBOSE) --ignore-missing-args \
    $(patsubst %,$(TOOLCHAIN_I18NPATH)/charmaps/%.gz,$(2)) \
    $(1)/usr/share/i18n/charmaps/

locale_BUILDDIR=$(BUILDDIR)/locale-$(APP_BUILD)

GENDIR+=$(locale_BUILDDIR)

locale_install: | $(locale_BUILDDIR)
locale_install: DESTDIR=$(BUILDDIR)/locale-destdir
locale_install:
	[ -d "$(DESTDIR)/usr/lib/locale" ] || $(MKDIR) $(DESTDIR)/usr/lib/locale
	[ -d "$(DESTDIR)/usr/share/i18n/charmaps" ] || $(MKDIR) $(DESTDIR)/usr/share/i18n/charmaps
ifneq ($(strip $(filter locale_posix2c,$(APP_ATTR))),)
	$(call CMD_LOCALE_COMPILE,POSIX,UTF-8,$(locale_BUILDDIR)/C.UTF-8) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/C.UTF-8)
else
	$(call CMD_LOCALE_COMPILE,C,UTF-8,$(locale_BUILDDIR)/C.UTF-8) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/C.UTF-8)
endif
	$(call CMD_LOCALE_COMPILE,POSIX,UTF-8,$(locale_BUILDDIR)/POSIX.UTF-8) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/POSIX.UTF-8)
	$(call CMD_LOCALE_COMPILE,en_US,UTF-8,$(locale_BUILDDIR)/en_US.UTF-8) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/en_US.UTF-8)
	$(call CMD_LOCALE_COMPILE,zh_TW,UTF-8,$(locale_BUILDDIR)/zh_TW.UTF-8) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/zh_TW.UTF-8)
	$(call CMD_LOCALE_COMPILE,zh_TW,BIG5,$(locale_BUILDDIR)/zh_TW.BIG5) || [ $$? -eq 1 ]
	$(call CMD_LOCALE_AR,$(DESTDIR),$(locale_BUILDDIR)/zh_TW.BIG5)
	$(call CMD_CHARMAP_INST,$(DESTDIR),UTF-8)
	$(call CMD_CHARMAP_INST,$(DESTDIR),BIG5)
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/usr/share/i18n/charmaps)
	# @echo "Locale archived: $$($(call CMD_LOCALE_LIST,$(DESTDIR)) | xargs)"

$(eval $(call DEF_DESTDEP,locale))
# 	# @echo "Locale:"
# 	# @$(call CMD_LOCALE_LIST,$(DESTDIR))

#------------------------------------
#
sqlite3_DIR?=$(PKGDIR2)/sqlite
sqlite3_BUILDDIR?=$(BUILDDIR2)/sqlite3-$(APP_BUILD)
sqlite3_MAKE=$(MAKE) -C $(sqlite3_BUILDDIR)

GENDIR+=$(sqlite3_BUILDDIR)

sqlite3_defconfig $(sqlite3_BUILDDIR)/Makefile: | $(sqlite3_BUILDDIR)
	cd $(sqlite3_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(sqlite3_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(sqlite3_ACARGS_$(APP_PLATFORM))

sqlite3_install: DESTDIR=$(BUILD_SYSROOT)
sqlite3_install: | $(sqlite3_BUILDDIR)/Makefile
	$(sqlite3_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib64,sqlite3)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,sqlite3)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,sqlite3))

sqlite3: | $(sqlite3_BUILDDIR)/Makefile
	$(sqlite3_MAKE) $(PARALLEL_BUILD)

sqlite3_%: | $(sqlite3_BUILDDIR)/Makefile
	$(sqlite3_MAKE) $(PARALLEL_BUILD) $(@:sqlite3_%=%)

#------------------------------------
#
libiconv_DIR?=$(PKGDIR2)/libiconv
libiconv_BUILDDIR?=$(BUILDDIR2)/libiconv-$(APP_PLATFORM)
libiconv_MAKE=$(MAKE) -C $(libiconv_BUILDDIR)

# $(libiconv_DIR)/configure: | $(libiconv_DIR)/autogen.sh
# 	cd $(libiconv_DIR) \
# 	  && ./autogen.sh --skip-gnulib

GENDIR+=$(libiconv_BUILDDIR)

libiconv_defconfig $(libiconv_BUILDDIR)/Makefile: | $(libiconv_DIR)/configure $(libiconv_BUILDDIR)
	cd $(libiconv_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libiconv_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  --enable-year2038 \
	      $(libiconv_ACARGS_$(APP_PLATFORM))

libiconv_install: DESTDIR=$(BUILD_SYSROOT)
libiconv_install: | $(libiconv_BUILDDIR)/Makefile
	$(libiconv_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    libasprintf liblibiconvlib liblibiconvpo liblibiconvsrc libtextstyle)
endif

$(eval $(call DEF_DESTDEP,libiconv))

libiconv: | $(libiconv_BUILDDIR)/Makefile
	$(libiconv_MAKE) $(PARALLEL_BUILD)

libiconv_%: | $(libiconv_BUILDDIR)/Makefile
	$(libiconv_MAKE) $(PARALLEL_BUILD) $(@:libiconv_%=%)

#------------------------------------
#
gettext_DIR?=$(PKGDIR2)/gettext
gettext_BUILDDIR?=$(BUILDDIR2)/gettext-$(APP_PLATFORM)
gettext_MAKE=$(MAKE) -C $(gettext_BUILDDIR)
gettext_ACARGS_$(APP_PLATFORM)=$(libiconv_DESTDIR:%=--with-libiconv-prefix=%)

# $(gettext_DIR)/configure: | $(gettext_DIR)/autogen.sh
# 	cd $(gettext_DIR) \
# 	  && ./autogen.sh --skip-gnulib

GENDIR+=$(gettext_BUILDDIR)

gettext_defconfig $(gettext_BUILDDIR)/Makefile: | $(gettext_DIR)/configure $(gettext_BUILDDIR)
	cd $(gettext_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(gettext_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  --enable-year2038 \
	      $(gettext_ACARGS_$(APP_PLATFORM))

gettext_install: DESTDIR=$(BUILD_SYSROOT)
gettext_install: | $(gettext_BUILDDIR)/gettext-tools/src/.libs/xgettext
	$(gettext_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    libasprintf libgettextlib libgettextpo libgettextsrc libtextstyle)
endif

$(eval $(call DEF_DESTDEP,gettext))

$(gettext_BUILDDIR)/gettext-tools/src/.libs/xgettext: gettext

gettext: | $(gettext_BUILDDIR)/Makefile
# DESTDIR is used while building gettext
	DESTDIR= $(gettext_MAKE) DESTDIR= $(PARALLEL_BUILD)

gettext_%: | $(gettext_BUILDDIR)/Makefile
	$(gettext_MAKE) $(PARALLEL_BUILD) $(@:gettext_%=%)

#------------------------------------
#
iconvgettext_BUILDDIR=$(BUILDDIR2)/iconvgettext-$(APP_BUILD)

iconvgettext_install: DESTDIR=$(BUILD_SYSROOT)
iconvgettext_install:
	# $(RMTREE) $(gettext_BUILDDIR) $(libiconv_BUILDDIR)
	$(MAKE) DESTDIR=$(DESTDIR) libiconv_install
	$(MAKE) libiconv_DESTDIR=$(DESTDIR) DESTDIR=$(DESTDIR) gettext_install
	# $(RMTREE) $(libiconv_BUILDDIR)
	# $(MAKE) DESTDIR=$(DESTDIR) libiconv_install

$(eval $(call DEF_DESTDEP,iconvgettext))

#------------------------------------
#
# oniguruma_DIR?=$(PKGDIR2)/oniguruma
oniguruma_DIR?=$(PKGDIR)/onig-6.9.9
oniguruma_BUILDDIR?=$(BUILDDIR2)/oniguruma-$(APP_PLATFORM)
oniguruma_MAKE=$(MAKE) -C $(oniguruma_BUILDDIR)

GENDIR+=$(oniguruma_BUILDDIR)

$(oniguruma_DIR)/configure:
	cd $(oniguruma_DIR) && ./autogen.sh

oniguruma_defconfig $(oniguruma_BUILDDIR)/Makefile: | $(oniguruma_DIR)/configure $(oniguruma_BUILDDIR)
	cd $(oniguruma_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(oniguruma_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(oniguruma_ACARGS_$(APP_PLATFORM))

oniguruma_install: DESTDIR=$(BUILD_SYSROOT)
oniguruma_install: | $(oniguruma_BUILDDIR)/Makefile
	$(oniguruma_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,liboniguruma-8 liboniguruma-posix)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,liboniguruma-8 liboniguruma-posix)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,oniguruma))

oniguruma: | $(oniguruma_BUILDDIR)/Makefile
	$(oniguruma_MAKE) $(PARALLEL_BUILD)

oniguruma_%: | $(oniguruma_BUILDDIR)/Makefile
	$(oniguruma_MAKE) $(PARALLEL_BUILD) $(@:oniguruma_%=%)




#------------------------------------
#
pcre2_DIR?=$(PKGDIR2)/pcre2
pcre2_BUILDDIR?=$(BUILDDIR2)/pcre2-$(APP_BUILD)
pcre2_MAKE=$(MAKE) -C $(pcre2_BUILDDIR)

GENDIR+=$(pcre2_BUILDDIR)

$(pcre2_DIR)/configure: | $(pcre2_DIR)/autogen.sh
	cd $(pcre2_DIR) \
	  && ./autogen.sh

pcre2_defconfig $(pcre2_BUILDDIR)/Makefile: | $(pcre2_DIR)/configure $(pcre2_BUILDDIR)
	cd $(pcre2_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(pcre2_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(pcre2_ACARGS_$(APP_PLATFORM))

pcre2_install: DESTDIR=$(BUILD_SYSROOT)
pcre2_install: | $(pcre2_BUILDDIR)/Makefile
	$(pcre2_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libpcre2-8 libpcre2-posix)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libpcre2-8 libpcre2-posix)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,pcre2))

pcre2: | $(pcre2_BUILDDIR)/Makefile
	$(pcre2_MAKE) $(PARALLEL_BUILD)

pcre2_%: | $(pcre2_BUILDDIR)/Makefile
	$(pcre2_MAKE) $(PARALLEL_BUILD) $(@:pcre2_%=%)

#------------------------------------
# dep apt: texinfo
#
libffi_DIR?=$(PKGDIR2)/libffi
libffi_BUILDDIR?=$(BUILDDIR2)/libffi-$(APP_BUILD)
libffi_MAKE=$(MAKE) -C $(libffi_BUILDDIR)

$(libffi_DIR)/configure: | $(libffi_DIR)/autogen.sh
	cd $(libffi_DIR) \
	  && ./autogen.sh

GENDIR+=$(libffi_BUILDDIR)

libffi_defconfig $(libffi_BUILDDIR)/Makefile: | $(libffi_DIR)/configure $(libffi_BUILDDIR)
	cd $(libffi_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libffi_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(libffi_ACARGS_$(APP_PLATFORM))

libffi_install: DESTDIR=$(BUILD_SYSROOT)
libffi_install: | $(libffi_BUILDDIR)/Makefile
	$(libffi_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib64,libffi)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libffi)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libffi))

libffi: | $(libffi_BUILDDIR)/Makefile
	$(libffi_MAKE) $(PARALLEL_BUILD)

libffi_%: | $(libffi_BUILDDIR)/Makefile
	$(libffi_MAKE) $(PARALLEL_BUILD) $(@:libffi_%=%)

#------------------------------------
# try the released source package, not git
#
libasound_DIR?=$(PKGDIR2)/alsa-lib
libasound_BUILDDIR?=$(BUILDDIR2)/libasound-$(APP_BUILD)
libasound_MAKE=$(MAKE) -C $(libasound_BUILDDIR)

GENDIR+=$(libasound_BUILDDIR)

libasound_defconfig $(libasound_BUILDDIR)/Makefile: | $(libasound_DIR)/configure $(libasound_BUILDDIR)
	cd $(libasound_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libasound_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(libasound_ACARGS_$(APP_PLATFORM))

libasound_install: DESTDIR=$(BUILD_SYSROOT)
libasound_install: | $(libasound_BUILDDIR)/Makefile
	$(libasound_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib64,libasound)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libasound)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libasound))

libasound: | $(libasound_BUILDDIR)/Makefile
	$(libasound_MAKE) $(PARALLEL_BUILD)

libasound_%: | $(libasound_BUILDDIR)/Makefile
	$(libasound_MAKE) $(PARALLEL_BUILD) $(@:libasound_%=%)

#------------------------------------
# WIP
# patch configure.ac
#   marked AC_TRY_RUN
# dependent: ncurses
#
screen_DEP=ncursesw terminfo libxcrypt acl
screen_DIR=$(PKGDIR2)/screen/src
screen_BUILDDIR=$(BUILDDIR2)/screen-$(APP_PLATFORM)

screen_INCDIR+=$(BUILD_INCDIR) $(BUILD_SYSROOT)/include/ncursesw
screen_LIBDIR+=$(BUILD_LIBDIR)

screen_ACARGS+=--disable-pam

screen_MAKE=$(MAKE) -C $(screen_BUILDDIR)

GENDIR+=$(screen_BUILDDIR)

$(screen_DIR)/configure:
	cd $(screen_DIR) \
	  && ./autogen.sh

screen_defconfig $(screen_BUILDDIR)/Makefile: | $(screen_BUILDDIR) $(screen_DIR)/configure
	cd $(screen_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(screen_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CPPFLAGS="$(screen_INCDIR:%=-I%) -I$(screen_DIR) $(screen_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(screen_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(screen_LIBDIR:%=-L%) $(screen_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
	      $(screen_ACARGS) $(screen_ACARGS_$(APP_PLATFORM))

screen_install: DESTDIR=$(BUILD_SYSROOT)
screen_install: | $(screen_BUILDDIR)/Makefile
	$(screen_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,screen))

screen_distclean:
	$(RM) $(screen_BUILDDIR)

screen: | $(screen_BUILDDIR)/Makefile
	$(screen_MAKE) $(PARALLEL_BUILD)

screen_%: | $(screen_BUILDDIR)/Makefile
	$(screen_MAKE) $(PARALLEL_BUILD) $(@:screen_%=%)

#------------------------------------
#
libevent_DIR?=$(PKGDIR2)/libevent
libevent_BUILDDIR?=$(BUILDDIR2)/libevent-$(APP_PLATFORM)
libevent_MAKE=$(MAKE) -C $(libevent_BUILDDIR)

libevent_ACARGS_CPPFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)
libevent_ACARGS_LDFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)

$(libevent_DIR)/configure: | $(libevent_DIR)/autogen.sh
	cd $(libevent_DIR) \
	  && ./autogen.sh

GENDIR+=$(libevent_BUILDDIR)

libevent_defconfig $(libevent_BUILDDIR)/Makefile: | $(libevent_DIR)/configure $(libevent_BUILDDIR)
	cd $(libevent_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libevent_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --disable-openssl \
		  --disable-mbedtls --with-pic \
	      CPPFLAGS="$(addprefix -I,$(libevent_INCDIR)) $(libevent_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(libevent_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(addprefix -L,$(libevent_LIBDIR)) $(libevent_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
	      $(libevent_ACARGS_$(APP_PLATFORM))

libevent_install: DESTDIR=$(BUILD_SYSROOT)
libevent_install: | $(libevent_BUILDDIR)/Makefile
	$(libevent_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    libevent_core libevent_extra libevent libevent_pthreads)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    libevent_core libevent_extra libevent libevent_pthreads)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libevent))

libevent: | $(libevent_BUILDDIR)/Makefile
	$(libevent_MAKE) $(PARALLEL_BUILD)

libevent_%: | $(libevent_BUILDDIR)/Makefile
	$(libevent_MAKE) $(PARALLEL_BUILD) $(@:libevent_%=%)

#------------------------------------
# dep ncursesw libevent locale terminfo
#
tmux_DEP=ncursesw libevent locale terminfo
tmux_DIR=$(PKGDIR2)/tmux
tmux_BUILDDIR?=$(BUILDDIR2)/tmux-$(APP_BUILD)
tmux_MAKE=$(MAKE) -C $(tmux_BUILDDIR)

ifneq ($(strip $(filter iq9,$(APP_PLATFORM))),)
tmux_INCDIR+=$(TOOLCHAIN_SYSROOT)/include $(TOOLCHAIN_SYSROOT)/usr/include
tmux_LIBDIR+=$(TOOLCHAIN_SYSROOT)/lib $(TOOLCHAIN_SYSROOT)/usr/lib
tmux_INCDIR+=$(BUILD_SYSROOT)/include $(BUILD_SYSROOT)/include/ncursesw
tmux_LIBDIR+=$(BUILD_SYSROOT)/lib $(BUILD_SYSROOT)/lib64
else
tmux_INCDIR+=$(BUILD_SYSROOT)/include $(BUILD_SYSROOT)/include/ncursesw
tmux_LIBDIR+=$(BUILD_SYSROOT)/lib $(BUILD_SYSROOT)/lib64
endif

tmux_ACARGS_CPPFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)
tmux_ACARGS_LDFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)

# tmux_ACARGS_$(APP_PLATFORM)+=ac_cv_func_strtonum_working=no

$(tmux_DIR)/configure:
	cd $(tmux_DIR) \
	  && ./autogen.sh

GENDIR+=$(tmux_BUILDDIR)

tmux_defconfig $(tmux_BUILDDIR)/Makefile: | $(tmux_DIR)/configure $(tmux_BUILDDIR)
	cd $(tmux_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(tmux_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CPPFLAGS="$(addprefix -I,$(tmux_INCDIR)) $(tmux_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(tmux_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(addprefix -L,$(tmux_LIBDIR)) $(tmux_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
	      $(tmux_ACARGS_$(APP_PLATFORM))

tmux_install: DESTDIR=$(BUILD_SYSROOT)
tmux_install: | $(tmux_BUILDDIR)/Makefile
	$(tmux_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,tmux))

tmux_distclean:
	$(RMTREE) $(tmux_BUILDDIR)

tmux: | $(tmux_BUILDDIR)/Makefile
	$(tmux_MAKE) $(PARALLEL_BUILD)

tmux_%: | $(tmux_BUILDDIR)/Makefile
	$(tmux_MAKE) $(PARALLEL_BUILD) $(@:tmux_%=%)

#------------------------------------
# https://github.com/scop/bash-completion.git
#
bashcomp_DIR?=$(PKGDIR2)/bash-completion
bashcomp_BUILDDIR?=$(BUILDDIR2)/bashcomp-$(APP_BUILD)
bashcomp_MAKE=$(MAKE) -C $(bashcomp_BUILDDIR)

$(bashcomp_DIR)/configure: | $(bashcomp_DIR)/configure.ac
	cd $(bashcomp_DIR) \
	  && autoreconf -fiv

GENDIR+=$(bashcomp_BUILDDIR)

bashcomp_defconfig $(bashcomp_BUILDDIR)/Makefile: | $(bashcomp_DIR)/configure $(bashcomp_BUILDDIR)
	cd $(bashcomp_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(bashcomp_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(bashcomp_ACARGS_$(APP_PLATFORM))

bashcomp_install: DESTDIR=$(BUILD_SYSROOT)
bashcomp_install: | $(bashcomp_BUILDDIR)/Makefile
	$(bashcomp_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,bashcomp))

bashcomp: | $(bashcomp_BUILDDIR)/Makefile
	$(bashcomp_MAKE) $(PARALLEL_BUILD)

bashcomp_%: | $(bashcomp_BUILDDIR)/Makefile
	$(bashcomp_MAKE) $(PARALLEL_BUILD) $(@:bashcomp_%=%)


#------------------------------------
#
bash_DIR?=$(PKGDIR2)/bash
bash_BUILDDIR?=$(BUILDDIR2)/bash-$(APP_BUILD)
bash_MAKE=$(MAKE) -C $(bash_BUILDDIR)

# $(bash_DIR)/configure: | $(bash_DIR)/autogen.sh
# 	cd $(bash_DIR) \
# 	  && ./autogen.sh

GENDIR+=$(bash_BUILDDIR)

bash_defconfig $(bash_BUILDDIR)/Makefile: | $(bash_DIR)/configure $(bash_BUILDDIR)
	cd $(bash_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(bash_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(bash_ACARGS_$(APP_PLATFORM))

bash_install: DESTDIR=$(BUILD_SYSROOT)
bash_install: | $(bash_BUILDDIR)/Makefile
	$(bash_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,bash))

bash: | $(bash_BUILDDIR)/Makefile
	$(bash_MAKE) $(PARALLEL_BUILD)

bash_%: | $(bash_BUILDDIR)/Makefile
	$(bash_MAKE) $(PARALLEL_BUILD) $(@:bash_%=%)

#------------------------------------
# Work in progress (WIP)
#
mbedtls_DIR = $(PROJDIR)/package/mbedtls
mbedtls_MAKE = $(MAKE) DESTDIR=$(DESTDIR) CC=$(CC) \
    CFLAGS="$(PLATFORM_CFLAGS) -I$(DESTDIR)/include -fomit-frame-pointer" \
    LDFLAGS="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib" \
    -C $(mbedtls_DIR)

mbedtls_dir:
	cd $(dir $(mbedtls_DIR)) && \
	  wget https://tls.mbed.org/download/mbedtls-2.2.1-apache.tgz && \
	  tar -zxvf mbedtls-2.2.1-apache.tgz && \
	  ln -sf $(LN_VERBOSE) mbedtls-2.2.1 $(notdir $(mbedtls_DIR))

mbedtls: mbedtls_;

mbedtls%:
	if [ ! -d $(mbedtls_DIR) ]; then \
	  $(MAKE) mbedtls_dir; \
	fi
	$(mbedtls_MAKE) $(patsubst _%,%,$(@:mbedtls%=%))

#------------------------------------
# WIP
#
bzip2_DIR = $(PROJDIR)/package/bzip2
bzip2_MAKE = $(MAKE) DESTDIR=$(DESTDIR) CC=$(CC) AR=$(AR) RANLIB=$(RANLIB) \
    CFLAGS+="$(PLATFORM_CFLAGS) -I$(DESTDIR)/include -fPIC" \
    LDFLAGS+="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib" \
    PREFIX=$(DESTDIR) -C $(bzip2_DIR)

bzip2: bzip2_;

bzip2_dir:
	cd $(dir $(bzip2_DIR)) && \
	  wget "http://www.bzip.org/1.0.6/bzip2-1.0.6.tar.gz" && \
	  tar -zxvf bzip2-1.0.6.tar.gz && \
	  ln -sf $(LN_VERBOSE) bzip2-1.0.6 $(bzip2_DIR)

bzip2%:
	if [ ! -d $(bzip2_DIR) ]; then \
	  $(MAKE) bzip2_dir; \
	fi
	$(bzip2_MAKE) $(patsubst _%,%,$(@:bzip2%=%))

CLEAN += bzip2

#------------------------------------
#
libxml2_DIR?=$(PKGDIR2)/libxml2
libxml2_BUILDDIR?=$(BUILDDIR2)/libxml2-$(APP_BUILD)
libxml2_MAKE=$(MAKE) -C $(libxml2_BUILDDIR)

$(libxml2_DIR)/configure: | $(libxml2_DIR)/autogen.sh
	cd $(libxml2_DIR) \
	  && NOCONFIGURE=1 ./autogen.sh

GENDIR+=$(libxml2_BUILDDIR)

libxml2_defconfig $(libxml2_BUILDDIR)/Makefile: | $(libxml2_DIR)/configure $(libxml2_BUILDDIR)
	cd $(libxml2_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libxml2_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(libxml2_ACARGS_$(APP_PLATFORM))

libxml2_install: DESTDIR=$(BUILD_SYSROOT)
libxml2_install: | $(libxml2_BUILDDIR)/Makefile
	$(libxml2_MAKE) DESTDIR=$(DESTDIR) install
# ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,liblibxml2-8 liblibxml2-posix)
# endif
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,liblibxml2-8 liblibxml2-posix)
# endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libxml2))

libxml2_host_destpkg_install: DESTDIR=$(PROJDIR)/tool
libxml2_host_destpkg_install:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) DESTDIR=$(DESTDIR) $(@:libxml2_host_%=libxml2_%)

libxml2_host_install: DESTDIR=$(PROJDIR)/tool
libxml2_host_install:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) DESTDIR=$(DESTDIR) $(@:libxml2_host_%=libxml2_%)

libxml2_host_%: APP_PLATFORM=ub20
libxml2_host_%:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) $(@:libxml2_host_%=libxml2_%)

libxml2_host: APP_PLATFORM=ub20
libxml2_host:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) libxml2

libxml2: | $(libxml2_BUILDDIR)/Makefile
	$(libxml2_MAKE) $(PARALLEL_BUILD)

libxml2_%: | $(libxml2_BUILDDIR)/Makefile
	$(libxml2_MAKE) $(PARALLEL_BUILD) $(@:libxml2_%=%)

#------------------------------------
#
expat_DIR?=$(PKGDIR2)/libexpat/expat
expat_BUILDDIR?=$(BUILDDIR2)/expat-$(APP_PLATFORM)
expat_MAKE=$(MAKE) -C $(expat_BUILDDIR)

expat_INCDIR+=$(BUILD_INCDIR)
expat_LIBDIR+=$(BUILD_LIBDIR)

GENDIR+=$(expat_BUILDDIR)

$(expat_DIR)/configure:
	cd $(expat_DIR) \
	  && autoreconf -fiv

expat_defconfig $(expat_BUILDDIR)/Makefile: | $(expat_BUILDDIR) $(expat_DIR)/configure
	cd $(expat_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(expat_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --disable-openssl \
	      CPPFLAGS="$(addprefix -I,$(expat_INCDIR)) $(expat_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(expat_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(addprefix -L,$(expat_LIBDIR)) $(expat_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
	      $(expat_ACARGS_$(APP_PLATFORM))

expat_install: DESTDIR=$(BUILD_SYSROOT)
expat_install: | $(expat_BUILDDIR)/Makefile
	$(expat_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    libexpat)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    expat)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,expat))

expat: | $(expat_BUILDDIR)/Makefile
	$(expat_MAKE) $(PARALLEL_BUILD)

expat_%: | $(expat_BUILDDIR)/Makefile
	$(expat_MAKE) $(PARALLEL_BUILD) $(@:expat_%=%)

#------------------------------------
#
# Runtime IPKs use the existing destpkg archives; libc is supplied by the base image.
IPK_DIR?=$(BUILDDIR)/ipk-$(APP_PLATFORM)
IPK_ARCH?=$(APP_PLATFORM)
IPK_RELEASE?=1
.PHONY: expat_ipk dbus_ipk ipk
expat_ipk: | $(expat_BUILDDIR)-destpkg.tar.xz
	python3 $(PROJDIR)/builder/build-ipk.py expat $(expat_BUILDDIR)-destpkg.tar.xz $(IPK_DIR) --architecture $(IPK_ARCH) --release $(IPK_RELEASE)
dbus_ipk: expat_ipk
	$(MAKE) $(dbus_BUILDDIR)-destpkg.tar.xz
	python3 $(PROJDIR)/builder/build-ipk.py dbus $(dbus_BUILDDIR)-destpkg.tar.xz $(IPK_DIR) --architecture $(IPK_ARCH) --release $(IPK_RELEASE)
ipk: dbus_ipk

#------------------------------------
#
libarchive_DIR?=$(PKGDIR2)/libarchive
libarchive_BUILDDIR?=$(BUILDDIR2)/libarchive-$(APP_PLATFORM)

GENDIR+=$(libarchive_BUILDDIR)

libarchive_CROSSFILE_aarch64=$(BUILDDIR)/cross-aarch64.cmake
libarchive_CROSSFILE_arm=$(BUILDDIR)/cross-arm.cmake
libarchive_CROSSFILE?=$(or $(libarchive_CROSSFILE_$(APP_PLATFORM)),$(libarchive_CROSSFILE_$(APP_BUILD)))

libarchive_defconfig $(libarchive_BUILDDIR)/Makefile: | $(libarchive_BUILDDIR) $(libarchive_CROSSFILE)
	cmake -S $(libarchive_DIR) -B $(libarchive_BUILDDIR) \
	    $(opkg_CROSSFILE:%=-DCMAKE_TOOLCHAIN_FILE=%) \
	    -DCMAKE_PREFIX_PATH=$(BUILD_SYSROOT) \
	    -DENABLE_TEST=OFF -DENABLE_TAR=OFF -DENABLE_CPIO=OFF -DENABLE_CAT=OFF \
	    -DENABLE_UNZIP=OFF -DENABLE_SHARED=OFF -DENABLE_INSTALL=ON \
	    -DENABLE_ZLIB=ON -DENABLE_BZip2=OFF -DENABLE_LZMA=OFF \
	    -DENABLE_LZ4=OFF -DENABLE_ZSTD=OFF -DENABLE_OPENSSL=OFF \
	    -DENABLE_LIBB2=OFF -DENABLE_LIBXML2=OFF -DENABLE_EXPAT=OFF \
	    -DENABLE_PCREPOSIX=OFF -DENABLE_ACL=OFF -DENABLE_XATTR=OFF \
	    -DCMAKE_INSTALL_PREFIX=/ \
	    -DCMAKE_INSTALL_LIBDIR:PATH=/lib

libarchive_install: DESTDIR=$(BUILD_SYSROOT)
libarchive_install: libarchive
	DESTDIR=$(DESTDIR) cmake --install $(libarchive_BUILDDIR)

$(eval $(call DEF_DESTDEP,libarchive))

libarchive: | $(libarchive_BUILDDIR)/Makefile
	cmake --build $(libarchive_BUILDDIR) -- $(PARALLEL_BUILD)

libarchive_%: | $(libarchive_BUILDDIR)/Makefile
	cmake --build $(libarchive_BUILDDIR) -- $(PARALLEL_BUILD) $*

#------------------------------------
#
libsolv_DEP+=zlib
libsolv_DIR?=$(PKGDIR2)/libsolv
libsolv_BUILDDIR?=$(BUILDDIR2)/libsolv-$(APP_PLATFORM)

GENDIR+=$(libsolv_BUILDDIR)

libsolv_CROSSFILE_aarch64=$(BUILDDIR)/cross-aarch64.cmake
libsolv_CROSSFILE_arm=$(BUILDDIR)/cross-arm.cmake
libsolv_CROSSFILE?=$(or $(libsolv_CROSSFILE_$(APP_PLATFORM)),$(libsolv_CROSSFILE_$(APP_BUILD)))

# libsolv_lah:
# 	cmake -S $(libsolv_DIR) -B $(libsolv_BUILDDIR) -LAH \
# 	    $(libsolv_CROSSFILE:%=-DCMAKE_TOOLCHAIN_FILE=%) \
# 	    -DCMAKE_PREFIX_PATH=$(BUILD_SYSROOT)

libsolv_defconfig $(libsolv_BUILDDIR)/Makefile: | $(libsolv_BUILDDIR) $(libsolv_CROSSFILE)
	cmake -S $(libsolv_DIR) -B $(libsolv_BUILDDIR) \
	    $(libsolv_CROSSFILE:%=-DCMAKE_TOOLCHAIN_FILE=%) \
	    -DCMAKE_PREFIX_PATH=$(BUILD_SYSROOT) \
	    -DZLIB_INCLUDE_DIR:PATH=$(BUILD_SYSROOT)/include \
	    -DZLIB_LIBRARY:FILEPATH=$(BUILD_SYSROOT)/lib/libz.so \
	    -DCMAKE_INSTALL_PREFIX=/ \
	    -DCMAKE_INSTALL_INCLUDEDIR=/include -DCMAKE_INSTALL_LIBDIR:PATH=/lib \
	    -DCMAKE_INSTALL_BINDIR=/bin -DCMAKE_INSTALL_DATAROOTDIR=/share \
	    -DCMAKE_INSTALL_MANDIR=/share/man

libsolv_install: DESTDIR=$(BUILD_SYSROOT)
libsolv_install: libsolv
	DESTDIR=$(DESTDIR) cmake --install $(libsolv_BUILDDIR)

$(eval $(call DEF_DESTDEP,libsolv))

libsolv: | $(libsolv_BUILDDIR)/Makefile
	cmake --build $(libsolv_BUILDDIR) -- $(PARALLEL_BUILD)

libsolv_%: | $(libsolv_BUILDDIR)/Makefile
	cmake --build $(libsolv_BUILDDIR) -- $(PARALLEL_BUILD) $*

#------------------------------------
#
opkg_DEP+=libarchive libsolv
opkg_DIR?=$(PKGDIR2)/opkg
opkg_BUILDDIR?=$(BUILDDIR2)/opkg-$(APP_PLATFORM)

opkg_SYSPROCESSOR_bp=aarch64
opkg_SYSPROCESSOR_qemuarm64=aarch64

GENDIR+=$(opkg_BUILDDIR)

opkg_CROSSFILE_aarch64=$(BUILDDIR)/cross-aarch64.cmake
opkg_CROSSFILE_arm=$(BUILDDIR)/cross-arm.cmake
opkg_CROSSFILE?=$(or $(opkg_CROSSFILE_$(APP_PLATFORM)),$(opkg_CROSSFILE_$(APP_BUILD)))

opkg_lah:
	cmake -S $(opkg_DIR) -B $(opkg_BUILDDIR) -LAH \
	    -DCMAKE_PREFIX_PATH=$(BUILD_SYSROOT) \
	    -DWITH_CURL=OFF -DWITH_GPGME=OFF -DWITH_XZ=OFF

opkg_defconfig $(opkg_BUILDDIR)/Makefile: | $(opkg_BUILDDIR) $(opkg_CROSSFILE_$(APP_BUILD))
	$(BUILD_PKGCFG_ENV) cmake -S $(opkg_DIR) -B $(opkg_BUILDDIR) \
	    $(opkg_CROSSFILE_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE=%) \
	    -DCMAKE_PREFIX_PATH=$(BUILD_SYSROOT) \
		$(opkg_SYSPROCESSOR_bp:%=-DCMAKE_SYSTEM_PROCESSOR=%) \
	    -DCMAKE_INSTALL_PREFIX=/ -DCMAKE_INSTALL_LIBDIR:PATH=/lib \
	    -DWITH_CURL=OFF -DWITH_GPGME=OFF -DWITH_XZ=OFF \
	    -DSTATIC_LIBOPKG=ON

opkg: | $(opkg_BUILDDIR)/Makefile
	cmake --build $(opkg_BUILDDIR) -- $(PARALLEL_BUILD)
opkg_install: DESTDIR=$(BUILD_SYSROOT)
opkg_install: opkg
	DESTDIR=$(DESTDIR) cmake --install $(opkg_BUILDDIR)
	mkdir -p $(DESTDIR)/etc/opkg $(DESTDIR)/var/lib/opkg
	printf 'arch all 1\narch $(IPK_ARCH) 10\n' > $(DESTDIR)/etc/opkg/arch.conf
	printf 'option intercepts_dir /usr/share/opkg/intercept\n' > $(DESTDIR)/etc/opkg/local.conf
$(eval $(call DEF_DESTDEP,opkg))

#------------------------------------
#
dbus_DEP+=expat
dbus_DIR=$(PKGDIR2)/dbus
dbus_BUILDDIR=$(BUILDDIR2)/dbus-$(APP_PLATFORM)
dbus_MESON=. $(PYVENVDIR)/bin/activate && $(1) meson
dbus_NINJA=. $(PYVENVDIR)/bin/activate && $(1) ninja

dbus_INCDIR=$(BUILD_INCDIR)
dbus_LIBDIR=$(BUILD_LIBDIR)

dbus_CROSSFILE-bp=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
dbus_CROSSFILE-qemuarm64=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
dbus_CROSSFILE-air192=$(BUILDDIR)/meson-arm-$(APP_PLATFORM).ini

GENDIR+=$(BUILDDIR) $(dbus_BUILDDIR)

ifneq ($(dbus_CROSSFILE-$(APP_PLATFORM)),)
dbus_cross_file: $(dbus_CROSSFILE-$(APP_PLATFORM))
endif

dbus_defconfig $(dbus_BUILDDIR)/build.ninja: | $(dbus_BUILDDIR) $(PYVENVDIR) $(dbus_CROSSFILE-$(APP_PLATFORM))
	$(call dbus_MESON,$(BUILD_PKGCFG_ENV)) setup \
	    $(dbus_CROSSFILE-$(APP_PLATFORM):%=--cross-file %) \
	    --prefix=/ \
	    --libdir=lib \
		-Dc_args="$(dbus_INCDIR:%=-I%)" \
		-Dcpp_args="$(dbus_INCDIR:%=-I%)" \
		-Dc_link_args="$(dbus_LIBDIR:%=-L%) $(dbus_LIBDIR:%=-Wl,-rpath-link=%)" \
		-Dcpp_link_args="$(dbus_LIBDIR:%=-L%) $(dbus_LIBDIR:%=-Wl,-rpath-link=%)" \
	    $(dbus_BUILDDIR) $(dbus_DIR)

dbus_install: DESTDIR=$(BUILD_SYSROOT)
dbus_install: | $(dbus_BUILDDIR)/build.ninja
	$(call dbus_MESON) compile $(MESON_VERBOSE) -C $(dbus_BUILDDIR)
	$(call dbus_MESON) install --destdir=$(DESTDIR) -C $(dbus_BUILDDIR)

$(eval $(call DEF_DESTDEP,dbus))

dbus: | $(dbus_BUILDDIR)/build.ninja
	$(dbus_MESON) compile $(MESON_VERBOSE) -C $(dbus_BUILDDIR)

#------------------------------------
# openssl-3.3
#
openssl_DEP=zlib
openssl_DIR=$(PKGDIR2)/openssl
openssl_BUILDDIR?=$(BUILDDIR2)/openssl-$(APP_BUILD)
openssl_MAKE=$(MAKE) DESTDIR=$(DESTDIR) -C $(openssl_BUILDDIR)

openssl_ACARGS_ub20+=linux-x86_64
openssl_ACARGS_bp+=linux-aarch64
openssl_ACARGS_qemuarm64+=linux-aarch64
openssl_ACARGS_iq9+=linux-aarch64

GENDIR+=$(openssl_BUILDDIR)

# enable-engine enable-afalgeng
openssl_defconfig $(openssl_BUILDDIR)/configdata.pm: | $(openssl_BUILDDIR)
	cd $(openssl_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(openssl_DIR)/Configure --cross-compile-prefix=$(CROSS_COMPILE) \
	      --prefix=/ --openssldir=/lib/ssl no-tests \
	      $(openssl_ACARGS_$(APP_PLATFORM)) \
	      -L$(BUILD_SYSROOT)/lib -I$(BUILD_SYSROOT)/include

openssl_install: DESTDIR=$(BUILD_SYSROOT)
openssl_install: | $(openssl_BUILDDIR)/configdata.pm
	$(openssl_MAKE) install_sw install_ssldirs
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libcrypto libssl openssl)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libcrypto libssl openssl)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,openssl))

openssl: $(openssl_BUILDDIR)/configdata.pm
	$(openssl_MAKE) $(PARALLEL_BUILD)

openssl_%: $(openssl_BUILDDIR)/configdata.pm
	$(openssl_MAKE) $(PARALLEL_BUILD) $(@:openssl_%=%)

#------------------------------------
# WIP
# dependent: libffi
#
p11-kit_DIR = $(PROJDIR)/package/p11-kit
p11-kit_MAKE = $(MAKE) DESTDIR=$(DESTDIR) -C $(p11-kit_DIR)
p11-kit_CFGPARAM = --prefix= --host=`$(CC) -dumpmachine` \
    LIBFFI_CFLAGS="-I$(dir $(wildcard $(DESTDIR)/lib/libffi-*/include/ffi.h))" \
    LIBFFI_LIBS="-L$(DESTDIR)/lib -lffi" \
    CPPFLAGS="$(PLATFORM_CFLAGS) -I$(DESTDIR)/include" \
    LDFLAGS="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib"

p11-kit: p11-kit_;

p11-kit_dir:
	git clone git://anongit.freedesktop.org/p11-glue/p11-kit $(p11-kit_DIR)

p11-kit_clean p11-kit_distclean:
	if [ -f $(p11-kit_DIR)/Makefile ]; then \
	  $(p11-kit_MAKE) $(patsubst _%,%,$(@:p11-kit%=%)); \
	fi

p11-kit_makefile:
	if [ ! -e $(p11-kit_DIR)/configure ]; then \
	  cd $(p11-kit_DIR) && ./autogen.sh; \
	fi
	cd $(p11-kit_DIR) && $(p11-kit_CFGENV) ./configure $(p11-kit_CFGPARAM)

p11-kit%:
	if [ ! -d $(p11-kit_DIR) ]; then \
	  $(MAKE) p11-kit_dir; \
	fi
	if [ ! -e $(p11-kit_DIR)/Makefile ]; then \
	  $(MAKE) p11-kit_makefile; \
	fi
	$(p11-kit_MAKE) $(patsubst _%,%,$(@:p11-kit%=%))

CLEAN += p11-kit

#------------------------------------
# https://github.com/thom311/libnl.git
#
libnl_DIR?=$(PKGDIR2)/libnl
libnl_BUILDDIR?=$(BUILDDIR2)/libnl-$(APP_BUILD)
libnl_MAKE=$(MAKE) -C $(libnl_BUILDDIR) 

GENDIR+=$(libnl_BUILDDIR)

$(libnl_DIR)/configure: $(wildcard $(libnl_DIR)/autogen.sh)
	cd $(libnl_DIR) \
	  && ./autogen.sh \

libnl_defconfig $(libnl_BUILDDIR)/Makefile: | $(libnl_DIR)/configure $(libnl_BUILDDIR)
	cd $(libnl_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(libnl_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --disable-openssl \
		  --disable-mbedtls --with-pic \
	      CPPFLAGS="$(libnl_CPPFLAGS) $(libnl_CPPFLAGS_$(APP_PLATFORM))" \
	      $(libnl_ACARGS_$(APP_PLATFORM))

libnl_install: DESTDIR=$(BUILD_SYSROOT)
libnl_install: | $(libnl_BUILDDIR)/Makefile
	$(libnl_MAKE) DESTDIR=$(DESTDIR) $(@:libnl_%=%)
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, libnl-3* libnl-cli-3* libnl-genl-3* libnl-nf-3* libnl-route-3*)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib/libnl/cli/cls, basic cgroup)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib/libnl/cli/qdisc, bfifo blackhole fq_codel htb ingress pfifo plug )
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, libnl-3* libnl-cli-3* libnl-genl-3* libnl-nf-3* libnl-route-3*)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libnl))

libnl: | $(libnl_BUILDDIR)/Makefile
	$(libnl_MAKE) $(PARALLEL_BUILD)

libnl_%: | $(libnl_BUILDDIR)/Makefile
	$(libnl_MAKE) $(PARALLEL_BUILD) $(@:libnl_%=%)

#------------------------------------
#
x264_DIR?=$(PKGDIR2)/x264
x264_BUILDDIR?=$(BUILDDIR2)/x264-$(APP_BUILD)
x264_MAKE=$(MAKE) -C $(x264_BUILDDIR)
# x264_AC_EXTRACFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)
# x264_AC_EXTRALDFLAGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)
x264_ACARGS_iq9+=--sysroot=$(TOOLCHAIN_SYSROOT)
GENDIR+=$(x264_BUILDDIR)

x264_defconfig $(x264_BUILDDIR)/Makefile: | $(x264_BUILDDIR)
	cd $(x264_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(x264_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --disable-asm \
		  --extra-cflags=$(x264_AC_EXTRACFLAGS_$(APP_PLATFORM)) \
		  --extra-ldflags=$(x264_AC_EXTRALDFLAGS_$(APP_PLATFORM)) \
		  --cross-prefix=`$(CC) -dumpmachine`- \
		  --enable-shared --enable-static \
	      $(x264_ACARGS_$(APP_PLATFORM))

x264_install: DESTDIR=$(BUILD_SYSROOT)
x264_install: | $(x264_BUILDDIR)/Makefile
	$(x264_MAKE) DESTDIR=$(DESTDIR) $(@:x264_%=%)
# ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, x264-3* x264-cli-3* x264-genl-3* x264-nf-3* x264-route-3*)
# 	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib/x264/cli/cls, basic cgroup)
# 	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib/x264/cli/qdisc, bfifo blackhole fq_codel htb ingress pfifo plug )
# endif
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, x264-3* x264-cli-3* x264-genl-3* x264-nf-3* x264-route-3*)
# endif
# 	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,x264))

x264: | $(x264_BUILDDIR)/Makefile
	$(x264_MAKE) $(PARALLEL_BUILD)

x264_%: | $(x264_BUILDDIR)/Makefile
	$(x264_MAKE) $(PARALLEL_BUILD) $(@:x264_%=%)


#------------------------------------
# dependent: openssl
#
live555_DEP+=openssl
live555_DIR=$(PKGDIR2)/live555
live555_BUILDDIR?=$(BUILDDIR2)/live555-$(APP_BUILD)

live555_INCDIR+=$(BUILD_INCDIR)
live555_LIBDIR+=$(BUILD_LIBDIR)

live555_MAKE=$(MAKE) C_COMPILER=$(CC) CPLUSPLUS_COMPILER=$(C++) LINK="$(C++) -o " \
    LIBRARY_LINK="$(AR) rcs " \
	CPPFLAGS="$(live555_INCDIR:%=-I%)" \
	LDFLAGS="$(live555_LIBDIR:%=-L%)" \
	-C $(live555_BUILDDIR)

GENDIR+=$(live555_BUILDDIR)

live555_defconfig $(live555_BUILDDIR)/Makefile: $(PROJDIR)/builder/live555.config | $(live555_BUILDDIR)
	cp -a $(live555_DIR)/* $(live555_BUILDDIR)/
	cp -a $(PROJDIR)/builder/live555.config $(live555_BUILDDIR)/config.algae
	cd $(live555_BUILDDIR) && ./genMakefiles algae

live555_install: DESTDIR=$(BUILD_SYSROOT)
live555_install: live555
	$(live555_MAKE) DESTDIR=$(DESTDIR) PREFIX= install

$(eval $(call DEF_DESTDEP,live555))

live555_clean:
ifneq ($(wildcard $(live555_BUILDDIR)/Makefile),)
	$(live555_MAKE) clean
endif

live555_distclean:
	$(RMTREE) $(live555_BUILDDIR)

live555_host:
	$(MAKE) APP_PLATFORM=ub20 live555

live555_host_%:
	$(MAKE) APP_PLATFORM=ub20 live555_$*

live555_%: | $(live555_BUILDDIR)/Makefile
	$(live555_MAKE) $(PARALLEL_BUILD) $(@:live555_%=%)

live555: | $(live555_BUILDDIR)/Makefile
	$(live555_MAKE) $(PARALLEL_BUILD)

#------------------------------------
#
onvifsrvd_DIR=$(PKGDIR)/onvif_srvd
onvifsrvd_BUILDDIR=$(BUILDDIR)/onvif_srvd-$(APP_BUILD)
onvifsrvd_MAKE=$(MAKE) -C $(onvifsrvd_BUILDDIR)

GENDIR+=$(onvifsrvd_BUILDDIR)

onvifsrvd_defconfig $(onvifsrvd_BUILDDIR)/Makefile: | $(onvifsrvd_BUILDDIR)
	cd $(onvifsrvd_BUILDDIR) \
	  && cmake -DCMAKE_INSTALL_PREFIX=/ \
	      $(onvifsrvd_DIR)

onvifsrvd_host:
	$(MAKE) APP_PLATFORM=ub20 onvifsrvd

onvifsrvd_host_%:
	$(MAKE) APP_PLATFORM=ub20 onvifsrvd_%*

onvifsrvd_install: DESTDIR=$(BUILD_SYSROOT)
onvifsrvd_install: onvifsrvd
	[ -d "$(DESTDIR)/bin" ] || $(MKDIR) $(DESTDIR)/bin
	cp $(CP_VERBOSE) $(onvifsrvd_BUILDDIR)/onvif_srvd $(DESTDIR)/bin/

onvifsrvd: | $(onvifsrvd_BUILDDIR)/Makefile
	$(onvifsrvd_MAKE) $(PARALLEL_BUILD)

#------------------------------------
#
wl18xx_DIR=$(PKGDIR2)/wl18xx-ti-utils
wl18xx_BUILDDIR=$(BUILDDIR2)/wl18xx-ti-utils-$(APP_BUILD)
wl18xx_DEP+=libnl
wl18xx_CFLAGS+=-DCONFIG_LIBNL32 -I$(BUILD_SYSROOT)/include/libnl3 -Wall
wl18xx_LDFLAGS+=-L$(BUILD_SYSROOT)/lib64 -L$(BUILD_SYSROOT)/lib
wl18xx_LIBS+=-lm -lnl-3 -lnl-genl-3 #-lrt -lgcc_s
wl18xx_fw_DIR=$(PKGDIR2)/wl18xx_fw

wl18xx_MAKE_ARGS+=CFLAGS="$(wl18xx_CFLAGS)" LDFLAGS="$(wl18xx_LDFLAGS)" \
	LIBS="$(wl18xx_LIBS)"

wl18xx_MAKE=$(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) $(wl18xx_MAKE_ARGS) \
    -C $(wl18xx_BUILDDIR)

wl18xx_wlconf_MAKE=$(MAKE) CC=$(CC) $(wl18xx_MAKE_ARGS) \
    -C $(wl18xx_BUILDDIR)/wlconf

wl18xx_defconfig $(wl18xx_BUILDDIR)/Makefile:
	git clone --depth=1 $(wl18xx_DIR) $(wl18xx_BUILDDIR)
	cd $(wl18xx_BUILDDIR) \
	  && for i in $$($(call CMD_SORT_WS_SEP,$(wildcard $(PROJDIR)/wl18xx-*.patch))); do \
	      patch -p1 $(PATCH_VERBOSE) <$${i}; \
	  done

wl18xx_install: DESTDIR=$(BUILD_SYSROOT)
wl18xx_install: wl18xx
	$(MKDIR) $(DESTDIR)/root/wl18xx/wlconf/official_inis \
	    $(DESTDIR)/lib/firmware/ti-connectivity
	rsync -a $(RSYNC_VERBOSE) \
	    $(wl18xx_BUILDDIR)/calibrator \
	    $(wl18xx_BUILDDIR)/uim \
	    $(DESTDIR)/root/wl18xx/
	rsync -a $(RSYNC_VERBOSE) \
	    $(wl18xx_BUILDDIR)/wlconf/wlconf \
	    $(wl18xx_BUILDDIR)/wlconf/dictionary.txt \
	    $(wl18xx_BUILDDIR)/wlconf/struct.bin \
	    $(wl18xx_BUILDDIR)/wlconf/default.conf \
	    $(wl18xx_BUILDDIR)/wlconf/wl18xx-conf-default.bin \
	    $(wl18xx_BUILDDIR)/wlconf/example.conf \
	    $(wl18xx_BUILDDIR)/wlconf/example.ini \
	    $(wl18xx_BUILDDIR)/wlconf/configure-device.sh \
	    $(DESTDIR)/root/wl18xx/wlconf/
	rsync -a $(RSYNC_VERBOSE) \
	    $(wl18xx_BUILDDIR)/wlconf/official_inis/* \
	    $(DESTDIR)/root/wl18xx/wlconf/official_inis/
	rsync -a $(RSYNC_VERBOSE) \
	    $(wl18xx_BUILDDIR)/wlconf/wl18xx-conf-default.bin \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl18xx-conf.bin
	rsync -a $(RSYNC_VERBOSE) \
	    $(ti-linux-fw_DIR)/ti-connectivity/wl18xx-fw.bin \
	    $(ti-linux-fw_DIR)/ti-connectivity/wl18xx-fw-2.bin \
	    $(ti-linux-fw_DIR)/ti-connectivity/wl18xx-fw-3.bin \
	    $(DESTDIR)/lib/firmware/ti-connectivity/
	rsync -a $(RSYNC_VERBOSE) \
	    $(ti-linux-fw_DIR)/ti-connectivity/wl18xx-fw-4.bin \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl18xx-fw-4.bin-ti-linux-fw
	rsync -a $(RSYNC_VERBOSE) \
	    $(wl18xx_fw_DIR)/wl18xx-fw-4.bin \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl18xx-fw-4.bin-wl18xx_fw
	ln -sf $(LN_VERBOSE) wl18xx-fw-4.bin-wl18xx_fw \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl18xx-fw-4.bin
	rsync -a $(RSYNC_VERBOSE) \
	    $(ti-linux-fw_DIR)/ti-connectivity/wl127x-nvs.bin \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl127x-nvs.bin-ti-linux-fw
	ln -sf $(LN_VERBOSE) wl127x-nvs.bin-ti-linux-fw \
	    $(DESTDIR)/lib/firmware/ti-connectivity/wl1271-nvs.bin

$(eval $(call DEF_DESTDEP,wl18xx))

wl18xx: | $(wl18xx_BUILDDIR)/Makefile
	$(wl18xx_MAKE) all uim
	$(wl18xx_wlconf_MAKE) -j1

#------------------------------------
# WIP
#
iperf_DIR = $(PROJDIR)/package/iperf
iperf_MAKE = $(MAKE) DESTDIR=$(DESTDIR) -C $(iperf_DIR)
iperf_CFGPARAM = --prefix= --host=`$(CC) -dumpmachine` \
    CPPFLAGS="$(PLATFORM_CFLAGS) -I$(DESTDIR)/include" \
    LDFLAGS="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib"

iperf: iperf_;

iperf_dir:
	cd $(dir $(iperf_DIR)) && \
	  wget https://iperf.fr/download/source/iperf-3.1.2-source.tar.gz && \
	  tar -zxvf iperf-3.1.2-source.tar.gz && \
	  ln -sf $(LN_VERBOSE) iperf-3.1.2 $(iperf_DIR)

iperf_clean iperf_distclean:
	if [ -f $(iperf_DIR)/Makefile ]; then \
	  $(iperf_MAKE) $(patsubst _%,%,$(@:iperf%=%)); \
	fi

iperf_makefile:
	cd $(iperf_DIR) && $(iperf_CFGENV) ./configure $(iperf_CFGPARAM)

iperf%:
	if [ ! -d $(iperf_DIR) ]; then \
	  $(MAKE) iperf_dir; \
	fi
	if [ ! -e $(iperf_DIR)/Makefile ]; then \
	  $(MAKE) iperf_makefile; \
	fi
	$(iperf_MAKE) $(patsubst _%,%,$(@:iperf%=%))

CLEAN += iperf

#------------------------------------
# WIP
#
rfkill_BUILDDIR=$(BUILDDIR)/rfkill
rfkill_MAKE=$(MAKE) PREFIX=/ DESTDIR=$(DESTDIR) CC=$(CC) \
    -C $(rfkill_BUILDDIR)

rfkill_download:
	$(MKDIR) $(PKGDIR)
	cd $(PKGDIR) && \
	  wget -N https://www.kernel.org/pub/software/network/rfkill/rfkill-0.5.tar.xz

rfkill_dir:
	$(MKDIR) $(dir $(rfkill_BUILDDIR))
	cd $(dir $(rfkill_BUILDDIR)) && \
	  tar -Jxvf $(PKGDIR)/rfkill-0.5.tar.xz && \
	  mv rfkill-0.5 $(rfkill_BUILDDIR)

rfkill_distclean:
	$(RM) $(rfkill_BUILDDIR)

rfkill: rfkill_;
rfkill%:
	if [ ! -e $(PKGDIR)/rfkill-0.5.tar.xz ]; then \
	  $(MAKE) rfkill_download; \
	fi
	if [ ! -d $(rfkill_BUILDDIR) ]; then \
	  $(MAKE) rfkill_dir; \
	fi
	$(rfkill_MAKE) $(patsubst _%,%,$(@:rfkill%=%))

CLEAN+=rfkill

#------------------------------------
# WIP
#
wt_BUILDDIR=$(BUILDDIR)/wireless-tools
wt_MAKE=$(MAKE) PREFIX=$(DESTDIR) LDCONFIG=true CC=$(CC) AR=$(AR) RANLIB=$(RANLIB) \
    -C $(wt_BUILDDIR)

wt_download:
	$(MKDIR) $(PKGDIR)
	cd $(PKGDIR) && \
	  wget -N https://hewlettpackard.github.io/wireless-tools/wireless_tools.29.tar.gz

wt_dir:
	$(MKDIR) $(dir $(wt_BUILDDIR))
	cd $(dir $(wt_BUILDDIR)) && \
	  tar -zxvf $(PKGDIR)/wireless_tools.29.tar.gz && \
	  mv wireless_tools.29 $(wt_BUILDDIR)

wt_distclean:
	$(RM) $(wt_BUILDDIR)

wt: wt_;
wt%:
	if [ ! -e $(PKGDIR)/wireless_tools.29.tar.gz ]; then \
	  $(MAKE) wt_download; \
	fi
	if [ ! -d $(wt_BUILDDIR) ]; then \
	  $(MAKE) wt_dir; \
	fi
	$(wt_MAKE) $(patsubst _%,%,$(@:wt%=%))

CLEAN+=wt

#------------------------------------
#
trivy_DIR=$(PKGDIR2)/trivy
trivy_BUILDDIR=$(BUILDDIR2)/trivy-$(APP_PLATFORM)

trivy_GOENV+=CGO_ENABLED=0 GOOS=linux
trivy_GOENV_bp+=GOARCH=arm64
trivy_GOENV_qemuarm64+=GOARCH=arm64

GENDIR+=$(trivy_BUILDDIR)

trivy_install: DESTDIR=$(PROJDIR)/tool
trivy_install: trivy
	install -Dm755 $(trivy_BUILDDIR)/trivy \
	    $(DESTDIR)/bin/trivy

$(eval $(call DEF_DESTDEP,trivy))

trivy: | $(trivy_BUILDDIR)
	cd $(trivy_DIR) \
	  && $(trivy_GOENV) $(trivy_GOENV_$(APP_PLATFORM)) \
	    go build -trimpath -ldflags="-s -w" \
	        -o $(trivy_BUILDDIR)/trivy \
			./cmd/trivy

trivy_host_install: DESTDIR=$(PROJDIR)/tool
trivy_host_install:
	$(MAKE) APP_PLATFORM=ub20 trivy_install

trivy_host:
	$(MAKE) APP_PLATFORM=ub20 $(@:trivy_host%=trivy%)

TRIVY_HOST_BIN=$(PROJDIR)/tool/bin/trivy
$(TRIVY_HOST_BIN): trivy_host_install

#------------------------------------
#
beszel_DIR=$(PKGDIR2)/beszel
beszel_BUILDDIR=$(BUILDDIR2)/beszel-$(APP_PLATFORM)

beszel_GOENV+=CGO_ENABLED=0 GOOS=linux
beszel_GOENV_bp+=GOARCH=arm64
beszel_GOENV_qemuarm64+=GOARCH=arm64

GENDIR+=$(beszel_BUILDDIR)

beszel_install: DESTDIR=$(BUILD_SYSROOT)
beszel_install: beszel
	install -Dm755 $(beszel_BUILDDIR)/beszel-agent \
	    $(DESTDIR)/bin/beszel-agent

$(eval $(call DEF_DESTDEP,beszel))

beszel: | $(beszel_BUILDDIR)
	cd $(beszel_DIR) \
	  && $(beszel_GOENV) $(beszel_GOENV_$(APP_PLATFORM)) \
	    go build -trimpath -ldflags="-s -w" \
	        -o $(beszel_BUILDDIR)/beszel-agent \
	        ./internal/cmd/agent

#------------------------------------
#
iw_DEP=libnl
iw_DIR=$(PKGDIR2)/iw
iw_BUILDDIR?=$(BUILDDIR2)/iw-$(APP_BUILD)
iw_INCDIR=$(BUILD_SYSROOT)/include $(BUILD_SYSROOT)/include/libnl3
iw_LIBDIR=$(BUILD_SYSROOT)/lib
iw_MAKE=$(BUILD_PKGCFG_ENV) DESTDIR=$(DESTDIR) PREFIX=/ CC=$(CC) \
    CFLAGS="$(addprefix -I,$(iw_INCDIR)) -DCONFIG_LIBNL30" \
    LDFLAGS="$(addprefix -L,$(iw_LIBDIR)) -lm -pthread -lnl-3 -lnl-genl-3" \
	NO_PKG_CONFIG=1 \
	$(MAKE) -C $(iw_BUILDDIR)

GENDIR+=$(iw_BUILDDIR)

iw_defconfig $(iw_BUILDDIR)/Makefile: | $(iw_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) $(iw_DIR)/* $(iw_BUILDDIR)/

iw_install: DESTDIR=$(BUILD_SYSROOT)
iw_install: | $(iw_BUILDDIR)/Makefile
	$(iw_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,iw))

iw: | $(iw_BUILDDIR)/Makefile
	$(iw_MAKE) $(PARALLEL_BUILD)

iw_%: | $(iw_BUILDDIR)/Makefile
	$(iw_MAKE) $(PARALLEL_BUILD) $(@:iw_%=%)

#------------------------------------
# WIP
# dependent: openssl
#
curl_DIR = $(PROJDIR)/package/curl
curl_MAKE = $(MAKE) DESTDIR=$(DESTDIR) -C $(curl_DIR)
curl_CFGPARAM = --prefix= --host=`$(CC) -dumpmachine` --with-ssl \
    CFLAGS="$(PLATFORM_CFLAGS)" CPPFLAGS="-I$(DESTDIR)/include" \
    LDFLAGS="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib" \
    LIBS="-lcrypto -lssl"

curl: curl_;

curl_dir:
	cd $(dir $(curl_DIR)) && \
	  wget https://curl.haxx.se/download/curl-7.49.0.tar.bz2 && \
	  tar -jxvf curl-7.49.0.tar.bz2 && \
	  ln -sf $(LN_VERBOSE) curl-7.49.0 $(curl_DIR) && \
	  $(RM) $(curl_DIR)/Makefile

curl_clean curl_distclean:
	if [ -e $(curl_DIR)/Makefile ]; then \
	  $(curl_MAKE) $(patsubst _%,%,$(@:curl%=%)); \
	fi

curl_makefile:
	cd $(curl_DIR) && $(curl_CFGENV) ./configure $(curl_CFGPARAM)

curl%:
	if [ ! -d $(curl_DIR) ]; then \
	  $(MAKE) curl_dir; \
	fi
	if [ ! -e $(curl_DIR)/Makefile ]; then \
	  $(MAKE) curl_makefile; \
	fi
	$(curl_MAKE) $(patsubst _%,%,$(@:curl%=%))

CLEAN += curl


#------------------------------------
# dependent: zlib, openssl
#
openssh_DEP=zlib openssl
openssh_DIR=$(PKGDIR2)/openssh
openssh_BUILDDIR=$(BUILDDIR2)/openssh-$(APP_PLATFORM)
openssh_MAKE=$(MAKE) DESTDIR=$(DESTDIR) -C $(openssh_BUILDDIR)

openssh_INCDIR+=$(BUILD_SYSROOT)/include
openssh_LIBDIR+=$(BUILD_SYSROOT)/lib $(BUILD_SYSROOT)/lib64
openssh_LIBS+=
openssh_ACARGS_$(APP_PLATFORM)+=--disable-strip --disable-etc-default-login

GENDIR+=$(openssh_BUILDDIR)

$(openssh_DIR)/configure: | $(openssh_DIR)/configure.ac
	cd $(dir $@) \
	  && autoreconf -fiv

openssh_defconfig $(openssh_BUILDDIR)/Makefile: | $(openssh_DIR)/configure $(openssh_BUILDDIR)
	cd $(openssh_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(openssh_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= --disable-etc-default-login \
	      CPPFLAGS="$(openssh_INCDIR:%=-I%)" \
	      LDFLAGS="$(openssh_LIBDIR:%=-L%)" \
		  LIBS="$(openssh_LIBS:%=-l%)" \
	      $(openssh_ACARGS) $(openssh_ACARGS_$(APP_PLATFORM))

openssh_install: DESTDIR=$(BUILD_SYSROOT)
openssh_install:  | $(openssh_BUILDDIR)/Makefile
	$(openssh_MAKE) DESTDIR=$(DESTDIR) install-nokeys
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
# 	    blkid com_err e2p ext2fs ss uuid)
# endif
# 	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,openssh))

openssh: | $(openssh_BUILDDIR)/Makefile
	$(openssh_MAKE) $(PARALLEL_BUILD)

openssh_%: | $(openssh_BUILDDIR)/Makefile
	$(openssh_MAKE) $(PARALLEL_BUILD) $(@:openssh_%=%)

CLEAN += openssh

#------------------------------------
# WIP
# dependent: openssl
#
socat_DIR = $(PROJDIR)/package/socat
socat_MAKE = $(MAKE) DESTDIR=$(DESTDIR) -C $(socat_DIR)
socat_CFGPARAM = --prefix= --host=`$(CC) -dumpmachine` \
    CPPFLAGS="$(PLATFORM_CFLAGS) -I$(DESTDIR)/include" \
    LDFLAGS="$(PLATFORM_LDFLAGS) -L$(DESTDIR)/lib"

socat: socat_;

socat_dir:
	cd $(dir $(socat_DIR)) && \
	  wget http://www.dest-unreach.org/socat/download/socat-2.0.0-b8.tar.bz2 && \
	  tar -jxvf socat-2.0.0-b8.tar.bz2 && \
	  ln -sf $(LN_VERBOSE) socat-2.0.0-b8 $(socat_DIR)

socat_clean socat_distclean:
	if [ -f $(socat_DIR)/Makefile ]; then \
	  $(socat_MAKE) $(patsubst _%,%,$(@:socat%=%)); \
	fi

socat_makefile:
	cd $(socat_DIR) && $(socat_CFGENV) ./configure $(socat_CFGPARAM)

socat%:
	if [ ! -d $(socat_DIR) ]; then \
	  $(MAKE) socat_dir; \
	fi
	if [ ! -e $(socat_DIR)/Makefile ]; then \
	  $(MAKE) socat_makefile; \
	fi
	$(socat_MAKE) $(patsubst _%,%,$(@:socat%=%))

CLEAN += socat

#------------------------------------
# apt: autoconf automake autopoint libtool gettext
#
utilinux_DEP=ncursesw
utilinux_DIR=$(PKGDIR2)/util-linux
utilinux_BUILDDIR?=$(BUILDDIR2)/utilinux-$(APP_BUILD)

# configure checked ncursesw, but missing to link the tinfow
# assign LIBS for static link order: objs, -lncursesw then -ltinfow
utilinux_INCDIR+=$(BUILD_INCDIR) $(BUILD_SYSROOT)/include/ncursesw
utilinux_LIBDIR+=$(BUILD_LIBDIR)
utilinux_LIBS+=tinfow

utilinux_MAKE=$(MAKE) -C $(utilinux_BUILDDIR)

$(utilinux_DIR)/configure: | $(utilinux_DIR)/autogen.sh
	cd $(utilinux_DIR) \
	  && ./autogen.sh

GENDIR+=$(utilinux_BUILDDIR)

# tools/all_syscalls uses CC and CFLAGS, but omits CPPFLAGS. Keep the
# target include paths in CFLAGS so generation and compilation agree.

utilinux_defconfig $(utilinux_BUILDDIR)/Makefile: | $(utilinux_DIR)/configure $(utilinux_BUILDDIR)
	cd $(utilinux_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(utilinux_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      --disable-liblastlog2 --without-python \
	      --disable-makeinstall-chown --disable-makeinstall-setuid \
	      CPPFLAGS="$(addprefix -I,$(utilinux_INCDIR)) $(utilinux_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(addprefix -I,$(utilinux_INCDIR)) $(utilinux_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(addprefix -L,$(utilinux_LIBDIR)) $(utilinux_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
		  LIBS="$(addprefix -l,$(utilinux_LIBS)) $(utilinux_ACARGS_LIBS_$(APP_PLATFORM))" \
	      $(utilinux_ACARGS_$(APP_PLATFORM))

utilinux_install: DESTDIR=$(BUILD_SYSROOT)
utilinux_install:  | $(utilinux_BUILDDIR)/Makefile
	$(utilinux_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    blkid fdisk mount smartcols uuid \
	    libblkid libfdisk libmount libsmartcols libuuid)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    blkid fdisk mount smartcols uuid)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,utilinux))

utilinux: | $(utilinux_BUILDDIR)/Makefile
	$(utilinux_MAKE) $(PARALLEL_BUILD)

utilinux_%: | $(utilinux_BUILDDIR)/Makefile
	$(utilinux_MAKE) $(PARALLEL_BUILD) $(@:utilinux_%=%)

#------------------------------------
#
elfutils_DEP=
elfutils_DIR=$(PKGDIR2)/elfutils
elfutils_BUILDDIR?=$(BUILDDIR2)/elfutils-$(APP_BUILD)
elfutils_INCDIR=$(BUILD_SYSROOT)/include $(BUILD_SYSROOT)/include/ncursesw
elfutils_LIBDIR=$(BUILD_SYSROOT)/lib $(BUILD_SYSROOT)/lib64
elfutils_MAKE=$(MAKE) -C $(elfutils_BUILDDIR)

elfutils_ACARGS_ub20+=--enable-maintainer-mode
elfutils_ACARGS_bp+= \
  --disable-debuginfod \
  --disable-libdebuginfod \
  --disable-nls

$(elfutils_DIR)/configure:
	cd $(elfutils_DIR) \
	  && autoreconf -fiv

GENDIR+=$(elfutils_BUILDDIR)

elfutils_defconfig $(elfutils_BUILDDIR)/Makefile: | $(elfutils_DIR)/configure $(elfutils_BUILDDIR)
	cd $(elfutils_BUILDDIR) \
	  && $(elfutils_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CFLAGS="$(addprefix -I,$(elfutils_INCDIR))" \
	      LDFLAGS="$(addprefix -L,$(elfutils_LIBDIR)) -lz" \
	      $(elfutils_ACARGS_$(APP_PLATFORM))

elfutils_install: DESTDIR=$(BUILD_SYSROOT)
elfutils_install:  | $(elfutils_BUILDDIR)/Makefile
	$(elfutils_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    blkid fdisk mount smartcols uuid \
	    libblkid libfdisk libmount libsmartcols libuuid)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    blkid fdisk mount smartcols uuid)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,elfutils))


elfutils_host: APP_PLATFORM=ub20
elfutils_host:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) elfutils

elfutils_host_%: APP_PLATFORM=ub20
elfutils_host_%:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) $(@:elfutils_host_%=%)

elfutils: | $(elfutils_BUILDDIR)/Makefile
	$(elfutils_MAKE) $(PARALLEL_BUILD)

elfutils_%: | $(elfutils_BUILDDIR)/Makefile
	$(elfutils_MAKE) $(PARALLEL_BUILD) $(@:elfutils_%=%)

#------------------------------------
#
glib_DEP?=pcre2 utilinux libffi iconvgettext
glib_DIR=$(PKGDIR2)/glib
glib_BUILDDIR?=$(BUILDDIR2)/glib-$(APP_PLATFORM)
glib_MESON=. $(PYVENVDIR)/bin/activate && $(1) meson
glib_NINJA=. $(PYVENVDIR)/bin/activate && $(1) ninja

glib_CROSSFILE_bp=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
glib_CROSSFILE_qemuarm64=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini

glib_INCDIR=$(BUILD_INCDIR)
glib_LIBDIR=$(BUILD_LIBDIR)

# meson setup check by c++, but glib build by c -> set both c and cpp args
# need -rpath-link to link the dependent of linked libraries (iconv, ...)
# 
# 
# 

glib_setup $(glib_BUILDDIR): | $(PYVENVDIR) $(glib_CROSSFILE_$(APP_PLATFORM))
	$(call glib_MESON,$(BUILD_PKGCFG_ENV)) setup \
	    $(glib_CROSSFILE_$(APP_PLATFORM):%=--cross-file=%) \
	    --prefix=/ \
	    --libdir=lib \
		-Dc_args="$(glib_INCDIR:%=-I%)" \
		-Dcpp_args="$(glib_INCDIR:%=-I%)" \
		-Dc_link_args="$(glib_LIBDIR:%=-L%) $(glib_LIBDIR:%=-Wl,-rpath-link=%)" \
		-Dcpp_link_args="$(glib_LIBDIR:%=-L%) $(glib_LIBDIR:%=-Wl,-rpath-link=%)" \
	    -Dinstalled_tests=false \
	    -Dselinux=disabled \
	    -Db_coverage=false \
		$(glib_BUILDDIR) $(glib_DIR)

glib_install: DESTDIR=$(BUILD_SYSROOT)
glib_install: | $(glib_BUILDDIR)
glib_install:
	DESTDIR=$(DESTDIR) \
	    $(glib_NINJA) -C $(glib_BUILDDIR) $(@:glib_%=%)

$(eval $(call DEF_DESTDEP,glib))

glib: | $(glib_BUILDDIR)
glib:
	$(glib_NINJA) -C $(glib_BUILDDIR)

#------------------------------------
#
# include builder/llvm.mk
# include builder/llvm2.mk
# include builder/llvm3.mk
# include builder/llvm4.mk

#------------------------------------
#
libclc_DEP=llvm_host
libclc_DIR=$(llvmproj_DIR)/libclc
libclc_BUILDDIR=$(BUILDDIR2)/libclc-$(APP_BUILD)

libclc_LIBCLC_TARGETS_TO_BUILD_PREPARE+="spirv-mesa3d;spirv64-mesa3d"
libclc_LIBCLC_TARGETS_TO_BUILD=$(subst $(SPACE),;,$(libclc_LIBCLC_TARGETS_TO_BUILD_PREPARE))

libclc_CMAKEARGS+=

libclc_MAKE=$(MAKE) -C $(libclc_BUILDDIR)

GENDIR+=$(libclc_BUILDDIR)

libclc_defconfig $(libclc_BUILDDIR)/Makefile: | $(libclc_BUILDDIR)
libclc_defconfig $(libclc_BUILDDIR)/Makefile: | $(libclc_cross_cmake_$(APP_BUILD))
	. $(PYVENVDIR)/bin/activate \
	    && cmake -B $(libclc_BUILDDIR) -S $(libclc_DIR) \
	        $(libclc_cross_cmake_$(APP_PLATFORM):%=-DCMAKE_TOOLCHAIN_FILE="%") \
	        $(libclc_CMAKEARGS) \
	        $(libclc_LIBCLC_TARGETS_TO_BUILD:%=-DLIBCLC_TARGETS_TO_BUILD="%")

libclc_install: DESTDIR=$(BUILD_SYSROOT)
libclc_install: PREFIX=/
libclc_install:
	$(MAKE) libclc
	. $(PYVENVDIR)/bin/activate \
	    && cd $(libclc_BUILDDIR) \
	    && DESTDIR=$(DESTDIR) cmake --install . --prefix=$(PREFIX)
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,libclc)
# endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libclc))

libclc: | $(libclc_BUILDDIR)/Makefile
	$(libclc_MAKE) $(PARALLEL_BUILD)

#------------------------------------
#
glslang_DIR=$(PKGDIR2)/glslang
glslang_BUILDDIR=$(BUILDDIR2)/glslang-$(APP_BUILD)
glslang_MAKE=$(MAKE) -C $(glslang_BUILDDIR)

glslang_cross_cmake_aarch64=$(BUILDDIR)/cross-aarch64.cmake

glslang_defconfig $(glslang_BUILDDIR)/Makefile: | $(glslang_cross_cmake_$(APP_BUILD))
	$(MKDIR) $(glslang_BUILDDIR)
	cd $(glslang_BUILDDIR) \
	  && cmake \
	      $(glslang_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE=%) \
		  -DCMAKE_INSTALL_PREFIX:PATH=$(BUILD_SYSROOT) \
		  $(glslang_DIR)

glslang_install: DESTDIR=$(BUILD_SYSROOT)
glslang_install: | $(glslang_cross_cmake_$(APP_BUILD))
	$(MKDIR) $(glslang_BUILDDIR)
	cd $(glslang_BUILDDIR) \
	  && cmake \
	      $(glslang_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE=%) \
		  -DCMAKE_INSTALL_PREFIX:PATH=$(DESTDIR) \
		  $(glslang_DIR)
	$(glslang_MAKE) DESTDIR= install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,json-c)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,glslang))

glslang: | $(glslang_BUILDDIR)/Makefile
	$(glslang_MAKE)

#------------------------------------
#
spirvheaders_DIR=$(PKGDIR2)/spirv_headers
spirvheaders_BUILDDIR?=$(BUILDDIR2)/spirv_headers-$(APP_BUILD)
spirvheaders_cross_cmake_aarch64=$(BUILDDIR)/cross-aarch64.cmake

spirvheaders_CMAKEARGS+=

spirvheaders_MAKE=$(MAKE) $(CMAKE_MAKE_VERBOSE) -C $(spirvheaders_BUILDDIR)

GENDIR+=$(spirvheaders_BUILDDIR)
spirvheaders_defconfig $(spirvheaders_BUILDDIR)/Makefile: | $(spirvheaders_BUILDDIR)
spirvheaders_defconfig $(spirvheaders_BUILDDIR)/Makefile: | $(spirvheaders_cross_cmake_$(APP_BUILD))
	. $(PYVENVDIR)/bin/activate \
	    && $(BUILD_PKGCFG_ENV) cmake -B $(spirvheaders_BUILDDIR) -S $(spirvheaders_DIR) \
	        -DCMAKE_BUILD_TYPE=Release \
	        $(spirvheaders_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE="%") \
	        $(spirvheaders_CMAKEARGS_$(APP_PLATFORM)) $(spirvheaders_CMAKEARGS)

spirvheaders_install: DESTDIR=$(BUILD_SYSROOT)/usr
spirvheaders_install: PREFIX=/
spirvheaders_install:
	$(MAKE) spirvheaders
	. $(PYVENVDIR)/bin/activate \
	    && cd $(spirvheaders_BUILDDIR) \
	    && DESTDIR=$(DESTDIR) cmake --install . --prefix=$(PREFIX)
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,spirvheaders)
# endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,spirvheaders))

spirvheaders: | $(spirvheaders_BUILDDIR)/Makefile
	$(spirvheaders_MAKE) $(PARALLEL_BUILD)

spirvheaders_host_destpkg_install: DESTDIR=$(LLVM_TOOLCHAIN_PATH)
spirvheaders_host_destpkg_install:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) DESTDIR=$(DESTDIR) $(@:spirvheaders_host_%=spirvheaders_%)

spirvheaders_host_install: DESTDIR=$(LLVM_TOOLCHAIN_PATH)
spirvheaders_host_install:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) DESTDIR=$(DESTDIR) $(@:spirvheaders_host_%=spirvheaders_%)

spirvheaders_host_%: APP_PLATFORM=ub20
spirvheaders_host_%:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) $(@:spirvheaders_host_%=spirvheaders_%)

spirvheaders_host: APP_PLATFORM=ub20
spirvheaders_host:
	$(MAKE) APP_PLATFORM=$(APP_PLATFORM) llvm

#------------------------------------
#
spirvllvmtranslator_DEP+=spirvheaders
spirvllvmtranslator_DIR=$(PKGDIR2)/spirv_llvm_translator
spirvllvmtranslator_BUILDDIR?=$(BUILDDIR2)/spirv_llvm_translator-$(APP_BUILD)
spirvllvmtranslator_cross_cmake_aarch64=$(BUILDDIR)/cross-aarch64.cmake

spirvllvmtranslator_CMAKEARGS+= \
  -DLLVM_BUILD_TOOLS=ON \
  -DLLVM_SPIRV_INCLUDE_TESTS=OFF

spirvllvmtranslator_CMAKEARGS+= \
  -DLLVM_SPIRV_BUILD_EXTERNAL=YES \
  -DLLVM_EXTERNAL_SPIRV_HEADERS_SOURCE_DIR=$(LLVM_TOOLCHAIN_PATH)

spirvllvmtranslator_CMAKEARGS+= \
  -DCMAKE_INSTALL_PREFIX:PATH=$(BUILD_SYSROOT)

spirvllvmtranslator_CMAKEARGS_ub20+= \
  -DLLVM_DIR=$(LLVM_TOOLCHAIN_PATH)/lib/cmake/llvm

spirvllvmtranslator_CMAKEARGS_bp+= \
  -DLLVM_DIR=$(BUILD_SYSROOT)/lib/cmake/llvm

spirvllvmtranslator_MAKE=$(MAKE) $(CMAKE_MAKE_VERBOSE) -C $(spirvllvmtranslator_BUILDDIR)

GENDIR+=$(spirvllvmtranslator_BUILDDIR)
spirvllvmtranslator_defconfig $(spirvllvmtranslator_BUILDDIR)/Makefile: | $(spirvllvmtranslator_BUILDDIR)
spirvllvmtranslator_defconfig $(spirvllvmtranslator_BUILDDIR)/Makefile: | $(spirvllvmtranslator_cross_cmake_$(APP_BUILD))
	. $(PYVENVDIR)/bin/activate \
	    && $(BUILD_PKGCFG_ENV) cmake -B $(spirvllvmtranslator_BUILDDIR) -S $(spirvllvmtranslator_DIR) \
	        -DCMAKE_BUILD_TYPE=Release \
	        $(spirvllvmtranslator_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE="%") \
	        $(spirvllvmtranslator_CMAKEARGS_$(APP_PLATFORM)) $(spirvllvmtranslator_CMAKEARGS)

spirvllvmtranslator_install:
	$(MAKE) spirvllvmtranslator
	. $(PYVENVDIR)/bin/activate \
	    && cd $(spirvllvmtranslator_BUILDDIR) \
	    && cmake --install .
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,spirvllvmtranslator)
# endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,spirvllvmtranslator))

spirvllvmtranslator: | $(spirvllvmtranslator_BUILDDIR)/Makefile
	$(spirvllvmtranslator_MAKE) $(PARALLEL_BUILD)

#------------------------------------
#
spirvtools_DEP+=spirvheaders
spirvtools_DIR=$(PKGDIR2)/spirv_tools
spirvtools_BUILDDIR?=$(BUILDDIR2)/spirv_tools-$(APP_BUILD)
spirvtools_cross_cmake_aarch64=$(BUILDDIR)/cross-aarch64.cmake

spirvtools_CMAKEARGS+= \
  -DSPIRV-Headers_SOURCE_DIR=$(LLVM_TOOLCHAIN_PATH)

spirvtools_CMAKEARGS+= \
  -DCMAKE_INSTALL_PREFIX:PATH=$(BUILD_SYSROOT)

spirvtools_MAKE=$(MAKE) $(CMAKE_MAKE_VERBOSE) -C $(spirvtools_BUILDDIR)

GENDIR+=$(spirvtools_BUILDDIR)
spirvtools_defconfig $(spirvtools_BUILDDIR)/Makefile: | $(spirvtools_BUILDDIR)
spirvtools_defconfig $(spirvtools_BUILDDIR)/Makefile: | $(spirvtools_cross_cmake_$(APP_BUILD))
	. $(PYVENVDIR)/bin/activate \
	    && $(BUILD_PKGCFG_ENV) cmake -B $(spirvtools_BUILDDIR) -S $(spirvtools_DIR) \
	        -DCMAKE_BUILD_TYPE=Release \
	        $(spirvtools_cross_cmake_$(APP_BUILD):%=-DCMAKE_TOOLCHAIN_FILE="%") \
	        $(spirvtools_CMAKEARGS_$(APP_PLATFORM)) $(spirvtools_CMAKEARGS)

spirvtools_install:
	$(MAKE) spirvtools
	. $(PYVENVDIR)/bin/activate \
	    && cd $(spirvtools_BUILDDIR) \
	    && cmake --install .
# ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
# 	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,spirvtools)
# endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,spirvtools))

spirvtools: | $(spirvtools_BUILDDIR)/Makefile
	$(spirvtools_MAKE) $(PARALLEL_BUILD)

#------------------------------------
# # Install Rust
# curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
# source $HOME/.cargo/env
#
# # Add the target architecture (e.g., for ARM64)
# rustup target add aarch64-unknown-linux-gnu
#
# # Install bindgen
# cargo install bindgen-cli
#
# include builder/mesa3d.mk
# include builder/mesa3d2.mk
# include builder/mesa3d3.mk
# include builder/mesa3d4.mk

#------------------------------------
#
kmod_DEP=
kmod_DIR=$(PKGDIR2)/kmod
kmod_BUILDDIR?=$(BUILDDIR2)/kmod-$(APP_BUILD)
kmod_MESON=. $(PYVENVDIR)/bin/activate && meson

kmod_ACARGS_CPPFLAGS+=-I$(BUILD_SYSROOT)/include
kmod_ACARGS_LDFLAGS+=-L$(BUILD_SYSROOT)/lib64 \
    -L$(BUILD_SYSROOT)/lib
kmod_ACARGS_$(APP_PLATFORM)+=

kmod_ACARGS_PKGDIR+=$(BUILD_SYSROOT)/lib/pkgconfig \
    $(BUILD_SYSROOT)/share/pkgconfig

kmod_defconfig $(kmod_BUILDDIR)/build.ninja: | $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	. $(PYVENVDIR)/bin/activate \
	  && $(BUILD_PKGCFG_ENV) meson setup \
	      -Dprefix=/ \
		  -Dc_args="$(subst $(SPACE),$(SPACE),$(kmod_ACARGS_CPPFLAGS))" \
	      -Dc_link_args="$(subst $(SPACE),$(SPACE),$(kmod_ACARGS_LDFLAGS))" \
		  -Dcpp_args="$(subst $(SPACE),$(SPACE),$(kmod_ACARGS_CPPFLAGS))" \
	      -Dcpp_link_args="$(subst $(SPACE),$(SPACE),$(kmod_ACARGS_LDFLAGS))" \
		  -Dpkg_config_path="$(subst $(SPACE),:,$(kmod_ACARGS_PKGDIR))" \
		  -Dzstd=disabled \
		  -Dxz=disabled \
		  -Dmanpages=false \
		  -Ddocs=false \
		  $(kmod_ACARGS_$(APP_PLATFORM)) \
		  --cross-file=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini \
		  $(kmod_BUILDDIR) $(kmod_DIR)

kmod_install: DESTDIR=$(BUILD_SYSROOT)
kmod_install: | $(kmod_BUILDDIR)/build.ninja
	$(kmod_MESON) compile -C $(kmod_BUILDDIR)
	$(kmod_MESON) install -C $(kmod_BUILDDIR) --destdir=$(DESTDIR)

$(eval $(call DEF_DESTDEP,kmod))

kmod: | $(kmod_BUILDDIR)/build.ninja
	$(kmod_MESON) compile -C $(kmod_BUILDDIR)


#------------------------------------
#
v4lutils_DEP=jsonc
v4lutils_DIR=$(PKGDIR2)/v4l-utils
v4lutils_BUILDDIR?=$(BUILDDIR2)/v4lutils-$(APP_BUILD)
v4lutils_MESON=. $(PYVENVDIR)/bin/activate && meson

v4lutils_ACARGS_CFLAGS+=-I$(BUILD_SYSROOT)/include -I$(BUILD_SYSROOT)/include/json-c
v4lutils_ACARGS_CPPFLAGS+=-I$(BUILD_SYSROOT)/include -I$(BUILD_SYSROOT)/include/json-c
v4lutils_ACARGS_LDFLAGS+=-L$(BUILD_SYSROOT)/lib64 \
    -L$(BUILD_SYSROOT)/lib
v4lutils_ACARGS_$(APP_PLATFORM)+=

v4lutils_ACARGS_PKGDIR+=$(BUILD_SYSROOT)/lib/pkgconfig \
    $(BUILD_SYSROOT)/share/pkgconfig

v4lutils_defconfig $(v4lutils_BUILDDIR)/build.ninja: | $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	. $(PYVENVDIR)/bin/activate \
	  && $(BUILD_PKGCFG_ENV) meson setup \
	      -Dprefix=/ \
		  -Dc_args="$(subst $(SPACE),$(SPACE),$(v4lutils_ACARGS_CFLAGS))" \
	      -Dc_link_args="$(subst $(SPACE),$(SPACE),$(v4lutils_ACARGS_LDFLAGS))" \
		  -Dcpp_args="$(subst $(SPACE),$(SPACE),$(v4lutils_ACARGS_CPPFLAGS))" \
	      -Dcpp_link_args="$(subst $(SPACE),$(SPACE),$(v4lutils_ACARGS_LDFLAGS))" \
		  -Dpkg_config_path="$(subst $(SPACE),:,$(v4lutils_ACARGS_PKGDIR))" \
		  $(v4lutils_ACARGS_$(APP_PLATFORM)) \
		  --cross-file=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini \
		  $(v4lutils_BUILDDIR) $(v4lutils_DIR)

v4lutils_install: DESTDIR=$(BUILD_SYSROOT)
v4lutils_install: | $(v4lutils_BUILDDIR)/build.ninja
	$(v4lutils_MESON) compile -C $(v4lutils_BUILDDIR)
	$(v4lutils_MESON) install -C $(v4lutils_BUILDDIR) --destdir=$(DESTDIR)

$(eval $(call DEF_DESTDEP,v4lutils))

v4lutils: | $(v4lutils_BUILDDIR)/build.ninja
	$(v4lutils_MESON) compile -C $(v4lutils_BUILDDIR)

#------------------------------------
#
# include builder/libdrm.mk
include builder/libdrm2.mk

#------------------------------------
# apt install gperf
#
systemd_DEP=libcap utilinux
# systemd_DEP+=libxcrypt
systemd_DIR=$(PKGDIR2)/systemd
systemd_BUILDDIR?=$(BUILDDIR2)/systemd-$(APP_BUILD)
systemd_MESON=. $(PYVENVDIR)/bin/activate && meson

systemd_INCDIR+=$(BUILD_INCDIR) $(BUILD_SYSROOT)/include/libmount \
    $(BUILD_SYSROOT)/include/blkid
systemd_LIBDIR+=$(BUILD_LIBDIR)
systemd_PKGCFGDIR+=$(BUILD_PKGCFG_LIBDIR)

systemd_ACARGS_$(APP_PLATFORM)+=-Dstatic-libsystemd=true -Dstatic-libudev=true
systemd_ACARGS_$(APP_PLATFORM)+=-Dstandalone-binaries=true

# systemd install reference dbus-1.pc and add more DESTDIR
# here manually assign the directory
systemd_ACARGS_$(APP_PLATFORM)+=-Ddbuspolicydir=/share/dbus-1/system.d
systemd_ACARGS_$(APP_PLATFORM)+=-Ddbussessionservicedir=/share/dbus-1/services
systemd_ACARGS_$(APP_PLATFORM)+=-Ddbussystemservicedir=/share/dbus-1/system-services

systemd_CROSSFILE_bp=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
systemd_CROSSFILE_qemuarm64=$(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini

GENDIR+=$(systemd_BUILDDIR)

# Systemd have compatibility/UAPI headers which must precede provided headers.
# here use -idirafter to force the order
# The -idirafter option is supported by GCC and Clang.

systemd_defconfig $(systemd_BUILDDIR)/build.ninja: | $(BUILDDIR)/meson-aarch64-$(APP_PLATFORM).ini
	. $(PYVENVDIR)/bin/activate \
	  && $(BUILD_PKGCFG_ENV) meson setup $(if $(wildcard $(systemd_BUILDDIR)/build.ninja),--reconfigure) \
	      -Dprefix=/ \
	      -Dc_args="$(systemd_INCDIR:%=-idirafter %) $(systemd_MESONARGS_CFLAGS_$(APP_PLATFORM))" \
	      -Dc_link_args="$(systemd_LIBDIR:%=-L%) $(systemd_MESONARGS_LDFLAGS_$(APP_PLATFORM))" \
	      -Dcpp_args="$(systemd_INCDIR:%=-idirafter %) $(systemd_MESONARGS_CFLAGS_$(APP_PLATFORM))" \
	      -Dcpp_link_args="$(systemd_LIBDIR:%=-L%) $(systemd_MESONARGS_LDFLAGS_$(APP_PLATFORM))" \
	      -Dpkg_config_path="$(subst $(SPACE),:,$(systemd_PKGCFGDIR))" \
	      -Dtests=false -Dinstall-tests=false -Dselinux=disabled \
	      $(systemd_ACARGS_$(APP_PLATFORM)) \
	      $(systemd_CROSSFILE_$(APP_PLATFORM):%=--cross-file=%) \
	      $(systemd_BUILDDIR) $(systemd_DIR)

systemd_install: DESTDIR=$(BUILD_SYSROOT)
systemd_install: | $(systemd_BUILDDIR)/build.ninja
	$(systemd_MESON) compile -C $(systemd_BUILDDIR)
	DESTDIR=$(DESTDIR) $(systemd_MESON) install --destdir=$(DESTDIR) -C $(systemd_BUILDDIR)

$(eval $(call DEF_DESTDEP,systemd))

systemd: | $(systemd_BUILDDIR)/build.ninja
	$(systemd_MESON) compile $(MESON_VERBOSE) -C $(systemd_BUILDDIR)

#------------------------------------
#
mosquitto_DEP=openssl cjson
mosquitto_DIR=$(PKGDIR2)/mosquitto
mosquitto_BUILDDIR=$(BUILDDIR2)/mosquitto-$(APP_BUILD)
mosquitto_MAKE=$(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) \
    CC=gcc CXX=g++ \
    CPPFLAGS=-I$(BUILD_SYSROOT)/include \
    LDFLAGS="-L$(BUILD_SYSROOT)/lib64 -L$(BUILD_SYSROOT)/lib" \
    -C $(mosquitto_BUILDDIR)

GENDIR+=$(mosquitto_BUILDDIR)

mosquitto_config_mk=$(firstword $(wildcard mosquitto-$(APP_PLATFORM)-config.mk mosquitto-config.mk))

mosquitto_defconfig $(mosquitto_BUILDDIR)/Makefile: | $(mosquitto_BUILDDIR)
	rsync -a $(RSYNC_VERBOSE) $(mosquitto_DIR)/* $(mosquitto_BUILDDIR)/
ifneq ($(strip $(mosquitto_config_mk)),)
	rsync -a $(RSYNC_VERBOSE) $(mosquitto_config_mk) $(mosquitto_BUILDDIR)/config.mk
endif

mosquitto_install: DESTDIR=$(BUILD_SYSROOT)
mosquitto_install: | $(mosquitto_BUILDDIR)/Makefile
	$(mosquitto_MAKE) DESTDIR=$(DESTDIR) prefix= install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig, \
	    libmosquitto*)
endif
	$(call CMD_RM_EMPTYDIR,--ignore-fail-on-non-empty $(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,mosquitto))

mosquitto: | $(mosquitto_BUILDDIR)/Makefile
	$(mosquitto_MAKE) $(PARALLEL_BUILD)

mosquitto_%: | $(mosquitto_BUILDDIR)/Makefile
	$(mosquitto_MAKE) $(PARALLEL_BUILD) $(@:mosquitto_%=%)

#------------------------------------
#
hostap_DIR=$(PKGDIR2)/hostap

wpasup_DEP=openssl libnl
wpasup_BUILDDIR?=$(BUILDDIR2)/wpasup-$(APP_BUILD)

wpasup_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-fPIC -I$(BUILD_SYSROOT)/include
wpasup_MAKEPARAM_LDFLAGS_$(APP_PLATFORM)+=-L$(BUILD_SYSROOT)/lib -L$(BUILD_SYSROOT)/lib64 -lm

ifneq ($(strip $(filter release1,$(APP_ATTR))),)
wpasup_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-O3
else ifneq ($(strip $(filter debug1,$(APP_ATTR))),)
wpasup_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-g
endif

wpasup_MAKEPARAM_EXTRALIBS_$(APP_PLATFORM)+=-lm

wpasup_MAKEPARAM_$(APP_PLATFORM)+= \
    EXTRA_CFLAGS="$(wpasup_MAKEPARAM_CFLAGS_$(APP_PLATFORM))" \
    EXTRALIBS="$(wpasup_MAKEPARAM_EXTRALIBS_$(APP_PLATFORM))" \
    LDFLAGS="$(wpasup_MAKEPARAM_LDFLAGS_$(APP_PLATFORM))"

wpasup_MAKE=$(MAKE) CC=$(CC) \
    LIBNL_INC="$(or $(wpasup_MAKEPARAM_NLINC_$(APP_PLATFORM)),$(BUILD_SYSROOT)/include/libnl3)" \
    LIBDIR=/lib BINDIR=/sbin INCDIR=/include CONFIG_BUILD_WPA_CLIENT_SO=y \
    $(wpasup_MAKEPARAM_$(APP_PLATFORM)) -C $(wpasup_BUILDDIR)/wpa_supplicant

# GENDIR+=$(wpasup_BUILDDIR)

$(wpasup_BUILDDIR):
# 	if [ -d "$(wpasup_BUILDDIR)" ] || mkdir -p $(wpasup_BUILDDIR)
# 	rsync -a $(RSYNC_VERBOSE) $(hostap_DIR)/* $(wpasup_BUILDDIR)/
	git clone $(hostap_DIR) $(wpasup_BUILDDIR)

wpasup_defconfig $(wpasup_BUILDDIR)/wpa_supplicant/.config: | $(wpasup_BUILDDIR)
	rsync -aL $(RSYNC_VERBOSE) wpa_supplicant.config \
	    $(wpasup_BUILDDIR)/wpa_supplicant/.config
	cd $(wpasup_BUILDDIR) \
	  && for i in $$($(call CMD_SORT_WS_SEP,$(wildcard $(PROJDIR)/wpasup-*.patch))); do \
	    patch -p1 $(PATCH_VERBOSE) <$${i}; \
	  done; \

wpasup_install: DESTDIR=$(BUILD_SYSROOT)
wpasup_install: wpasup_all wpasup_libwpa_client.a
	$(wpasup_MAKE) DESTDIR=$(DESTDIR) $(PARALLEL_BUILD) install
	cp $(wpasup_BUILDDIR)/wpa_supplicant/libwpa_client.a $(DESTDIR)/lib/

$(eval $(call DEF_DESTDEP,wpasup))

wpasup: $(wpasup_BUILDDIR)/wpa_supplicant/.config
	$(wpasup_MAKE) $(PARALLEL_BUILD)

wpasup_%: $(wpasup_BUILDDIR)/wpa_supplicant/.config
	$(wpasup_MAKE) $(PARALLEL_BUILD) $(@:wpasup_%=%)

#------------------------------------
#
hostapd_DEP=openssl libnl
hostapd_BUILDDIR?=$(BUILDDIR2)/hostapd-$(APP_BUILD)

hostapd_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-fPIC -I$(BUILD_SYSROOT)/include
hostapd_MAKEPARAM_LDFLAGS_$(APP_PLATFORM)+=-L$(BUILD_SYSROOT)/lib -L$(BUILD_SYSROOT)/lib64 -lm

ifneq ($(strip $(filter release1,$(APP_ATTR))),)
hostapd_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-O3
else ifneq ($(strip $(filter debug1,$(APP_ATTR))),)
hostapd_MAKEPARAM_CFLAGS_$(APP_PLATFORM)+=-g
endif

hostapd_MAKEPARAM_EXTRALIBS_$(APP_PLATFORM)+=-lm

hostapd_MAKEPARAM_$(APP_PLATFORM)+= \
    EXTRA_CFLAGS="$(hostapd_MAKEPARAM_CFLAGS_$(APP_PLATFORM))" \
    EXTRALIBS="$(hostapd_MAKEPARAM_EXTRALIBS_$(APP_PLATFORM))" \
    LDFLAGS="$(hostapd_MAKEPARAM_LDFLAGS_$(APP_PLATFORM))"

hostapd_MAKE=$(MAKE) CC=$(CC) \
    LIBNL_INC="$(or $(hostapd_MAKEPARAM_NLINC_$(APP_PLATFORM)),$(BUILD_SYSROOT)/include/libnl3)" \
    LIBDIR=/lib BINDIR=/sbin INCDIR=/include CONFIG_BUILD_WPA_CLIENT_SO=y \
    $(hostapd_MAKEPARAM_$(APP_PLATFORM)) -C $(hostapd_BUILDDIR)/hostapd

# GENDIR+=$(hostapd_BUILDDIR)

$(hostapd_BUILDDIR):
# 	if [ -d "$(hostapd_BUILDDIR)" ] || mkdir -p $(hostapd_BUILDDIR)
# 	rsync -a $(RSYNC_VERBOSE) $(hostap_DIR)/* $(hostapd_BUILDDIR)/
	git clone $(hostap_DIR) $(hostapd_BUILDDIR)

hostapd_defconfig $(hostapd_BUILDDIR)/hostapd/.config: | $(hostapd_BUILDDIR)
	rsync -aL $(RSYNC_VERBOSE) hostapd.config \
	    $(hostapd_BUILDDIR)/hostapd/.config
	cd $(hostapd_BUILDDIR) \
	  && for i in $$($(call CMD_SORT_WS_SEP,$(wildcard $(PROJDIR)/hostapd-*.patch))); do \
	    patch -p1 $(PATCH_VERBOSE) <$${i}; \
	  done; \

hostapd_install: DESTDIR=$(BUILD_SYSROOT)
hostapd_install: hostapd_all
	$(hostapd_MAKE) DESTDIR=$(DESTDIR) $(PARALLEL_BUILD) install
	cp $(hostapd_BUILDDIR)/hostapd/libwpa_client.a $(DESTDIR)/lib/

$(eval $(call DEF_DESTDEP,hostapd))

hostapd: $(hostapd_BUILDDIR)/hostapd/.config
	$(hostapd_MAKE) $(PARALLEL_BUILD)

hostapd_%: $(hostapd_BUILDDIR)/hostapd/.config
	$(hostapd_MAKE) $(PARALLEL_BUILD) $(@:hostapd_%=%)


#------------------------------------
#
libical_DIR=$(PKGDIR2)/libical
libical_BUILDDIR=$(BUILDDIR2)/libical-$(APP_PLATFORM)
libical_MAKE=$(MAKE) -C $(libical_BUILDDIR)

libical_CROSSFILE_bp=$(BUILDDIR)/cross-aarch64.cmake
libical_CROSSFILE_qemuarm64=$(BUILDDIR)/cross-aarch64.cmake

# required libxml2
libical_CMAKEARGS+=-DLIBICAL_GLIB=False -DLIBICAL_BUILD_VZIC=False
libical_CMAKEARGS+=-DLIBICAL_GLIB_BUILD_DOCS=False

GENDIR+=$(libical_BUILDDIR)

libical_defconfig $(libical_BUILDDIR)/Makefile: | $(libical_BUILDDIR) $(libical_CROSSFILE_$(APP_PLATFORM))
	cd $(libical_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) cmake \
	      $(libical_CROSSFILE_$(APP_PLATFORM):%=-DCMAKE_TOOLCHAIN_FILE=%) \
	      -DCMAKE_INSTALL_PREFIX:PATH=$(BUILD_SYSROOT) \
	      -DLIBICAL_JAVA_BINDINGS=False -DLIBICAL_GOBJECT_INTROSPECTION=False \
	      $(libical_CMAKEARGS_$(APP_PLATFORM)) $(libical_CMAKEARGS) \
	      $(libical_DIR)

libical_install: DESTDIR=$(BUILD_SYSROOT)
libical_install: | $(libical_BUILDDIR) $(libical_CROSSFILE_$(APP_PLATFORM))
	cd $(libical_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) cmake \
	      $(libical_CROSSFILE_$(APP_PLATFORM):%=-DCMAKE_TOOLCHAIN_FILE=%) \
	      -DCMAKE_INSTALL_PREFIX:PATH=$(DESTDIR) \
	      -DLIBICAL_JAVA_BINDINGS=False -DLIBICAL_GOBJECT_INTROSPECTION=False \
	      $(libical_CMAKEARGS_$(APP_PLATFORM)) $(libical_CMAKEARGS) \
	      $(libical_DIR)
	$(libical_MAKE) DESTDIR= install
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,json-c)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,libical))

libical: | $(libical_BUILDDIR)/Makefile
	$(libical_MAKE) $(CMAKE_MAKE_VERBOSE) $(PARALLEL_BUILD)

#------------------------------------
#
bluez_DEP=utilinux dbus glib libical readline systemd libasound
bluez_DIR=$(PKGDIR2)/bluez
bluez_BUILDDIR=$(BUILDDIR2)/bluez-$(APP_PLATFORM)

bluez_INCDIR+=$(BUILD_INCDIR) $(BUILD_SYSROOT)/include/ncursesw
bluez_LIBDIR+=$(BUILD_LIBDIR)

bluez_LIBS+=tinfow pcre2-8 iconv

bluez_ACARGS+=--disable-obex --disable-manpages --disable-cups \
    --enable-midi
# pkg-config directory queries can include the host sysroot. Installation
# paths must be target paths; make install adds DESTDIR separately.
bluez_ACARGS+=--with-dbusconfdir=/share \
    --with-dbussystembusdir=/share/dbus-1/system-services \
    --with-dbussessionbusdir=/share/dbus-1/services \
    --with-systemdsystemunitdir=/lib/systemd/system \
    --with-systemduserunitdir=/lib/systemd/user \
    --with-udevdir=/lib/udev \
	--enable-library

bluez_MAKE=$(MAKE) -C $(bluez_BUILDDIR)

GENDIR+=$(bluez_BUILDDIR)

bluez_bootstrap $(bluez_DIR)/configure:
	if [ -e "$(bluez_DIR)/bootstrap" ]; then \
	  cd $(bluez_DIR) && ./bootstrap; \
	elif [ -e "$(bluez_DIR)/configure.ac" ]; then \
	  cd $(bluez_DIR) && ./autoreconf -fiv; \
	else \
	  false "Failed to generate configure"; \
	fi

bluez_defconfig $(bluez_BUILDDIR)/Makefile: | $(bluez_BUILDDIR) $(bluez_DIR)/configure
	cd $(bluez_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(bluez_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      CPPFLAGS="$(bluez_INCDIR:%=-I%) $(bluez_ACARGS_CPPFLAGS_$(APP_PLATFORM))" \
	      CFLAGS="$(bluez_INCDIR:%=-I%) $(bluez_ACARGS_CFLAGS_$(APP_PLATFORM))" \
	      LDFLAGS="$(bluez_LIBDIR:%=-L%) $(bluez_ACARGS_LDFLAGS_$(APP_PLATFORM))" \
		  LIBS="$(bluez_LIBS:%=-l%) $(bluez_ACARGS_LIBS_$(APP_PLATFORM))" \
	      $(bluez_ACARGS_$(APP_PLATFORM)) $(bluez_ACARGS)

bluez_install: DESTDIR=$(BUILD_SYSROOT)
bluez_install: bluez | $(bluez_BUILDDIR)/Makefile
	$(bluez_MAKE) DESTDIR=$(DESTDIR) PREFIX= install

$(eval $(call DEF_DESTDEP,bluez))

bluez: | $(bluez_BUILDDIR)/Makefile
	$(bluez_MAKE) $(PARALLEL_BUILD)

bluez_%: | $(bluez_BUILDDIR)/Makefile
	$(bluez_MAKE) $(PARALLEL_BUILD) $(@:bluez_%=%)

#------------------------------------
#
cpython_DEP+=openssl readline zlib utilinux
cpython_DIR=$(PKGDIR2)/cpython
cpython_BUILDDIR=$(BUILDDIR2)/cpython-$(APP_PLATFORM)
cpython_MAKE=$(MAKE) -C $(cpython_BUILDDIR)

cpython_host_PATH=$(PROJDIR)/tool/cpython-host
cpython_host_python=$(cpython_host_PATH)/usr/bin/python3.16

cpython_ACENV+=CPPFLAGS="$(BUILD_INCDIR:%=-I%)"
cpython_ACENV+=LDFLAGS="$(BUILD_LIBDIR:%=-L%)"

cpython_ACENV_bp+=ac_cv_file__dev_ptmx=yes ac_cv_file__dev_ptc=no

# The glibc target has working getaddrinfo; configure cannot run its probe
# while cross-compiling and otherwise assumes the function is buggy.
cpython_ACENV_bp+=ac_cv_buggy_getaddrinfo=no

cpython_ACARGS_bp+=--host=`$(CC) -dumpmachine` --build=`$(cpython_DIR)/config.guess`
cpython_ACARGS_bp+=--with-build-python=$(cpython_host_python)
cpython_ACARGS_bp+=--enable-shared

cpython_ACENV_qemuarm64+=ac_cv_file__dev_ptmx=yes ac_cv_file__dev_ptc=no
cpython_ACENV_qemuarm64+=ac_cv_buggy_getaddrinfo=no

cpython_ACARGS_qemuarm64+=--host=`$(CC) -dumpmachine` --build=`$(cpython_DIR)/config.guess`
cpython_ACARGS_qemuarm64+=--with-build-python=$(cpython_host_python)
cpython_ACARGS_qemuarm64+=--enable-shared


GENDIR+=$(cpython_BUILDDIR)

# CPython requires a nonempty runtime prefix; DESTDIR supplies staging.

ifneq ($(strip $(filter-out ub20,$(APP_PLATFORM))),)
cpython_defconfig $(cpython_BUILDDIR)/Makefile: | $(cpython_host_python)
endif
cpython_defconfig $(cpython_BUILDDIR)/Makefile: | $(cpython_BUILDDIR)
	cd $(cpython_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(cpython_ACENV) $(cpython_ACENV_$(APP_PLATFORM)) $(cpython_DIR)/configure \
		  --prefix=/usr --with-ensurepip=no \
		  $(cpython_ACARGS) $(cpython_ACARGS_$(APP_PLATFORM))

cpython_install: DESTDIR=$(BUILD_SYSROOT)
cpython_install: | $(cpython_BUILDDIR)/Makefile
	 $(cpython_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,cpython))

cpython: | $(cpython_BUILDDIR)/Makefile
	 $(cpython_MAKE) DESTDIR=$(DESTDIR)

cpython_%: | $(cpython_BUILDDIR)/Makefile
	 $(cpython_MAKE) DESTDIR=$(DESTDIR) $(@:cpython_%=%)

# cpython cross compile using the cpython host, here cpython host default use static link

cpython_host_install: DESTDIR=$(cpython_host_PATH)
cpython_host_install $(cpython_host_python):
	$(MAKE) APP_PLATFORM=ub20 DESTDIR=$(DESTDIR) cpython_destpkg_install

#------------------------------------
#
cc1352flash_DIR=$(PKGDIR)/cc1352-flash
cc1352flash_BUILDDIR=$(BUILDDIR)/cc1352-flash-$(APP_PLATFORM)
cc1352flash_MAKE=$(MAKE) -C $(cc1352flash_DIR) \
    CC=$(CC) CXX=$(CXX) O=$(cc1352flash_BUILDDIR) \
	CPPFLAGS=-I$(BUILD_SYSROOT)/include \
	LDFLAGS="-L$(BUILD_SYSROOT)/lib64 -L$(BUILD_SYSROOT)/lib"

GENDIR+=$(cc1352flash_BUILDDIR)

cc1352flash: | $(cc1352flash_BUILDDIR)
	$(cc1352flash_MAKE) $(PARALLEL_BUILD)

cc1352flash_distclean:
	$(RMTREE) $(cc1352flash_BUILDDIR)

cc1352flash_install: DESTDIR=$(BUILD_SYSROOT)
cc1352flash_install: | $(cc1352flash_BUILDDIR)
	$(cc1352flash_MAKE) DESTDIR=$(DESTDIR) install

$(eval $(call DEF_DESTDEP,cc1352flash))

cc1352flash_%: | $(cc1352flash_BUILDDIR)
	$(cc1352flash_MAKE) $(PARALLEL_BUILD) $(@:cc1352flash_%=%)

#------------------------------------
#
zephyr_setenv=$(PROJDIR)/build/zephyr_setenv.sh
zephyr_setenv $(zephyr_setenv):
	{ \
	  echo '#!/bin/sh' \
	  && echo '. $(PYVENVDIR)/bin/activate' \
	  && echo '. ~/zephyrproject/zephyr/zephyr-env.sh' \
	  && echo 'export ZEPHYR_TOOLCHAIN_VARIANT=zephyr' \
	  && echo 'export ZEPHYR_SDK_INSTALL_DIR="$${HOME}/zephyr-sdk-1.0.1"' \
	  ; \
	} >$(zephyr_setenv)
	chmod +x $(zephyr_setenv)

zephyr_test2_DIR=$(PKGDIR)/zephyr_test2
zephyr_test2_BUILDDIR=$(BUILDDIR2)/zephyr_test2-ub20

zephyr_test2_WEST=. $(zephyr_setenv) \
  && cd $(zephyr_test2_DIR) \
  && west

zephyr_test2_defconfig $(zephyr_test2_BUILDDIR)/build.ninja: | $(zephyr_setenv)
	$(zephyr_test2_WEST) build -d $(zephyr_test2_BUILDDIR) \
	    --cmake-only -p always -b native_sim/native/64

zephyr_test2_distclean:
	$(RMTREE) $(zephyr_test2_BUILDDIR)

zephyr_test2_menuconfig: | $(zephyr_test2_BUILDDIR)/build.ninja
	$(zephyr_test2_WEST) build -d $(zephyr_test2_BUILDDIR) -t $(@:zephyr_test2_%=%)

zephyr_test2: | $(zephyr_test2_BUILDDIR)/build.ninja
	$(zephyr_test2_WEST) build -d $(zephyr_test2_BUILDDIR)

#------------------------------------
#
ccblinky_DIR=$(PKGDIR)/cc_blinky
ccblinky_BUILDDIR=$(BUILDDIR2)/cc_blinky
ccblinky_WEST=. $(PYVENVDIR)/bin/activate \
  && . ~/zephyrproject/zephyr/zephyr-env.sh \
  && $(MKDIR) "$(BUILDDIR)/zephyr-cache/.cache" \
  && export XDG_CACHE_HOME="$(BUILDDIR)/zephyr-cache" \
  && export ZEPHYR_TOOLCHAIN_VARIANT=zephyr \
  && export ZEPHYR_SDK_INSTALL_DIR="$(HOME)/zephyr-sdk-1.0.1" \
  && cd $(ccblinky_DIR) \
  && west

ccblinky_defconfig $(ccblinky_BUILDDIR)/build.ninja:
	$(ccblinky_WEST) build -p always -b beagleplay/cc1352p7 -d $(ccblinky_BUILDDIR)

ccblinky_distclean:
	$(RMTREE) $(ccblinky_BUILDDIR)

ccblinky: | $(ccblinky_BUILDDIR)/build.ninja
	$(ccblinky_WEST) build -d $(ccblinky_BUILDDIR)

#------------------------------------
#
mcumgr_DIR=$(PKGDIR2)/mcumgr
mcumgr_BUILDDIR=$(BUILDDIR2)/mcumgr-$(APP_PLATFORM)

mcumgr_GOENV+=CGO_ENABLED=0 GOOS=linux
mcumgr_GOENV_bp+=GOARCH=arm64
mcumgr_GOENV_qemuarm64+=GOARCH=arm64

GENDIR+=$(mcumgr_BUILDDIR)

mcumgr_install: DESTDIR=$(BUILD_SYSROOT)
mcumgr_install: mcumgr
	install -Dm755 $(mcumgr_BUILDDIR)/mcumgr \
	    $(DESTDIR)/bin/mcumgr

$(eval $(call DEF_DESTDEP,mcumgr))

mcumgr: | $(mcumgr_BUILDDIR)
	cd $(mcumgr_DIR) \
	  && $(mcumgr_GOENV) $(mcumgr_GOENV_$(APP_PLATFORM)) \
	    go build \
	        -o $(mcumgr_BUILDDIR)/mcumgr \
	        ./mcumgr

mcumgr_host_install: DESTDIR=$(PROJDIR)/tool
mcumgr_host_install:
	$(MAKE) APP_PLATFORM=ub20 DESTDIR=$(DESTDIR) mcumgr_install

mcumgr_host:
	$(MAKE) APP_PLATFORM=ub20 $(@:mcumgr_host%=mcumgr%)

MCUMGR_HOST_BIN=$(PROJDIR)/tool/bin/mcumgr
$(MCUMGR_HOST_BIN): mcumgr_host_install

#------------------------------------
#
nano33ble_OPENOCD= \
  LD_LIBRARY_PATH=../build/sysroot-ub20/lib timeout -skill 60 ../build/sysroot-ub20/bin/openocd \
    -s ../build/sysroot-ub20/share/openocd/scripts \
    -f interface/ftdi/ft232h-module-swd.cfg \
    -f target/nordic/nrf52.cfg \
    -c 'adapter speed 1000; init; reset halt'

nano33smp_DIR=$(PKGDIR)/nano33ble_smp_svr
nano33smp_BUILDDIR=$(BUILDDIR2)/nano33smp
nano33smp_WEST=. $(zephyr_setenv) \
  && cd $(nano33smp_DIR) \
  && west

nano33smp_defconfig $(nano33smp_BUILDDIR)/build.ninja: | $(zephyr_setenv)
	$(nano33smp_WEST) build -d $(nano33smp_BUILDDIR) -p always -b arduino_nano_33_ble@rev2 \
	    --sysbuild -- -DEXTRA_CONF_FILE=bt.conf -DSB_CONFIG_BOOTLOADER_MCUBOOT=y

nano33smp_flash: | $(nano33smp_BUILDDIR)/build.ninja
	$(nano33ble_OPENOCD) \
      -c 'adapter speed 1000; init; reset halt' \
      -c 'nrf5 mass_erase' \
      -c 'program ../build/nano33ble_smp_svr-qemuarm64/mcuboot/zephyr/zephyr.hex verify' \
      -c 'program ../build/nano33ble_smp_svr-qemuarm64/nano33ble_smp_svr/zephyr/zephyr.signed.hex verify reset exit'

nano33smp_distclean:
	$(RMTREE) $(nano33smp_BUILDDIR)

nano33smp_DESTDIR?=$(PROJDIR)/destdir/nano33ble
GENDIR+=$(nano33smp_DESTDIR)
nano33smp: | $(nano33smp_BUILDDIR)/build.ninja $(nano33smp_DESTDIR)
	$(nano33smp_WEST) build -d $(nano33smp_BUILDDIR)
	cp $(CP_VERBOSE) $(nano33smp_BUILDDIR)/nano33ble_smp_svr/zephyr/zephyr.signed.bin \
	    $(nano33smp_DESTDIR)/nano33smp-signed.bin

#------------------------------------
#
nano33test2_DIR=$(PKGDIR)/nano33ble_test2
nano33test2_BUILDDIR=$(BUILDDIR2)/nano33test2
nano33test2_WEST=. $(zephyr_setenv) \
  && cd $(nano33test2_DIR) \
  && west

nano33test2_defconfig $(nano33test2_BUILDDIR)/build.ninja: | $(zephyr_setenv)
	$(nano33test2_WEST) build -d $(nano33test2_BUILDDIR) \
	    --cmake-only -p always -b arduino_nano_33_ble@rev2 --sysbuild \
	    -- -DEXTRA_CONF_FILE="bt.conf;uart.conf" -DSB_CONFIG_BOOTLOADER_MCUBOOT=y

nano33test2_flash: | $(nano33test2_BUILDDIR)/build.ninja
	$(nano33ble_OPENOCD) \
      -c 'adapter speed 1000; init; reset halt' \
      -c 'nrf5 mass_erase' \
      -c 'program $(nano33test2_BUILDDIR)/mcuboot/zephyr/zephyr.hex verify' \
      -c 'program $(nano33test2_BUILDDIR)/nano33ble_test2/zephyr/zephyr.signed.hex verify reset exit'

# mcumgr flash step
# 1. image upload
# 2. image list
# 3. image test <hash from the step 2 image list>
# 4. reset
# 5. image list to check the new image
# 6. image confirm

nano33test2_MCUMGR=$(MCUMGR_HOST_BIN) --conntype serial \
    --connstring 'dev=/dev/ttyUSB0,baud=115200'

nano33test2_mcumgr_upload: | $(MCUMGR_HOST_BIN)
	$(nano33test2_MCUMGR) image upload $(nano33test2_BUILDDIR)/nano33ble_test2/zephyr/zephyr.signed.bin

nano33test2_mcumgr_list: | $(MCUMGR_HOST_BIN)
	$(nano33test2_MCUMGR) image list

nano33test2_mcumgr_test: TEST_HASH=
nano33test2_mcumgr_test: | $(MCUMGR_HOST_BIN)
	[ -n "$(TEST_HASH)" ] || (echo "TEST_HASH is empty" && false)
	$(nano33test2_MCUMGR) image test $(TEST_HASH)

nano33test2_mcumgr_reset: | $(MCUMGR_HOST_BIN)
	$(nano33test2_MCUMGR) reset

nano33test2_mcumgr_confirm: | $(MCUMGR_HOST_BIN)
	$(nano33test2_MCUMGR) confirm

nano33test2_distclean:
	$(RMTREE) $(nano33test2_BUILDDIR)

nano33test2_DESTDIR?=$(PROJDIR)/destdir/nano33ble

GENDIR+=$(nano33test2_DESTDIR)

nano33test2: | $(nano33test2_BUILDDIR)/build.ninja $(nano33test2_DESTDIR)
	$(nano33test2_WEST) build -d $(nano33test2_BUILDDIR)
	cp $(CP_VERBOSE) $(nano33test2_BUILDDIR)/nano33ble_test2/zephyr/zephyr.signed.bin \
	    $(nano33test2_DESTDIR)/nano33test2-signed.bin


#------------------------------------
#
ncsvenv_DIR=$(PROJDIR)/ncsvenv
.PHONY: ncsvenv
ncsvenv $(ncsvenv_DIR)/bin/activate:
	eval "$$(nrfutil sdk-manager toolchain env --ncs-version v3.4.2 --as-script)" \
	  && export NCS_DIR="$$HOME/ncs/v3.4.2" \
	  && export ZEPHYR_BASE="$$NCS_DIR/zephyr" \
	  && python3 -m venv $(ncsvenv_DIR) \
	  && unset PYTHONHOME PYTHONPATH \
	  && . $(ncsvenv_DIR)/bin/activate \
	  && pip install --upgrade pip \
	  && pip install west \
	      -r ~/ncs/v3.4.2/zephyr/scripts/requirements.txt \
	      -r ~/ncs/v3.4.2/nrf/scripts/requirements.txt \
	      -r ~/ncs/v3.4.2/bootloader/mcuboot/scripts/requirements.txt

ncs_setenv=$(PROJDIR)/build/ncs_setenv.sh
ncs_setenv $(ncs_setenv):
	{ \
	  echo '#!/bin/sh' \
	  && echo 'eval "$$(nrfutil sdk-manager toolchain env --ncs-version v3.4.2 --as-script)"' \
	  && echo 'export NCS_DIR="$$HOME/ncs/v3.4.2"' \
	  && echo 'export ZEPHYR_BASE="$$NCS_DIR/zephyr"' \
	  && echo 'unset PYTHONHOME PYTHONPATH' \
	  && echo '. $(ncsvenv_DIR)/bin/activate' \
	  ; \
	} >$(ncs_setenv)

#------------------------------------
#
nano33ncs2_DIR=$(PKGDIR)/nano33ble_ncs2
nano33ncs2_BUILDDIR=$(BUILDDIR2)/nano33ncs2
nano33ncs2_WEST=. $(ncs_setenv) \
  && cd $(nano33ncs2_DIR) \
  && west

nano33ncs2_defconfig $(nano33ncs2_BUILDDIR)/build.ninja: | $(ncs_setenv)
	$(nano33ncs2_WEST) build -d $(nano33ncs2_BUILDDIR) \
	    --cmake-only -p always -b arduino_nano_33_ble --sysbuild \
	    -- -DEXTRA_CONF_FILE="bt.conf;uart.conf" -DSB_CONFIG_BOOTLOADER_MCUBOOT=y

nano33ncs2_distclean:
	$(RMTREE) $(nano33ncs2_BUILDDIR)

nano33ncs2_DESTDIR?=$(PROJDIR)/destdir/nano33ble

GENDIR+=$(nano33ncs2_DESTDIR)

nano33ncs2: | $(nano33ncs2_BUILDDIR)/build.ninja $(nano33ncs2_DESTDIR)
	$(nano33ncs2_WEST) build -d $(nano33ncs2_BUILDDIR)
	cp $(CP_VERBOSE) $(nano33ncs2_BUILDDIR)/nano33ble_ncs2/zephyr/zephyr.signed.bin \
	    $(nano33ncs2_DESTDIR)/nano33ncs2-signed.bin

nano33ncs2_flash: | $(nano33ncs2_BUILDDIR)/build.ninja
	$(nano33ble_OPENOCD) \
      -c 'adapter speed 1000; init; reset halt' \
      -c 'nrf5 mass_erase' \
      -c 'program $(nano33ncs2_BUILDDIR)/mcuboot/zephyr/zephyr.hex verify' \
      -c 'program $(nano33ncs2_BUILDDIR)/nano33ble_ncs2/zephyr/zephyr.signed.hex verify reset exit'

#------------------------------------
#
ESPIDFENV=. /home/joelai/.espressif/tools/activate_idf_master.sh
ESPIDFPY=$(ESPIDFENV) && idf.py

esp32hci_DIR=$(PKGDIR)/esp32_hci
esp32hci_TARGET?=esp32s3
esp32hci_BUILDDIR=$(BUILDDIR)/esp32_hci-$(esp32hci_TARGET)
esp32hci_IDFPY=$(ESPIDFPY) --project-dir=$(esp32hci_DIR) --build-dir=$(esp32hci_BUILDDIR)

$(addprefix esp32hci_,flash build all monitor menuconfig):
	$(esp32hci_IDFPY) -p /dev/ttyACM0 $(@:esp32hci_%=%)

#------------------------------------
# https://github.com/espressif/esp-usb-bridge.git
#
esp32usbr_DIR=$(PKGDIR)/esp-usb-bridge
esp32usbr_TARGET?=esp32s3
esp32usbr_BUILDDIR=$(BUILDDIR)/esp32_usbr-$(esp32usbr_TARGET)
esp32usbr_IDFPY=$(ESPIDFPY) --project-dir=$(esp32usbr_DIR) --build-dir=$(esp32usbr_BUILDDIR) \
  -DIDF_TARGET=$(esp32usbr_TARGET) -DSDKCONFIG=$(esp32usbr_BUILDDIR)/sdkconfig

$(addprefix esp32usbr_,flash build all monitor menuconfig):
	$(esp32usbr_IDFPY) -p /dev/ttyACM0 $(@:esp32usbr_%=%)

#------------------------------------
#
ccrcp_DIR=$(PKGDIR)/cc_rcp
ccrcp_BUILDDIR=$(BUILDDIR2)/cc_rcp-$(APP_PLATFORM)
ccrcp_WEST=. $(PYVENVDIR)/bin/activate \
  && . ~/zephyrproject/zephyr/zephyr-env.sh \
  && export ZEPHYR_TOOLCHAIN_VARIANT=zephyr \
  && export ZEPHYR_SDK_INSTALL_DIR="$(HOME)/zephyr-sdk-1.0.1" \
  && cd $(ccrcp_DIR) \
  && west

ccrcp_defconfig $(ccrcp_BUILDDIR)/build.ninja:
	$(ccrcp_WEST) build -p always -b beagleplay/cc1352p7 -d $(ccrcp_BUILDDIR) \
	    --extra-dtc-overlay=$(ccrcp_DIR)/algae_bp.overlay

ccrcp_distclean:
	$(RMTREE) $(ccrcp_BUILDDIR)

ccrcp: | $(ccrcp_BUILDDIR)/build.ninja
	$(ccrcp_WEST) build -d $(ccrcp_BUILDDIR)

#------------------------------------
#
lighttpd_DIR?=$(PROJDIR)/package/lighttpd
lighttpd_BUILDDIR?=$(BUILDDIR)/lighttpd-$(APP_BUILD)
lighttpd_MAKE=$(MAKE) -C $(lighttpd_BUILDDIR)

GENDIR+=$(lighttpd_BUILDDIR)

$(lighttpd_DIR)/configure:
	cd $(lighttpd_DIR) && ./autogen.sh

lighttpd_defconfig $(lighttpd_BUILDDIR)/Makefile: | $(lighttpd_BUILDDIR) $(lighttpd_DIR)/configure
	cd $(lighttpd_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(lighttpd_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(lighttpd_ACARGS_$(APP_PLATFORM))

lighttpd_install: DESTDIR=$(BUILD_SYSROOT)
lighttpd_install: | $(lighttpd_BUILDDIR)/Makefile
	$(lighttpd_MAKE) DESTDIR=$(DESTDIR) install

lighttpd: | $(lighttpd_BUILDDIR)/Makefile
	$(lighttpd_MAKE) $(PARALLEL_BUILD)

lighttpd_%: | $(lighttpd_BUILDDIR)/Makefile
	$(lighttpd_MAKE) $(PARALLEL_BUILD) $(@:lighttpd_%=%)

#------------------------------------
#
fcgi2_DIR?=$(PROJDIR)/package/fcgi2
fcgi2_BUILDDIR?=$(BUILDDIR)/fcgi2-$(APP_BUILD)
fcgi2_MAKE=$(MAKE) -C $(fcgi2_BUILDDIR)

GENDIR+=$(fcgi2_BUILDDIR)

$(fcgi2_DIR)/configure:
	cd $(fcgi2_DIR) && ./autogen.sh

fcgi2_defconfig $(fcgi2_BUILDDIR)/Makefile: | $(fcgi2_BUILDDIR) $(fcgi2_DIR)/configure
	cd $(fcgi2_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(fcgi2_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(fcgi2_ACARGS_$(APP_PLATFORM))

fcgi2_install: DESTDIR=$(BUILD_SYSROOT)
fcgi2_install: | $(fcgi2_BUILDDIR)/Makefile
	$(fcgi2_MAKE) DESTDIR=$(DESTDIR) install

fcgi2: | $(fcgi2_BUILDDIR)/Makefile
	$(fcgi2_MAKE) $(PARALLEL_BUILD)

fcgi2_%: | $(fcgi2_BUILDDIR)/Makefile
	$(fcgi2_MAKE) $(PARALLEL_BUILD) $(@:fcgi2_%=%)

#------------------------------------
#
jimtcl_DIR=$(PKGDIR2)/jimtcl
jimtcl_BUILDDIR=$(BUILDDIR2)/jimtcl-$(APP_BUILD)
jimtcl_MAKE=$(MAKE) -C $(jimtcl_BUILDDIR)

GENDIR+=$(jimtcl_BUILDDIR)

jimtcl_defconfig $(jimtcl_BUILDDIR)/Makefile: | $(jimtcl_BUILDDIR)
	cd $(jimtcl_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(jimtcl_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(jimtcl_ACARGS_$(APP_PLATFORM))

jimtcl_install: DESTDIR=$(BUILD_SYSROOT)
jimtcl_install: | $(jimtcl_BUILDDIR)/Makefile
	$(jimtcl_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib,libjimtcl)
endif
ifneq ($(strip $(filter 0,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.pc,$(DESTDIR)/lib/pkgconfig,jimtcl)
endif
	$(call CMD_RM_EMPTYDIR,$(DESTDIR)/lib/pkgconfig)

$(eval $(call DEF_DESTDEP,jimtcl))

jimtcl: | $(jimtcl_BUILDDIR)/Makefile
	$(jimtcl_MAKE) $(PARALLEL_BUILD)

jimtcl_%: | $(jimtcl_BUILDDIR)/Makefile
	$(jimtcl_MAKE) $(PARALLEL_BUILD) $(@:jimtcl_%=%)

#------------------------------------
#
openocd_DEP=jimtcl
# openocd_DEP+=libgpiod
openocd_DIR=$(PKGDIR2)/openocd
openocd_BUILDDIR=$(BUILDDIR2)/openocd-$(APP_BUILD)
openocd_MAKE=$(MAKE) -C $(openocd_BUILDDIR)

# Native builds use system USB libraries, but JimTcl is staged locally.
# Its empty-prefix .pc file needs explicit paths, and libjim.a needs its
# private link dependencies. Keep the system pkg-config search for those.
openocd_ACENV_ub20=PKG_CONFIG_PATH="$(call ENVPATH,$(BUILD_SYSROOT)/lib/pkgconfig $(PKG_CONFIG_PATH))"
openocd_ACARGS_ub20+=JIMTCL_CFLAGS="-I$(BUILD_SYSROOT)/include" \
    JIMTCL_LIBS="-L$(BUILD_SYSROOT)/lib -ljim -lm $(shell pkg-config --libs openssl zlib)"

GENDIR+=$(openocd_BUILDDIR)

$(openocd_DIR)/configure: 
	cd $(dir $(@)) \
	  && for i in $(wildcard $(PROJDIR)/openocd-*.patch); do \
	      patch -p1 $(PATCH_VERBOSE) <$${i}; \
	  done
	cd $(dir $(@)) \
	  && autoreconf -fiv

openocd_defconfig $(openocd_BUILDDIR)/Makefile: | $(openocd_BUILDDIR) $(openocd_DIR)/configure
	cd $(openocd_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) $(openocd_ACENV_$(APP_PLATFORM)) $(openocd_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
		  --enable-bcm2835gpio --enable-am335xgpio \
	      $(openocd_ACARGS_$(APP_PLATFORM))

openocd_install: DESTDIR=$(BUILD_SYSROOT)
openocd_install: | $(openocd_BUILDDIR)/Makefile
	$(openocd_MAKE) DESTDIR=$(DESTDIR) install
ifneq ($(strip $(filter 0 1,$(BUILD_PKGCFG_USAGE))),)
	$(call CMD_RM_FIND,.la,$(DESTDIR)/lib, \
	    libasprintf libgettextlib libgettextpo libgettextsrc libtextstyle)
endif

$(eval $(call DEF_DESTDEP,openocd))

openocd: | $(openocd_BUILDDIR)/Makefile
	$(openocd_MAKE) $(PARALLEL_BUILD)

openocd_%: | $(openocd_BUILDDIR)/Makefile
	$(openocd_MAKE) $(PARALLEL_BUILD) $(@:openocd_%=%)

#------------------------------------
#
admin2_DEP=cjson
admin2_DIR?=$(PROJDIR)/package/admin2
admin2_BUILDDIR?=$(BUILDDIR)/admin2-$(APP_BUILD)
admin2_MAKE=$(MAKE) -C $(admin2_BUILDDIR)

GENDIR+=$(admin2_BUILDDIR)

$(admin2_DIR)/configure: $(admin2_DIR)/configure.ac $(admin2_DIR)/Makefile.am
	cd $(admin2_DIR) \
	  && if [ -x "autogen.sh" ]; then \
	    . autogen.sh; \
	  else \
	    autoreconf -fiv; \
	  fi

admin2_defconfig $(admin2_BUILDDIR)/Makefile: | $(admin2_BUILDDIR) $(admin2_DIR)/configure
	cd $(admin2_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV) \
	      $(admin2_DIR)/configure \
	      --host=$$($(CC) -dumpmachine) --prefix= \
	      CPPFLAGS="-I$(BUILD_SYSROOT)/include" \
	      LDFLAGS="-L$(BUILD_SYSROOT)/lib"

admin2_host:
	$(MAKE) APP_PLATFORM=ub20 admin2

admin2_host_%:
	$(MAKE) APP_PLATFORM=ub20 $(@:admin2_host%=admin2%)

admin2_distclean:
	if [ -d "$(admin2_BUILDDIR)" ]; then \
	  $(RMTREE) $(admin2_BUILDDIR); \
	fi
	cd $(admin2_DIR) \
	  && ./distclean.sh

admin2: $(admin2_BUILDDIR)/Makefile
	$(admin2_MAKE) $(PARALLEL_BUILD)

admin2_%: $(admin2_BUILDDIR)/Makefile
	$(admin2_MAKE) $(PARALLEL_BUILD) $*

#------------------------------------
#
libconfuse_DIR=$(PKGDIR2)/libconfuse
libconfuse_BUILDDIR=$(BUILDDIR)/libconfuse-$(APP_BUILD)
libconfuse_MAKE=$(MAKE) -C $(libconfuse_BUILDDIR)

GENDIR+=$(libconfuse_BUILDDIR)

$(libconfuse_DIR)/configure: | $(libconfuse_DIR)/configure.ac $(libconfuse_DIR)/autogen.sh
	cd $(libconfuse_DIR) && ./autogen.sh

libconfuse_host_install: DESTDIR=$(PROJDIR)/tool
libconfuse_host_install:
	$(MAKE) APP_PLATFORM=ub20 DESTDIR=$(DESTDIR) libconfuse_install

libconfuse_host:
	$(MAKE) APP_PLATFORM=ub20 libconfuse

libconfuse_host_%:
	$(MAKE) APP_PLATFORM=ub20 libconfuse_$(*)

libconfuse_defconfig $(libconfuse_BUILDDIR)/Makefile: | $(libconfuse_DIR)/configure $(libconfuse_BUILDDIR)
	cd $(libconfuse_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV_HOST) $(libconfuse_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(libconfuse_ACARGS_$(APP_PLATFORM))

libconfuse_install: DESTDIR=$(BUILD_SYSROOT)
libconfuse_install: | $(libconfuse_BUILDDIR)/Makefile
	$(libconfuse_MAKE) DESTDIR=$(DESTDIR) $(PARALLEL_BUILD) install

libconfuse: | $(libconfuse_BUILDDIR)/Makefile
	$(libconfuse_MAKE) $(PARALLEL_BUILD)

libconfuse_%: | $(libconfuse_BUILDDIR)/Makefile
	$(libconfuse_MAKE) $(PARALLEL_BUILD) $*

#------------------------------------
#
genimage_DEP=libconfuse
genimage_DIR=$(PKGDIR2)/genimage
genimage_BUILDDIR=$(BUILDDIR)/genimage-$(APP_BUILD)
genimage_MAKE=$(MAKE) -C $(genimage_BUILDDIR)

GENDIR+=$(genimage_BUILDDIR)

$(genimage_DIR)/configure: | $(genimage_DIR)/configure.ac $(genimage_DIR)/autogen.sh
	cd $(genimage_DIR) && ./autogen.sh

genimage_host_install: DESTDIR=$(PROJDIR)/tool
genimage_host_install: 
	$(MAKE) APP_PLATFORM=ub20 DESTDIR=$(DESTDIR) genimage_install

# genimage_host:
# 	$(MAKE) APP_PLATFORM=ub20 genimage

genimage_host $(PROJDIR)/tool/bin/genimage:
	$(MAKE) libconfuse_host_install
	$(MAKE) genimage_host_install

genimage_host_%:
	$(MAKE) APP_PLATFORM=ub20 genimage_$(*)

genimage_defconfig $(genimage_BUILDDIR)/Makefile: | $(genimage_DIR)/configure $(genimage_BUILDDIR)
	cd $(genimage_BUILDDIR) \
	  && $(BUILD_PKGCFG_ENV_HOST) $(genimage_DIR)/configure \
	      --host=`$(CC) -dumpmachine` --prefix= \
	      $(genimage_ACARGS_$(APP_PLATFORM))

genimage_install: DESTDIR=$(PROJDIR)/tool
genimage_install: | $(genimage_BUILDDIR)/Makefile
	$(genimage_MAKE) DESTDIR=$(DESTDIR) $(PARALLEL_BUILD) install

genimage: | $(genimage_BUILDDIR)/Makefile
	$(genimage_MAKE) $(PARALLEL_BUILD)

genimage_%: | $(genimage_BUILDDIR)/Makefile
	$(genimage_MAKE) $(PARALLEL_BUILD) $*

#------------------------------------
#
br2_DIR=$(PKGDIR2)/br2
ifneq ($(strip $(filter bp,$(APP_PLATFORM))),)
br2_EXTDIR=$(PKGDIR)/br2_ext_$(APP_PLATFORM)
endif
br2_DLDIR=$(HOME)/02_dev/pkgs/buildroot-dl
br2_BUILDDIR=$(BUILDDIR2)/br2-$(APP_BUILD)

br2_MAKE=$(MAKE) -C $(br2_DIR) \
	$(br2_EXTDIR:%=BR2_EXTERNAL=%) \
    BR2_DL_DIR=$(br2_DLDIR) $(CLIARGS_VERBOSE:%=V=%) \
    O=$(br2_BUILDDIR)

br2_defconfig-bp=beagleplay_defconfig

GENDIR+=$(br2_BUILDDIR) $(br2_DLDIR)

br2_defconfig $(br2_BUILDDIR)/.config: | $(br2_BUILDDIR) $(br2_DLDIR)
	$(br2_MAKE) $(br2_defconfig-bp)

br2: | $(br2_BUILDDIR)/.config
	$(br2_MAKE) $(PARALLEL_BUILD)

br2_%: | $(br2_BUILDDIR)/.config
	$(br2_MAKE) $(PARALLEL_BUILD) $(@:br2_%=%)

#------------------------------------
# use mod_setenv to set LD_LIBRARY_PATH for cgi
# DESTDIR=`pwd`/build/sysroot-ub20 LD_LIBRARY_PATH=`pwd`/build/sysroot-ub20/lib `pwd`/build/sysroot-ub20/sbin/lighttpd -m `pwd`/build/sysroot-ub20/lib -f `pwd`/build/sysroot-ub20/etc/lighttpd.conf -D
#
testsite2_DIR=$(PROJDIR)/package/testsite2
testsite2_MAKE=$(MAKE) \
    $(foreach i,PROJDIR DESTDIR CROSS_COMPILE,$(i)="$($(i))") \
	-C $(testsite2_DIR)

testsite2_install: DESTDIR=$(BUILD_SYSROOT)
testsite2_install:
	$(testsite2_MAKE) install

#------------------------------------
# $(eval call HOSTAPP1,dummy1,$(PROJDIR)/package/dummy1)
#
define SIMPLE_APP1
$(1)_DIR=$(or $(2),$(firstword $(wildcard $(PKGDIR)/$(1) $(PKGDIR2)/$(1))))
$(1)_MAKE=$$(MAKE) $(foreach var, \
    PROJDIR CROSS_COMPILE APP_BUILD APP_PLATFORM APP_ATTR BUILD_SYSROOT \
    TOOLCHAIN_SYSROOT BUILD_STAGINGROOT, \
    $(var)="$$($(var))") -C $$($(1)_DIR)

$(1):
	$$($(1)_MAKE)

$(1)_%:
	$$($(1)_MAKE) $$(@:$(1)_%=%)
# enf of SIMPLE_APP1
endef

define SIMPLE_APP2
$(call SIMPLE_APP1,$(1),$(2),$(3),$(4))
$(1)_host:
	$$(MAKE) APP_PLATFORM=ub20 $(1)

# end of SIMPLE_APP2
endef

$(eval $(call SIMPLE_APP2,dummy1))

tester1_DEP+=zlib libnl x264 live555 wpasup libgpiod
$(eval $(call SIMPLE_APP2,tester1))

$(eval $(call SIMPLE_APP2,cltest2))

#------------------------------------
#
dist_DIR=$(PROJDIR)/destdir

CMD_RSYNC_PREBUILT=$(if $(2),,$(error "CMD_RSYNC_PREBUILT invalid argument")) \
    $(if $(strip $(wildcard $(2))), \
      rsync -a $(RSYNC_VERBOSE) -I $(wildcard $(2)) $(1))

CMD_GENROOT_EXT4=$(if $(2),,$(error "CMD_GENROOT_EXT4 invalid argument")) \
  $(RMTREE) $(2) \
    && truncate -s $(or $(3),700M) $(2) \
    && fakeroot mkfs.ext4 -F -d $(1) $(2)

CMD_SHRINK_EXT4=$(if $(1),,$(error "CMD_SHRINK_EXT4 invalid argument")) \
  e2fsck -fy $(1) \
    && org_size=$$(stat -c %s $(1)) \
    && echo "step1 img" && LC_ALL=C dumpe2fs -h $(1) 2>/dev/null | tee build/abc1.txt \
    && resize2fs -M $(1) \
    && echo "step2 img" && LC_ALL=C dumpe2fs -h $(1) 2>/dev/null | tee build/abc2.txt \
    && blocks=$$(LC_ALL=C dumpe2fs -h $(1) 2>/dev/null \
      | awk '/^Block count:/ {print $$3}') \
    && block_size=$$(LC_ALL=C dumpe2fs -h $(1) 2>/dev/null \
      | awk '/^Block size:/ {print $$3}') \
    && shrink_size=$$((blocks * block_size)) \
    && truncate -s "$$shrink_size" $(1) \
    && echo "step3 img" && LC_ALL=C dumpe2fs -h $(1) 2>/dev/null | tee build/abc3.txt \
    && shrunk_size=$$(stat -c %s $(1)) \
    && echo "Shrunk $(1) from $$org_size to $$shrunk_size ($$shrink_size) bytes"

CMD_VFATIMG_CREATE=$(if $(1),,$(error "CMD_VFATIMG_CREATE invalid argument")) \
  $(RMTREE) $(2) \
    && truncate -s $(or $(2),250M) $(1) \
	&& mkfs.vfat -n BOOT $(1)

CMD_VFATIMG_ADD=$(if $(2),,$(error "CMD_VFATIMG_ADD invalid argument")) \
  mcopy -i $(1) $(2) ::

# dist_partdisk_phase1: DIST_PARTDISK_PHASE1_IMG=partdisk
# dist_partdisk_phase1:
# 	truncate -s 1G $(DIST_PARTDISK_PHASE1_IMG)
# 	{ echo "label:gpt"; \
# 	echo "size=50MiB,type=uefi,name=\"esp\""; \
# 	echo "size=400MiB,type=linux,name=\"rootfs1\""; \
# 	echo "size=400MiB,type=linux,name=\"rootfs2\""; \
# 	echo "size=+,type=linux,name=\"persist\""; } \
# 	  >$(@).script
# 	<$(@).script fakeroot sfdisk --no-reread --no-tell-kernel $(DIST_PARTDISK_PHASE1_IMG)
# 	sfdisk -d $(DIST_PARTDISK_PHASE1_IMG)

ifneq ($(strip $(filter coreutils,$(APP_ATTR))),)
dist_rootfs_phase1_pkg+=coreutils
endif
ifneq ($(strip $(filter wl18xx,$(APP_ATTR))),)
dist_rootfs_phase1_pkg+=wl18xx
endif
ifneq ($(strip $(filter systemd,$(APP_ATTR))),)
dist_rootfs_phase1_pkg+=systemd
endif

# dist_rootfs_phase1_pkg+=libdrm mesa3d mosquitto openocd openssh

# dist_rootfs_phase1_pkg+=glib

dist_rootfs2: DESTDIR=$(BUILD_SYSROOT2)
dist_rootfs2:
#	$(MAKE) DESTDIR=$(DESTDIR) $(addsuffix _destdep_install, \
#	    dbus cpython)
	# Resolve build dependencies from the same sysroot used for installation.
	$(MAKE) BUILD_SYSROOT=$(DESTDIR) DESTDIR=$(DESTDIR) $(addsuffix _destdep_install, \
	    systemd bluez)

dist_rootfs_phase1: DESTDIR=$(dist_DIR)/rootfs
dist_rootfs_phase1:
# build package and install to sysroot
	$(MAKE) uboot_envtools
	for i in dev lib/firmware media proc root sys tmp var/run; do \
	  [ -d "$(DESTDIR)/$${i}" ] || $(MKDIR) "$(DESTDIR)/$${i}"; \
	done
	$(MAKE) busybox_destdep_install
# install standalone package after busybox command
	$(MAKE) $(addsuffix _destdep_install, \
	    tmux mmcutils mtdutils wpasup jsonc \
	    $(dist_rootfs_phase1_pkg))

dist_rootfs_phase2: DESTDIR=$(dist_DIR)/rootfs
dist_rootfs_phase2:
# install prebuilt to rootfs
	for i in dev lib/firmware media proc root sys tmp var/run; do \
	  [ -d "$(DESTDIR)/$${i}" ] || $(MKDIR) "$(DESTDIR)/$${i}"; \
	done
# risk toolchain sysroot may overwrite standalone library
	$(call CMD_RSYNC_TOOLCHAIN_SYSROOT,$(DESTDIR)/)
	$(call CMD_RSYNC_PREBUILT,$(DESTDIR)/,$(PROJDIR)/prebuilt/common/*)
	$(call CMD_RSYNC_PREBUILT,$(DESTDIR)/,$(PROJDIR)/prebuilt/$(APP_PLATFORM)/common/*)
ifneq ($(strip $(filter gdbserver,$(APP_ATTR))),)
	cp $(CP_VERBOSE) $(TOOLCHAIN_SYSROOT)/usr/bin/gdbserver $(DESTDIR)/sbin/
endif
	rsync -L $(RSYNC_VERBOSE) $$(find $(DESTDIR)/etc/skel/ -maxdepth 1 -type f) \
		$(DESTDIR)/root/
	[ ! -f $(DESTDIR)/root/.exrc ] || chmod 0700 $(DESTDIR)/root/.exrc
	rsync -a $(RSYNC_VERBOSE) $(wlregdb_DIR)/regulatory.db \
	    $(wlregdb_DIR)/regulatory.db.p7s \
	    $(DESTDIR)/lib/firmware/
	ln -sfn $(LN_VERBOSE) /var/run/udhcpc/resolv.conf $(DESTDIR)/etc/resolv.conf
	ln -sfn $(LN_VERBOSE) /var/run/ld.so.cache $(DESTDIR)/etc/ld.so.cache
	rsync -L $(RSYNC_VERBOSE) $(PROJDIR)/builder/devsync.sh $(DESTDIR)/root/
	{ $(foreach var,APP_PLATFORM APP_ATTR, \
	    echo "$(var)=$($(var))";) \
	} >$(DESTDIR)/etc/algae.conf

dist-qemuarm64_phase1:
	$(MAKE) uboot linux $(kernelrelease) linux_modules linux_dtbs
	$(MAKE) INSTALL_HDR_PATH=$(BUILD_SYSROOT) linux_headers_install
	$(RMTREE) $(BUILD_SYSROOT)/lib/modules
	$(MAKE) INSTALL_MOD_PATH=$(BUILD_SYSROOT) linux_modules_install
	$(MAKE) dist_rootfs_phase1

dist-qemuarm64_initramfs: initramfs_DIR=$(BUILD)/initramfs-$(APP_PLATFORM)
dist-qemuarm64_initramfs: initramfs_devlist=$(BUILD)/initramfs-devlist-$(APP_PLATFORM)
dist-qemuarm64_initramfs: | $(dist_DIR)/$(APP_PLATFORM)/boot
	$(RMTREE) $(initramfs_DIR)
	for i in bin boot dev proc root mnt sbin sys var; do \
	  mkdir -p $(initramfs_DIR)/$i; \
	done
	{ : \
	  && echo "dir /dev 0755 0 0" \
	  && echo "nod /dev/console 0600 0 0 c 5 1" \
	  && file /init initramfs/init.sh 755 0 0
	} >$(initramfs_devlist)
	linux_initramfs_SRC?=$(BUILDDIR)/devlist
	linux_initramfs:
		cd $(linux_BUILDDIR) && \
		bash $(PKGDIR)/linux/scripts/gen_initramfs_list.sh \
			-o $(DESTDIR)/initramfs.cpio.gz $(linux_initramfs_SRC)

dist-qemuarm64_phase2: | $(dist_DIR)/$(APP_PLATFORM)/boot
dist-qemuarm64_phase2: | $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib
ifeq (1,1)
	$(MAKE) DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/boot ubootenv
	rsync -L $(RSYNC_VERBOSE) $(uboot_BUILDDIR)/u-boot.bin \
	    $(linux_BUILDDIR)/arch/arm64/boot/Image.gz \
	    $(linux_BUILDDIR)/arch/arm64/boot/Image \
	    $(linux_BUILDDIR)/vmlinux \
	    $(dist_DIR)/$(APP_PLATFORM)/boot/
	$(RMTREE) $(BUILD_SYSROOT)/lib/modules
	$(MAKE) INSTALL_MOD_PATH=$(BUILD_SYSROOT) linux_modules_install
	rsync -a $(RSYNC_VERBOSE) $(BUILD_SYSROOT)/* \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/
	$(RMTREE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/include \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/*.a \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64/*.a
	$(busybox_DIR)/examples/depmod.pl \
	    -b "$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/modules/$$(cat $(kernelrelease))" \
	    -F $(linux_BUILDDIR)/System.map
endif
	. $(PYVENVDIR)/bin/activate && python3 builder/elfstrip.py \
	      $(ELFSTRIP_VERBOSE) \
	      -l $(BUILDDIR)/elfstrip.log \
	      --strip=$(TOOLCHAIN_PATH)/bin/$(STRIP) \
	      --bound=$(dist_DIR)/$(APP_PLATFORM)/rootfs \
	      $(dist_DIR)/$(APP_PLATFORM)/rootfs
	$(MAKE) DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/rootfs dist_rootfs_phase2

GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/boot
GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib

dist-qemuarm64_phase3: | $(dist_DIR)/$(APP_PLATFORM)/boot
dist-qemuarm64_phase3: | $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib
# 	mv $(MV_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64/* $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/
	rsync -a $(RSYNC_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64/* \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/
	$(RMTREE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64
	ln -sf $(LN_VERBOSE) lib $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64
	$(call CMD_GENROOT_EXT4,$(dist_DIR)/$(APP_PLATFORM)/rootfs, \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs.img)
	$(call CMD_SHRINK_EXT4,$(dist_DIR)/$(APP_PLATFORM)/rootfs.img, \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs)

dist-qemuarm64_locale:
	$(RMTREE) $(locale_BUILDDIR)*
	$(MAKE) DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/rootfs locale_destdep_install
	# $(MAKE) dist-qemuarm64_phase2
	$(MAKE) dist-qemuarm64_phase3

dist-qemuarm64:
	$(MAKE) dist-qemuarm64_phase1
	$(MAKE) dist-qemuarm64_phase2
	$(MAKE) dist-qemuarm64_phase3

dist_DTINCDIR+=$(linux_DIR)/scripts/dtc/include-prefixes
ifneq ($(strip $(filter bp,$(APP_PLATFORM))),)
dist_DTINCDIR+=$(linux_DIR)/arch/arm64/boot/dts/ti
endif

ifeq ("$(strip $(filter bp,$(APP_ATTR)))_$(strip $(filter bb_linux,$(APP_ATTR_bp)))","bp_bb_linux")
dts_bp=$(or $(wildcard linux-bb-bp.dts))
endif
dts_$(APP_PLATFORM)?=linux-$(APP_PLATFORM).dts

dist-bp_dtb: DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/boot
dist-bp_dtb: DTBFILE=k3-am625-beagleplay.dtb
dist-bp_dtb:
	if [ -f "$(dts_$(APP_PLATFORM))" ]; then \
	  $(call CMD_CPPDTS) $(addprefix -I,$(dist_DTINCDIR)) \
	      -o $(BUILDDIR)/linux-$(APP_PLATFORM).dts $(dts_$(APP_PLATFORM)) \
	  && $(call CMD_DTC2) $(addprefix -i,$(dist_DTINCDIR)) \
	      -o $(DESTDIR)/$(DTBFILE) $(BUILDDIR)/linux-$(APP_PLATFORM).dts; \
	else \
	  $(MAKE) linux_dtbs \
	    && rsync -L $(linux_BUILDDIR)/arch/arm64/boot/dts/ti/k3-am625-beagleplay.dtb \
		    $(DESTDIR)/$(DTBFILE); \
	fi
	dtc -I dtb -O dts $(DTC_LINUX_WNO) $(DESTDIR)/$(DTBFILE) \
	    > $(BUILDDIR)/$(DTBFILE:%.dtb=%).dts

CMD_DTBO=$(call CMD_CPPDTS) $(addprefix -I,$(dist_DTINCDIR)) \
    -o $(BUILDDIR)/$(notdir $(1:%.dtso=%)).dtso $(1) \
  && $(call CMD_DTC2) $(addprefix -i,$(dist_DTINCDIR)) \
    -o $(DESTDIR)/$(notdir $(1:%.dtso=%)).dtbo $(BUILDDIR)/$(notdir $(1:%.dtso=%)).dtso \
  && dtc -I dtb -O dts $(DTC_LINUX_WNO) \
    -o $(BUILDDIR)/$(notdir $(1:%.dtso=%))-dis.dtso $(DESTDIR)/$(notdir $(1:%.dtso=%)).dtbo

dist-bp_dtbo: DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/boot
dist-bp_dtbo:
	$(call CMD_DTBO,k3-am625-beagleplay-csi2-imx219.dtso)

# dist_bp_phase1_pkg+=libdrm
dist_bp_phase1_pkg+=libgpiod
dist_bp_phase1_pkg+=v4lutils

dist-bp_phase1_boot:
# build all package
	$(MAKE) atf optee linux uboot $(kernelrelease)
	$(MAKE) linux_modules linux_dtbs

dist-bp_phase1:
# build all package
	$(MAKE) dist-bp_phase1_boot
	$(MAKE) INSTALL_HDR_PATH=$(BUILD_SYSROOT) linux_headers_install
	$(MAKE) $(addsuffix _destdep_install, \
		$(dist_bp_phase1_pkg))
	$(MAKE) dist_rootfs_phase1

dist-bp_bootpart: bootpart_prefix=$(dist_DIR)/$(APP_PLATFORM)/boot
dist-bp_bootpart: | $(PROJDIR)/tool/bin/genimage
	$(call CMD_VFATIMG_CREATE,$(bootpart_prefix)_sd.img)
	$(call CMD_VFATIMG_ADD,$(bootpart_prefix)_sd.img,$(dist_DIR)/$(APP_PLATFORM)/boot/*)
	$(call CMD_VFATIMG_ADD,$(bootpart_prefix)_sd.img,$(dist_DIR)/$(APP_PLATFORM)/boot_sd/*)
	mdir -a -/ -i $(bootpart_prefix)_sd.img
	$(call CMD_VFATIMG_CREATE,$(bootpart_prefix)_emmc.img)
	$(call CMD_VFATIMG_ADD,$(bootpart_prefix)_emmc.img,$(dist_DIR)/$(APP_PLATFORM)/boot/*)
	$(call CMD_VFATIMG_ADD,$(bootpart_prefix)_emmc.img,$(dist_DIR)/$(APP_PLATFORM)/boot_emmc/*)
	mdir -a -/ -i $(bootpart_prefix)_emmc.img

# dist-bp_itb_loadaddr=0x82000000
# dist-bp_itb_fdtaddr=0x88000000
dist-bp_itb_loadaddr=$(shell $(call CMD_SED_KEYVAL1,loadaddr) ubootenv-bp-a53.txt)
dist-bp_itb_fdtaddr=$(shell $(call CMD_SED_KEYVAL1,fdtaddr) ubootenv-bp-a53.txt)
# $(info dist-bp_itb_loadaddr: $(dist-bp_itb_loadaddr))
# $(info dist-bp_itb_fdtaddr: $(dist-bp_itb_fdtaddr))

dist-bp_mkimage_dtcargs+=-I dts -O dtb -p 500
dist-bp_mkimage_dtcargs+=-Wno-unit_address_vs_reg

dist-bp_phase2_dtb: | $(dist_DIR)/$(APP_PLATFORM)/boot
	# rsync -L $(RSYNC_VERBOSE) $(linux_BUILDDIR)/arch/arm64/boot/dts/ti/k3-am625-beagleplay.dtb \
	#     $(dist_DIR)/$(APP_PLATFORM)/boot/
	$(MAKE) DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/boot dist-bp_dtb dist-bp_dtbo

dist-bp_phase2_boot: | $(dist_DIR)/$(APP_PLATFORM)/boot
dist-bp_phase2_boot: | $(dist_DIR)/$(APP_PLATFORM)/boot_sd
dist-bp_phase2_boot: | $(dist_DIR)/$(APP_PLATFORM)/boot_emmc
dist-bp_phase2_boot: dist-bp_phase2_dtb
	$(MAKE) DESTDIR=$(BUILDDIR) ubootenv
	### serve sbl
	rsync -L $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-r5)/tiboot3-am62x-gp-evm.bin \
	    $(dist_DIR)/$(APP_PLATFORM)/boot/tiboot3.bin
	### serve uboot boot from sdcard
	rsync -L $(RSYNC_VERBOSE) $(BUILDDIR)/uboot-bp-a53.env \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_sd/uboot.env
	rsync -L $(RSYNC_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/boot_sd/uboot.env \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_sd/uboot-redund.env
	rsync -L $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-a53)/tispl.bin_unsigned \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_sd/tispl.bin
	rsync -L $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-a53)/u-boot.img_unsigned \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_sd/u-boot.img
	### serve uboot boot from emmc
	rsync -L $(RSYNC_VERBOSE) $(BUILDDIR)/uboot-bp-a53-emmc.env \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_emmc/uboot.env
	rsync -L $(RSYNC_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/boot_emmc/uboot.env \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_emmc/uboot-redund.env
	rsync -L $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-a53-emmc)/tispl.bin_unsigned \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_emmc/tispl.bin
	rsync -L $(RSYNC_VERBOSE) $(call uboot_BUILDDIR,bp-a53-emmc)/u-boot.img_unsigned \
	    $(dist_DIR)/$(APP_PLATFORM)/boot_emmc/u-boot.img
	### serve kernel image
	rsync -L $(RSYNC_VERBOSE) $(linux_BUILDDIR)/arch/arm64/boot/Image \
	    $(linux_BUILDDIR)/arch/arm64/boot/Image.gz \
	    $(dist_DIR)/$(APP_PLATFORM)/boot/
# 	$(MAKE) dist-bp_phase2_dtb
	### serve uboot fit image
	sed \
	  -e "s/\$$\$$(KERNEL_DATA_FILE)/$(subst /,\/,$(linux_BUILDDIR)/arch/arm64/boot/Image)/g" \
	  -e "s/\$$\$$(KERNEL_DATA_COMPRESSION)/none/g" \
	  -e "s/\$$\$$(KERNEL_LOAD_ADDR)/$(dist-bp_itb_loadaddr)/g" \
	  -e "s/\$$\$$(KERNEL_ENTRY_ADDR)/$(dist-bp_itb_loadaddr)/g" \
	  -e "s/\$$\$$(FDT_DATA_FILE)/$(subst /,\/,$(dist_DIR)/$(APP_PLATFORM)/boot/k3-am625-beagleplay.dtb)/g" \
	  -e "s/\$$\$$(FDT_IMX219_DATA_FILE)/$(subst /,\/,$(dist_DIR)/$(APP_PLATFORM)/boot/k3-am625-beagleplay-csi2-imx219.dtbo)/g" \
	  -e "s/\$$\$$(FDT_LOAD_ADDR)/$(dist-bp_itb_fdtaddr)/g" \
	  -e "s/\$$\$$(SIGNATURE_KEY_NAME)/$(ubsignkey)/g" \
	  $(PROJDIR)/uboot_fit-$(APP_PLATFORM).its | tee $(dist_DIR)/$(APP_PLATFORM)/boot/linux.its
	$(PROJDIR)/tool/bin/mkimage $(if $(dist-bp_mkimage_dtcargs),-D "$(dist-bp_mkimage_dtcargs)") \
	  -f $(dist_DIR)/$(APP_PLATFORM)/boot/linux.its \
	  $(dist_DIR)/$(APP_PLATFORM)/boot/linux.itb

dist-bp_phase2: | $(dist_DIR)/$(APP_PLATFORM)/boot
dist-bp_phase2: | $(dist_DIR)/$(APP_PLATFORM)/boot_sd
dist-bp_phase2: | $(dist_DIR)/$(APP_PLATFORM)/boot_emmc
dist-bp_phase2: | $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/firmware/powervr
dist-bp_phase2: | $(dist_DIR)/$(APP_PLATFORM)/rootfs/root
	$(MAKE) dist-bp_phase2_boot
	### serve rootfs
	rsync -a $(RSYNC_VERBOSE) $(BUILD_SYSROOT)/* \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/
	$(RMTREE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/include \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/*.a \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib64/*.a \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/usr/lib/*.a \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/usr/lib64/*.a
	### serve kmod
	$(RMTREE) $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/modules
	$(MAKE) INSTALL_MOD_PATH=$(dist_DIR)/$(APP_PLATFORM)/rootfs linux_modules_install
ifneq ($(strip $(filter powervr,$(APP_ATTR))),)
	rsync -a $(RSYNC_VERBOSE) $(ti-linux-fw_DIR)/powervr/rogue_33.15.11.3_v1.fw \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/firmware/powervr/
endif
	$(busybox_DIR)/examples/depmod.pl \
	    -b "$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/modules/$$(cat $(kernelrelease))" \
	    -F $(linux_BUILDDIR)/System.map
	$(PYVENVDIR)/bin/python3 builder/elfstrip.py $(ELFSTRIP_VERBOSE) \
	      -l $(BUILDDIR)/elfstrip.log \
	      --strip=$(TOOLCHAIN_PATH)/bin/$(STRIP) \
		  --bound=$(dist_DIR)/$(APP_PLATFORM)/rootfs \
		  --exclude="$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/firmware/*" \
	      $(dist_DIR)/$(APP_PLATFORM)/rootfs
	$(MAKE) DESTDIR=$(dist_DIR)/$(APP_PLATFORM)/rootfs dist_rootfs_phase2

dist-bp_depmod:
	$(busybox_DIR)/examples/depmod.pl \
	    -b "$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/modules/$$(cat $(kernelrelease))" \
		$(if $(filter 1,$(CLIARGS_VERBOSE)),-v) \
	    -F $(linux_BUILDDIR)/System.map

GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/boot
GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/boot_sd
GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/boot_emmc
GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/rootfs/lib/firmware/powervr
GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/rootfs/root

dist-bp_phase3:
	$(call CMD_GENROOT_EXT4,$(dist_DIR)/$(APP_PLATFORM)/rootfs, \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs.img, 700M)
	$(call CMD_SHRINK_EXT4,$(dist_DIR)/$(APP_PLATFORM)/rootfs.img, \
	    $(dist_DIR)/$(APP_PLATFORM)/rootfs)
	### genimage
	$(RMTREE) $(BUILDDIR)/genimage_work
	for i in root input output; do \
	  $(MKDIR) $(BUILDDIR)/genimage_work/$$i; \
	done
	ln -sfn $(LN_VERBOSE) $(PROJDIR)/builder/genimage_bp.cfg \
	  $(BUILDDIR)/genimage_work/genimage.cfg
	ln -sfn $(LN_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/boot/tiboot3.bin \
	  $(dist_DIR)/$(APP_PLATFORM)/boot_sd/tispl.bin \
	  $(dist_DIR)/$(APP_PLATFORM)/boot_sd/u-boot.img \
	  $(dist_DIR)/$(APP_PLATFORM)/boot_sd/uboot.env \
	  $(dist_DIR)/$(APP_PLATFORM)/boot_sd/uboot-redund.env \
	  $(dist_DIR)/$(APP_PLATFORM)/boot/Image.gz \
	  $(dist_DIR)/$(APP_PLATFORM)/boot/k3-am625-beagleplay.dtb \
	  $(dist_DIR)/$(APP_PLATFORM)/boot/k3-am625-beagleplay-csi2-imx219.dtbo \
	  $(dist_DIR)/$(APP_PLATFORM)/boot/linux.itb \
	  $(BUILDDIR)/genimage_work/
	ln -sfn $(LN_VERBOSE) $(dist_DIR)/$(APP_PLATFORM)/rootfs.img \
	  $(BUILDDIR)/genimage_work/rootfs.ext4
	genimage \
	  --rootpath $(BUILDDIR)/genimage_work/root \
	  --tmppath $(BUILDDIR)/genimage_work/tmp \
	  --inputpath $(BUILDDIR)/genimage_work \
	  --outputpath $(dist_DIR)/$(APP_PLATFORM) \
	  --config $(BUILDDIR)/genimage_work/genimage.cfg
# 	$(RMTREE) $(BUILDDIR)/genimage_work

GENDIR+=$(dist_DIR)/$(APP_PLATFORM)/rootfs

dist-bp:
	$(MAKE) dist-bp_phase1
	$(MAKE) dist-bp_phase2
	$(MAKE) dist-bp_phase3

SDBOOT_DIR=$(firstword $(wildcard /media/$(USER)/BOOT) /dev/null)
SDROOT_DIR=$(firstword $(wildcard /media/$(USER)/rootfs) /dev/null)

CMD_DIST_SDBOOT=rsync -a $$(realpath --relative-to=$(PWD) $(dist_DIR)/$(APP_PLATFORM)/boot)/* \
    $$(realpath --relative-to=$(PWD) $(dist_DIR)/$(APP_PLATFORM)/boot_sd)/* \
	$(SDBOOT_DIR)/
CMD_DIST_SDROOT=dd if=$$(realpath --relative-to=$(PWD) $(dist_DIR)/$(APP_PLATFORM))/rootfs.img \
    of=/dev/sddx bs=4M conv=fdatasync status=progress iflag=nonblock oflag=nonblock
dist-bp_sd:
	$(CMD_DIST_SDBOOT)
	@echo "Try following commands"
	@echo "umount /dev/sddx"
	@echo "$(CMD_DIST_SDROOT)"

#------------------------------------
#
dist:
	$(MAKE) dist-$(APP_PLATFORM)

dist_%:
	$(MAKE) dist-$(APP_PLATFORM)_$(@:dist_%=%)

memo_git:
	@for i in $(linux_DIR) $(ti-linux-fw_DIR) $(uboot_DIR) $(optee_DIR) \
	    $(atfa_DIR) $(busybox_DIR) \
	    ; do \
	  if [ -d "$${i}/.git" ]; then \
	    echo -n "$$(basename $$i): " && \
	    cd $$i && git rev-parse HEAD; \
	  else \
	    echo -n "$$(basename $$i): unknown upstream"; \
	  fi; \
	done

#------------------------------------
#
distclean:
	$(RMTREE) $(BUILDDIR) $(BUILDDIR2) $(dist_DIR)


#------------------------------------
#
pyvenv $(PYVENVDIR):
	python3 -m venv $(PYVENVDIR)
	. $(PYVENVDIR)/bin/activate \
	  && pip3 install $(sort $(GENPYVENV)) -r requirements.txt

ENVSH_VAR+=PROJDIR BUILDDIR PKGDIR PKGDIR2 BUILDDIR2 APP_BUILD
ENVSH_VAR+=TOOLCHAIN_PATH CROSS_COMPILE TOOLCHAIN_SYSROOT BUILD_SYSROOT
ENVSH_VAR+=PYVENVDIR
ENVSH?=env.sh

.PHONY: $(ENVSH)

$(ENVSH):
	{ \
	  echo "do_setenv () {" \
	    && $(foreach i,$(ENVSH_VAR),echo "  $i=$($i)" &&) true \
	    && echo "}" \
		&& echo "if ! command -v $(CC) >/dev/null 2>&1; then" \
		&& echo "  do_setenv" \
		&& echo "  export PATH=\$${TOOLCHAIN_PATH}/bin:\$$PATH" \
		&& echo "fi" \
		&& true; \
	} >$@

#------------------------------------
#
$(sort $(GENDIR)):
	$(MKDIR) $@

exec:
	@exec $(EXEC_CMD)

print_%:
	@echo "$($*)"

.PHONY: always
always:; # always build

#------------------------------------
#------------------------------------
#------------------------------------
#
