.PHONY: help config list
help:
	@echo 'Usage: make -f Makefile.new [APP_PLATFORM=name] [SITE_MK=path] [goal]'
	@echo '  help    Show this guide (default)'
	@echo '  config  Show selected settings and GNU Make origins'
	@echo '  list    List platforms and available packages'
	@echo 'Use SITE_MK= to skip site.mk. The goals above need no SDK.'
	@echo '  check   Validate the selected compiler, sysroot and linker'

# Keep a deferred compiler query in a trusted site file unevaluated.
config_keys := SITE_MK APP_PLATFORM APP_BUILD APP_ATTR SOURCE_DIR V
config:
	$(foreach key,$(config_keys),$(info $(key)=$($(key)) [$(origin $(key))]))
	$(info CROSS_COMPILE=$(value CROSS_COMPILE) [$(origin CROSS_COMPILE)])
	@:

list:
	@echo 'Platforms: $(platforms)'
	@echo 'Packages: (none registered)'
