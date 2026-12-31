# Only managed builds stage prerequisites. Cleaning never follows dependencies.
deps =
ifneq ($(APP_PLATFORM),)
ifeq ($(cleaning),)
deps = $($(1)_DEPS)
endif
endif

# walk(package, ancestors) checks each requested chain before recipes can run.
define walk
$(if $(filter $(1),$(2)),$(error Dependency cycle: $(2) $(1)))
$(if $(filter $(1),$(packages)),,$(error Unknown dependency: $(2) $(1)))
$(1) $(foreach d,$(call deps,$(1)),$(call walk,$(d),$(2) $(1)))
endef
selected := $(sort $(foreach p,$(roots),$(call walk,$(p),)))
export BUILD_SELECTED := $(selected)
private_packages := $(sort $(delivery) $(foreach p,$(selected),$(call deps,$(p))))

# Resolve prerequisites now, after all package definitions have been read.
$(foreach p,$(selected),$(eval $(p): $(call deps,$(p))))
