.DEFAULT_GOAL := help
roles := $(if $(APP_PLATFORM),$(addsuffix @primary,$(packages)))
names := $(packages) $(roles)
installs := $(addsuffix @install,$(names))
info_goals := help config list print_%
unknown := $(filter-out $(info_goals) $(names) $(installs) dist,$(MAKECMDGOALS))
ifneq ($(unknown),)
$(error Unsupported goal or role $(unknown). Explicit roles require APP_PLATFORM)
endif
ifneq ($(filter $(installs),$(MAKECMDGOALS)),)
ifneq ($(origin DESTDIR),command line)
$(error @install requires command-line DESTDIR)
endif
ifeq ($(strip $(DESTDIR)),)
$(error Empty DESTDIR)
endif
endif

.PHONY: $(info_goals) $(names) $(installs) dist
help:
	@echo 'make -f Makefile.buildsys [APP_PLATFORM=ub20|qemuarm64|bp] PACKAGE'
	@echo 'Use list, config, PACKAGE@install DESTDIR=path or managed dist.'
list:
	@$(foreach p,$(packages),$(info $(p)  [$($(p)_CLASS)]  $($(p)_DIR) $(if $($(p)_DEPS),requires $($(p)_DEPS)))):
config:
	@$(foreach v,$(settings),$(if $(or $($(v)),$(filter APP_PLATFORM APP_ATTR CROSS_COMPILE,$(v))),$(info $(v)=$($(v)) [$(if $(filter APP_PLATFORM,$(v)),$(platform_origin),$(origin $(v)))]))):

# Walk only requested managed dependencies before Make schedules any recipes.
direct := $(foreach p,$(packages),$(if $(filter $(p) $(p)@%,$(MAKECMDGOALS)),$(p)))
ifneq ($(filter dist,$(MAKECMDGOALS)),)
ifeq ($(APP_PLATFORM),)
$(error dist requires APP_PLATFORM)
endif
delivery := $(shell python3 buildsys/scripts/project.py "$(PROJECT_FILE)")
ifneq ($(.SHELLSTATUS),0)
$(error Cannot read project selection)
endif
endif
deps = $(if $(APP_PLATFORM),$($(1)_DEPS))
define walk
$(if $(filter $(1),$(2)),$(error Dependency cycle: $(2) $(1)))
$(if $(filter $(1),$(packages)),,$(error Unknown dependency: $(2) $(1)))
$(1) $(foreach d,$(call deps,$(1)),$(call walk,$(d),$(2) $(1)))
endef
selected := $(sort $(foreach p,$(direct) $(delivery),$(call walk,$(p),)))
export BUILD_SELECTED := $(selected)
export BUILD_PRIVATE := $(sort $(delivery) $(foreach p,$(selected),$(call deps,$(p))))
.SECONDEXPANSION:
$(roles) $(installs): %: $$(firstword $$(subst @, ,$$@))
# Recursive recipes otherwise run even under make -n.
recursive := $(if $(strip $(foreach flag,n t q,$(findstring $(flag),$(firstword -$(MAKEFLAGS))))),,+)
$(packages): $$(call deps,$$@)
	$(recursive)@python3 buildsys/run.py $@ $(if $(filter $@@install $@@primary@install,$(MAKECMDGOALS)),install)
dist: $(delivery)
	@python3 buildsys/scripts/project.py "$(PROJECT_FILE)" --publish
