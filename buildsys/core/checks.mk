.PHONY: check
check: private override export platform = $(strip $(APP_PLATFORM))
check: private override export architecture = $(APP_BUILD)
check: private override export sources = $(SOURCE_DIR)
check: private override export prefix = $(CROSS_COMPILE)
check: private override export sdk = $(TOOLCHAIN_PATH)
check: private override export requested_root = $(TOOLCHAIN_SYSROOT)
check:
	@/bin/bash buildsys/core/check-toolchain.sh
