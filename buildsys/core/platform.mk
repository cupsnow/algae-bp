override platforms := bp qemuarm64 ub20
ifneq ($(words $(APP_PLATFORM)),1)
$(error Select one APP_PLATFORM from $(platforms))
endif
ifeq ($(filter $(platforms),$(APP_PLATFORM)),)
$(error Unknown APP_PLATFORM '$(APP_PLATFORM)'. Choose from $(platforms))
endif

include buildsys/platforms/$(strip $(APP_PLATFORM)).mk
APP_BUILD ?= $(platform_build)
ifneq ($(APP_BUILD),$(platform_build))
$(error APP_PLATFORM=$(APP_PLATFORM) requires APP_BUILD=$(platform_build))
endif
APP_ATTR ?= $(APP_ATTR_$(strip $(APP_PLATFORM))) coreutils
