# Each recipe registers a name. Default to a local, Make-based component.
define defaults
$(1)_DIR ?= $$(PKGDIR)/$(1)
$(1)_BUILDDIR ?= $$(work)/$(1)
$(1)_CLASS ?= make
$(1)_INSTALL_VAR ?= DESTDIR
$(1)_INSTALL_TARGET ?= install
endef
ifneq ($(words $(packages)),$(words $(sort $(packages))))
$(error Duplicate package registration in $(packages))
endif
$(foreach p,$(packages),$(eval $(call defaults,$(p))))
fields := DIR BUILDDIR CLASS CONFIG CONFIGURE_ARGS MAKE_ARGS BUILD_TARGET INSTALL_VAR INSTALL_TARGET DEPS
settings := APP_PLATFORM APP_ATTR PKGDIR PKGDIR2 BUILDDIR BUILDDIR2 OUTPUT_DIR PROJECT_FILE \
    TOOLCHAIN TARGET_MACHINE AARCH64_TOOLCHAIN_PATH CROSS_COMPILE \
    $(foreach p,$(packages),$(addprefix $(p)_,$(fields)))
export $(settings) DESTDIR
export BUILD_PACKAGES := $(packages)
export BUILD_MAKE := $(MAKE)
override MAKEOVERRIDES :=
