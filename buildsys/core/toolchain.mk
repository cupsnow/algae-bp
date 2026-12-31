ifneq ($(and $(selected),$(APP_PLATFORM)),)
ifeq ($(TARGET_MACHINE),)
$(error Unsupported APP_PLATFORM $(APP_PLATFORM) or missing toolchain)
endif
ifneq ($(TARGET_MACHINE),native)
ifeq ($(strip $(CROSS_COMPILE)),)
$(error Empty CROSS_COMPILE)
endif
endif
endif

# Deferred until a managed package runs. Informational goals need no SDK.
prefix = $(if $(findstring /,$(CROSS_COMPILE)),$(abspath $(CROSS_COMPILE)),$(CROSS_COMPILE))
define select-tools
export CROSS_COMPILE=$(call quote,$(prefix))
export CC="$${CROSS_COMPILE}gcc" CXX="$${CROSS_COMPILE}g++"
export AR="$${CROSS_COMPILE}ar" LD="$${CROSS_COMPILE}ld" NM="$${CROSS_COMPILE}nm"
export RANLIB="$${CROSS_COMPILE}ranlib" STRIP="$${CROSS_COMPILE}strip" OBJCOPY="$${CROSS_COMPILE}objcopy"
machine=$$("$$CC" -dumpmachine)
if [ "$(TARGET_MACHINE)" != native ]; then
    unset CPATH LIBRARY_PATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH PKG_CONFIG_PATH LD_LIBRARY_PATH
    case "$$machine" in
        "$(TARGET_MACHINE)"*) ;;
        *) echo "Incompatible compiler $$CC: $$machine" >&2; exit 1 ;;
    esac
fi
echo "$(APP_PLATFORM)/primary $$CC $$machine"
endef
