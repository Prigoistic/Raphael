.PHONY: check check-repo check-memory check-runtime check-presence check-catalogs preview build test
APP_DIR := apps/macos

check: check-repo check-memory check-runtime check-presence check-catalogs

check-repo:
	python3 scripts/check_repository.py

check-memory:
	cd $(APP_DIR) && bash scripts/personal_search_checks.sh

check-runtime:
	cd $(APP_DIR) && bash scripts/personal_search_fork_checks.sh

check-presence:
	cd $(APP_DIR) && node --test integrations/opencode-presence/presence.test.mjs

check-catalogs:
	cd $(APP_DIR) && python3 scripts/validate_localization_catalogs.py --skip-xcstringstool

preview:
	cd $(APP_DIR) && bash scripts/personal_search_render_check.sh

build:
	cd $(APP_DIR) && xcodebuild -project AgentSessions.xcodeproj -scheme AgentSessions -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

test:
	cd $(APP_DIR) && bash scripts/xcode_test_stable.sh CODE_SIGNING_ALLOWED=NO
