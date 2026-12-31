include buildsys/core/toolchain.mk
include buildsys/core/staging.mk
include buildsys/classes/*.mk

quote = '$(subst ','"'"',$(1))'
field = $($@_$(1))
class = $(call field,CLASS)
commands = $(if $(filter undefined,$(origin $@_$(1)_CMDS)),$(or $($(class)_$(1)),$(2)),$(call field,$(1)_CMDS))
test_install = $(filter $@@install $@@primary@install,$(MAKECMDGOALS))
private_install = $(filter $@,$(private_packages))
requests = $(filter $@ $@@%,$(package_goals))
configure_only = $(if $(or $(private_install),$(filter-out $@@configure $@@primary@configure,$(requests))),,yes)
INSTALL_ROOT = $$INSTALL_ROOT
BUILD_SYSROOT = $$BUILD_SYSROOT
SOURCE_DIR = $$source
BUILD_DIR = $$build

define build-package
$(if $(APP_PLATFORM),$(select-tools))
$(if $(APP_PLATFORM),$(stage-inputs))
$(if $(private_install),python3 buildsys/core/paths.py fresh destdir "$@")
test_dest=$$DESTDIR
unset DESTDIR APP_PLATFORM APP_ATTR BUILDDIR BUILDDIR2 OUTPUT_DIR PKGDIR PKGDIR2
$(if $(APP_PLATFORM),$(stage-flags),unset CROSS_COMPILE BUILD_SYSROOT)
build="$$workspace/$(if $(filter make kconfig,$(class)),src,build)"
rm -rf -- "$$build"
$(call commands,PREPARE,mkdir -p -- "$$build")
cd "$$build"
(
    :
    $(call commands,CONFIGURE)
)
$(if $(configure_only),exit 0)
(
    :
    $(call commands,BUILD,$(make_BUILD))
)
$(if $(or $(private_install),$(test_install)),$(install-package))
endef

define install-package
$(if $(and $(call field,INSTALL_VAR),$(call field,INSTALL_TARGET)),,$(error $@: empty install variable or target))
tmp=$$(mktemp -d /tmp/algae-install.XXXXXXXX)
trap 'rm -f -- "$$tmp/root"; rmdir -- "$$tmp"' EXIT
for dest in $(if $(private_install),"$$instance/destdir/$@") $(if $(test_install),"$$test_dest"); do
    mkdir -p -- "$$dest"
    ln -sfn -- "$$dest" "$$tmp/root"
    INSTALL_ROOT="$$tmp/root"
    $(call commands,INSTALL,$(make_INSTALL))
done
endef

# One Bash process holds the lock across this package's stages. Export the
# expanded commands only to this target, keeping normal Make recipe semantics
# for every other target, including rules defined by the caller.
supported_classes := make kconfig generic configure autotools cmake meson
define package_script
$(if $(filter $(class),$(supported_classes)),,$(error $@: unknown class $(class)))
unset ALGAE_PACKAGE_SCRIPT
python3 buildsys/core/paths.py validate "$@" $(if $(test_install),install)
workspace=$$(realpath -m -- $(call quote,$(call field,BUILDDIR)))
source=$$(realpath -- $(call quote,$(call field,DIR)))
instance=$$(realpath -m -- "$$BUILDDIR/$$APP_PLATFORM/primary")
$(if $(test_install),DESTDIR=$$(realpath -m -- "$$DESTDIR"))
mkdir -p -- "$$workspace"
exec {lock}<"$$workspace"
flock "$$lock"
python3 buildsys/core/paths.py claim "$@" $(if $(cleaning),clean)
$(if $(cleaning),rm -rf -- "$$workspace/src" "$$workspace/build",$(build-package))
endef

# Preserve recursive Make jobserver access without executing dry runs.
preview := $(foreach flag,n t q,$(findstring $(flag),$(firstword -$(MAKEFLAGS))))
$(packages): private export ALGAE_PACKAGE_SCRIPT = $(package_script)
$(packages):
ifeq ($(strip $(preview)),)
	+@bash -ec "$$ALGAE_PACKAGE_SCRIPT"
else
	@$(info $(package_script)):
endif
