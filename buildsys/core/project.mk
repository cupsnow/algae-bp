# Read the project only for dist. Ordinary component builds need no JSON.
delivery :=
ifneq ($(filter dist,$(MAKECMDGOALS)),)
ifeq ($(APP_PLATFORM),)
$(error dist requires APP_PLATFORM)
endif
delivery := $(shell python3 buildsys/scripts/project.py "$(PROJECT_FILE)")
ifneq ($(.SHELLSTATUS),0)
$(error Cannot read project selection)
endif
endif
.PHONY: dist
dist: $(delivery)
	@python3 buildsys/scripts/project.py "$(PROJECT_FILE)" --publish
