packages += busybox
busybox_DIR ?= $(PKGDIR2)/busybox
busybox_BUILDDIR ?= $(work)/busybox
export busybox_CONFIG ?= $(if $(APP_PLATFORM),$(PROJDIR)/busybox.config)
