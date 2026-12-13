# Only the default site is optional. An explicit SITE_MK= disables it.
SITE_MK ?= $(wildcard site.mk)
ifneq ($(strip $(SITE_MK)),)
include $(SITE_MK)
endif

APP_PLATFORM ?= bp
SOURCE_DIR ?= $(or $(PKGDIR2),$(abspath $(BUILDSYS_ROOT)/..))
V ?= 0
