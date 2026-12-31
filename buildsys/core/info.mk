.PHONY: help list config
help:
	@echo 'make [APP_PLATFORM=ub20|qemuarm64|bp] PACKAGE'
	@echo 'Use list, config, PACKAGE@configure, @build, @clean, @rebuild, @install DESTDIR=path or managed dist.'
list:
	@$(foreach p,$(packages),$(info $(p)  [$($(p)_CLASS)]  $($(p)_DIR) $(if $($(p)_DEPS),requires $($(p)_DEPS)))):
config:
	@$(foreach v,$(settings),$(if $(or $($(v)),$(filter APP_PLATFORM APP_ATTR CROSS_COMPILE,$(v))),$(info $(v)=$($(v)) [$(if $(filter APP_PLATFORM,$(v)),$(platform_origin),$(origin $(v)))]))):
print_%:
	@$(info $*=$($*)):
