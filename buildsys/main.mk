.DEFAULT_GOAL := help
PROJDIR := $(CURDIR)
SITE_FILE ?= $(PROJDIR)/site.mk
-include $(SITE_FILE)
platform_origin := $(origin APP_PLATFORM)

# Local development sources and builder state.
PKGDIR ?= $(PROJDIR)/package
BUILDDIR ?= $(PROJDIR)/build-v2

# Sibling components and their default package workspaces.
PKGDIR2 ?= $(abspath $(PROJDIR)/..)
BUILDDIR2 ?= $(abspath $(PROJDIR)/../build-v2)

OUTPUT_DIR ?= $(BUILDDIR)/output
PROJECT_FILE ?= $(PROJDIR)/project.json
include buildsys/platforms/*.mk
include buildsys/toolchains/*.mk
ifneq ($(APP_PLATFORM),)
APP_ATTR ?= $(APP_ATTR_$(APP_PLATFORM))
TOOLCHAIN := $($(APP_PLATFORM)_TOOLCHAIN_primary)
CROSS_COMPILE ?= $($(TOOLCHAIN)_CROSS_COMPILE)
TARGET_MACHINE := $($(TOOLCHAIN)_MACHINE)
endif

work = $(BUILDDIR2)/$(if $(APP_PLATFORM),$(APP_PLATFORM)/primary/work,upstream)
include buildsys/packages/*/*.mk
include buildsys/core/packages.mk
include buildsys/core/dispatch.mk

print_%:
	@echo $*=$($*)
