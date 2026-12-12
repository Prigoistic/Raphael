.PHONY: check check-repo check-memory check-runtime check-cursor check-local-sources check-local-api check-agent-command-line check-links check-presence check-catalogs preview preview-reader preview-settings build build-local test web-check web-build web-preview
APP_DIR := apps/macos

check: check-repo check-memory check-runtime check-cursor check-local-sources check-local-api check-agent-command-line check-links check-presence check-catalogs web-check

check-repo:
	python3 scripts/check_repository.py

check-memory:
	cd $(APP_DIR) && bash scripts/personal_search_checks.sh

check-runtime:
	cd $(APP_DIR) && bash scripts/personal_search_fork_checks.sh

check-cursor:
	cd $(APP_DIR) && bash scripts/cursor_cli_checks.sh

check-local-sources:
	cd $(APP_DIR) && bash scripts/local_sources_checks.sh

check-local-api:
	cd $(APP_DIR) && bash scripts/local_api_checks.sh

check-agent-command-line:
	cd $(APP_DIR) && bash scripts/agent_command_line_checks.sh

check-links:
	cd $(APP_DIR) && bash scripts/raphael_link_checks.sh

build-local:
	cd $(APP_DIR) && python3 scripts/build_local_native.py

check-presence:
	cd $(APP_DIR) && node --test integrations/opencode-presence/presence.test.mjs

check-catalogs:
	cd $(APP_DIR) && python3 scripts/validate_localization_catalogs.py --skip-xcstringstool

preview: preview-reader
	cd $(APP_DIR) && bash scripts/personal_search_render_check.sh

preview-reader:
	cd $(APP_DIR) && bash scripts/transcript_reader_render_check.sh

preview-settings:
	cd $(APP_DIR) && bash scripts/settings_render_check.sh

build:
	cd $(APP_DIR) && xcodebuild -project AgentSessions.xcodeproj -scheme AgentSessions -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

test:
	cd $(APP_DIR) && bash scripts/xcode_test_stable.sh CODE_SIGNING_ALLOWED=NO

web-check:
	cd apps/web && npm run check
	cd apps/web && npm test
	cd apps/web && npm run build

web-build:
	cd apps/web && npm run build

web-preview:
	cd apps/web && npm run dev
