# Dereference links in the private copy so source writes stay in the workspace.
define make_PREPARE
mkdir -p -- "$$build"
( set -o pipefail; tar -C "$$source" -chf - --exclude=.git . | tar -xf - -C "$$build" )
endef

define make_BUILD
$(MAKE) $(call field,MAKE_ARGS) $(call field,BUILD_TARGET)
endef

define make_INSTALL
$(MAKE) $(call field,MAKE_ARGS) "$(call field,INSTALL_VAR)=$$INSTALL_ROOT" $(call field,INSTALL_TARGET)
endef
