packages += busybox
busybox_DIR ?= $(PKGDIR2)/busybox
busybox_CLASS ?= kconfig
busybox_CONFIG ?= $(if $(APP_PLATFORM),$(PROJDIR)/busybox.config)
busybox_INSTALL_VAR ?= CONFIG_PREFIX
