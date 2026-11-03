# Provenance

Raphael is independently maintained and starts from Agent Sessions source at:

- Repository: https://github.com/jazzyalex/agent-sessions
- Commit: `df9c05e7b69791b7a01b2d6632c73e1d3d64c6fe`
- License: MIT, copyright Alexander Malakhov; retained in root `LICENSE` and `apps/macos/LICENSE`.

The import includes the local personal-search implementation developed on top of
that baseline. The new repository uses an initial snapshot commit; upstream Git
history was not imported. Existing source/dependency notices are preserved.

Inherited code is under `apps/macos`, including the original provider adapters,
fixtures, native tests, and build support. Reference documents there may describe
upstream releases and owner-specific operations; they are not Raphael release claims.
Raphael's setup, architecture, roadmap, and validation live in top-level `docs`.

Vendored Zstandard licenses and source provenance remain under
`apps/macos/ThirdParty/DSHZstd`. See [NOTICE](../NOTICE) for the attribution summary.
