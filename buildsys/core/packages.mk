# Registration helpers are optional. Plain "packages += name" also works.
define register-package
packages += $(1)
$(1)_CLASS ?= $(2)
endef
generic-package = $(call register-package,$(1),generic)
define cmake-package
$(call register-package,$(1),cmake)
$(1)_CONFIGURE_ARGS ?= $$($(1)_CMAKE_ARGS)
endef
autotools-package = $(call register-package,$(1),autotools)
meson-package = $(call register-package,$(1),meson)

include buildsys/packages/*/*.mk

# Each recipe registers a name. Default to a sibling, Make-based component.
define defaults
$(1)_DIR ?= $$(PKGDIR2)/$(1)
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
override MAKEOVERRIDES :=
