# Raphael native macOS application

The native app searches saved conversations, memory files, project instructions,
and selected notes in one workspace. Conversations is a type filter; readable
transcripts open directly in the same inspector. Search and local activity
tracking do not require provider sign-in.

## Build locally

From the repository root, with Python 3 and Swift command-line tools plus a
compatible Apple SDK:

```bash
make build-local
```

Open the fresh `Raphael.app` path printed under `.local/apps`. This is an ad-hoc
signed development build, not a notarized distribution release.

For full Xcode builds, open `AgentSessions.xcodeproj` and select the `AgentSessions`
scheme. The inherited project/module names remain for provider and test
compatibility; the visible product is Raphael.

```bash
make check    # Focused shared checks; also needs Node.js 22+
make preview  # Generated native fixtures and view-state checks
make build    # Full Xcode app build
make test     # Both XCTest targets; Xcode required
```

## Read next

- [Product overview](../../README.md)
- [First-run guide](../../docs/getting-started.md)
- [Native workspace, notch, and Cursor CLI coverage](../../docs/native-ux.md)
- [Development and SDK selection](../../docs/development.md)
- [Architecture](../../docs/architecture.md) and [validation](../../docs/validation.md)
- [Attribution](../../NOTICE) and [provenance](../../docs/provenance.md)

The reference material in this directory retains upstream history and tooling.
It does not establish a Raphael public release, account integration, or update feed.
