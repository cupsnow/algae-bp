# Separate informational goals, project publication and package requests.
include buildsys/core/info.mk
package_goals := $(filter-out help list config print_% dist,$(MAKECMDGOALS))
actions := configure build rebuild clean install
names := $(packages) $(if $(APP_PLATFORM),$(addsuffix @primary,$(packages)))
aliases := $(foreach action,$(actions),$(addsuffix @$(action),$(names)))
unknown := $(filter-out $(names) $(aliases),$(package_goals))
ifneq ($(unknown),)
$(error Unsupported goal or role $(unknown). Explicit roles require APP_PLATFORM)
endif

cleaning := $(filter %@clean,$(package_goals))
ifneq ($(cleaning),)
ifneq ($(filter-out %@clean,$(package_goals) $(filter dist,$(MAKECMDGOALS))),)
$(error Run @clean separately from build goals)
endif
endif

ifneq ($(filter %@install,$(package_goals)),)
ifneq ($(origin DESTDIR),command line)
$(error @install requires command-line DESTDIR)
endif
ifeq ($(strip $(DESTDIR)),)
$(error Empty DESTDIR)
endif
endif

include buildsys/core/project.mk

# Map aliases such as hello@primary@install to one canonical package target.
package_name = $(firstword $(subst @, ,$(1)))
requested := $(foreach goal,$(package_goals),$(call package_name,$(goal)))
roots := $(sort $(requested) $(delivery))
.PHONY: $(packages) $(package_goals)
requested_aliases := $(filter-out $(packages),$(package_goals))
$(foreach goal,$(requested_aliases),$(eval $(goal): $(call package_name,$(goal))))

include buildsys/core/graph.mk
include buildsys/core/rules.mk
