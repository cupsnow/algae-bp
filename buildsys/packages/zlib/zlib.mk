packages += zlib
zlib_DIR ?= $(PKGDIR2)/zlib
zlib_CLASS ?= configure
zlib_CONFIGURE_ARGS ?= $(if $(APP_PLATFORM),--prefix=/usr)
