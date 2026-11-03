# Raphael working agreements

- Read `docs/development.md`, `docs/architecture.md`, and `docs/validation.md` before changing the app.
- The native project lives in `apps/macos`. Run its scripts from that directory.
- Preserve user changes and source provenance. Never commit live conversations, memory databases, credentials, or local source configurations.
- Keep inherited Xcode target names and relative paths stable unless a task explicitly requires changing them.
- Add Swift source files to their Xcode target with `apps/macos/scripts/xcode_add_file.rb`.
- Run `make check` for shared changes and `make preview` for personal-search presentation changes. Run `make build` and `make test` when Xcode is available; state exact blockers otherwise.
- UI verification must exercise state/behavior and inspect rendered output. Keep original evidence distinct from generated conclusions.
- Update Raphael's top-level `CHANGELOG.md` and relevant docs for user-visible changes. Follow closer native-app instructions as well.
- Commits and pushes require user authorization; a request to create this repository and push its implementation supplies that authorization for the bootstrap.
