# GNU configure projects can opt in to automatic cross host selection.
define autotools_CONFIGURE
"$$source/configure" $(if $(APP_PLATFORM),--prefix=/usr $(if $(prefix),--host="$$machine")) $(call field,CONFIGURE_ARGS)
endef
