expat_DIR ?= $(PKGDIR2)/libexpat/expat
expat_CMAKE_ARGS ?= -DEXPAT_BUILD_TESTS=OFF -DEXPAT_BUILD_EXAMPLES=OFF \
    -DEXPAT_BUILD_TOOLS=OFF -DEXPAT_BUILD_DOCS=OFF
expat_CONFIGURE_ARGS ?= $(if $(APP_PLATFORM),$(expat_CMAKE_ARGS))

$(eval $(call cmake-package,expat))
