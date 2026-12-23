.DEFAULT_GOAL := help
PROJDIR := $(CURDIR)
platform_origin := $(origin APP_PLATFORM)
override APP_PLATFORM := $(APP_PLATFORM)
SITE_FILE ?= $(PROJDIR)/site.mk
-include $(SITE_FILE)

# Local development sources and builder state.
PKGDIR ?= $(PROJDIR)/package
BUILDDIR ?= $(PROJDIR)/build-v2

# Sibling components and their default package workspaces.
PKGDIR2 ?= $(abspath $(PROJDIR)/..)
BUILDDIR2 ?= $(abspath $(PROJDIR)/../build-v2)

OUTPUT_DIR ?= $(BUILDDIR)/output
AARCH64_TOOLCHAIN_PATH ?= $(PROJDIR)/tool/gcc-aarch64
ifneq ($(APP_PLATFORM),)
ifneq ($(APP_PLATFORM),ub20)
CROSS_COMPILE ?= $(AARCH64_TOOLCHAIN_PATH)/bin/aarch64-linux-gnu-
endif
endif
APP_ATTR ?= $(APP_ATTR_$(APP_PLATFORM))
work = $(BUILDDIR2)/$(if $(APP_PLATFORM),$(APP_PLATFORM)/primary/work,upstream)
include buildsys/packages/*.mk

roles := $(if $(APP_PLATFORM),$(addsuffix @primary,$(packages)))
names := $(packages) $(roles)
installs := $(addsuffix @install,$(names))
unknown := $(filter-out help config $(names) $(installs),$(MAKECMDGOALS))
ifneq ($(unknown),)
$(error Unsupported goal or role $(unknown). Explicit roles require APP_PLATFORM)
endif
ifneq ($(filter $(installs),$(MAKECMDGOALS)),)
ifneq ($(origin DESTDIR),command line)
$(error @install requires command-line DESTDIR)
endif
ifeq ($(strip $(DESTDIR)),)
$(error Empty DESTDIR)
endif
endif

# Keep caller assignments out of upstream recursive Make invocations.
override MAKEOVERRIDES :=
export BUILD_MAKE := $(MAKE)
export BUILD_PACKAGES := $(packages)
settings := busybox_CONFIG APP_PLATFORM APP_ATTR PKGDIR PKGDIR2 BUILDDIR BUILDDIR2 OUTPUT_DIR AARCH64_TOOLCHAIN_PATH CROSS_COMPILE $(foreach p,$(packages),$(p)_DIR $(p)_BUILDDIR)
export $(settings) DESTDIR
.PHONY: help config $(names) $(installs)
help:
	@echo 'make -f Makefile.buildsys [APP_PLATFORM=ub20|qemuarm64|bp] $(packages)'
	@echo 'Use config to inspect paths or PACKAGE@install DESTDIR=path to install.'
config:
	@$(foreach v,$(settings),$(info $(v)=$($(v)) [$(if $(filter APP_PLATFORM,$(v)),$(platform_origin),$(origin $(v)))])):

.SECONDEXPANSION:
$(roles) $(installs): %: $$(firstword $$(subst @, ,$$@))
selected := $(foreach p,$(packages),$(if $(filter $(p) $(p)@%,$(MAKECMDGOALS)),--selected $(p)))
action = $(if $(filter $@@install $@@primary@install,$(MAKECMDGOALS)),install)
# Enable jobserver inheritance only for real builds. A recursive command
# marked with + would otherwise execute even during a dry run.
ifneq ($(strip $(foreach flag,n t q,$(findstring $(flag),$(firstword -$(MAKEFLAGS))))),)
$(packages):
	@python3 buildsys/run.py $@ $(action) $(selected)
else
$(packages):
	+@python3 buildsys/run.py $@ $(action) $(selected)
endif
