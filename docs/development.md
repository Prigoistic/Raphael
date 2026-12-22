# Development

For first-run steps, see [getting started](getting-started.md). The
[documentation index](README.md) separates current product guides from inherited
reference material.

## Layout

`apps/macos` is the native application boundary. It contains the Xcode project,
app sources, both XCTest targets, fixtures, third-party sources, and native scripts.
Relative paths inside that directory preserve the inherited application layout.
Top-level `docs` describes Raphael; `apps/macos/docs` retains provider/build reference material.

The static landing page and fictional browser preview live in `apps/web`.
Use `make web-preview` for local development and `make web-check` for focused
website validation. See [website setup](website.md).

## Commands

From the repository root:

```bash
make check       # Repository, native focused checks, catalogs, and website checks
make preview     # Compile/render the actual new UI using generated fixtures (includes preview-reader)
make preview-reader # Render the conversation reader from the local build
make preview-settings # Render the real Settings window from the local build
make check-local-api # Isolated auth, HTTP, index-export and scope checks
make build       # Full native Debug build, unsigned; Xcode required
make build-local # Native development .app via SwiftPM and an installed Apple SDK
make test        # Both native XCTest targets; Xcode required
```

Open `apps/macos/AgentSessions.xcodeproj` and select the `AgentSessions` scheme.
The Xcode target/module retain the name `AgentSessions`; the local packaged
executable and visible product name are Raphael and its bundle identity is `io.github.Prigoistic.Raphael`.
Its main application-support folder is `~/Library/Application Support/Raphael`.
No automatic migration of an earlier prototype's local data is claimed.

## Editing and qualification

The personal-search implementation is in `apps/macos/AgentSessions/PersonalSearch`.
Conversation adapters and parsers are inherited from Agent Sessions. Prefer those
existing boundaries over duplicating transcript import logic.

Use `apps/macos/scripts/xcode_add_file.rb` for new Swift files. Run it from
`apps/macos`, following its `PROJECT TARGET FILE GROUP` arguments. The project
requires the Ruby `xcodeproj` gem for that editing script, not for normal builds.

The native CI workflow selects Xcode 26.3 and runs focused checks, full app build,
localization extraction, and both XCTest targets. The local command-line-tools-only
environment can build and launch a development app with SwiftPM, but cannot replace
the Xcode pipeline and XCTest qualification. See [validation](validation.md).

## Native development without full Xcode

`make build-local` stages the app sources in the ignored `.local/native-spm`
directory, resolves the checked dependency lock, compiles, embeds Sparkle, bundles
ordinary images, an explicit AppIcon.icns, and localized string tables, and ad-hoc signs a new `.app` under
`.local/apps`. It never replaces an existing output app. The SDK selector prefers
the installed macOS 26.5 SDK when the active developer directory is CommandLineTools and that SDK is present; otherwise it asks `xcrun`
for the active SDK. The tested CLT 27 setup lacked SwiftUI macro plugins, so a
compatible SDK/toolchain combination matters.

Inspect the selected SDK or choose one explicitly:

```bash
python3 apps/macos/scripts/build_local_native.py --print-sdk
python3 apps/macos/scripts/build_local_native.py --sdk /absolute/path/to/MacOSX.sdk
```

The script prints its fresh app path. Open that exact bundle; `.local/apps` can
contain several builds. A new build does not update an already-running process.

Xcode editor previews are excluded only in the generated build copy. This local
packaging does not compile asset catalogs; catalog-only chart colours may differ.
The release build and the full Xcode tests run in CI. The script does not launch or replace a running app.

See [native UX and source coverage](native-ux.md) for the main workspace,
`raphael://` links, and Cursor CLI boundaries.

The optional native browser server lives in `AgentSessions/LocalAPI`; see
[Instinct setup](instinct.md) for source grants, HTTPS origins, authentication,
synthetic verification, and the final vault handoff. No public server or tunnel
starts during builds or ordinary launch.

## Release

`.github/workflows/release.yml` publishes a release from a pushed tag `v<version>`
that is on `main` and matches `MARKETING_VERSION`. It runs the native tests, then
`apps/macos/scripts/release_dmg.sh` and `release_smoke.sh`. A manual run of the
workflow stops there: it keeps the dmg as an artifact and publishes nothing. The
smoke test launches the app only on a CI machine, with sample files as its home
folder; run it locally on a dmg for the other checks.

There is no notarization or update feed. The upstream release tooling in
`apps/macos/tools/release` is kept as reference only.
