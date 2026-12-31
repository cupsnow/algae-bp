kconfig_PREPARE = $(make_PREPARE)
define kconfig_CONFIGURE
if [ -n $(call quote,$(call field,CONFIG)) ]; then
    cp -- $(call quote,$(abspath $(call field,CONFIG))) .config
    yes '' 2>/dev/null | $(MAKE) oldconfig
elif [ ! -f .config ]; then
    $(MAKE) defconfig
fi
endef
