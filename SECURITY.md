# Security and private data

Do not attach private conversations, access tokens, raw memory indexes, or local
source configurations to public reports. Use generated or sanitized examples.
For sensitive reports, use GitHub private vulnerability reporting when enabled,
or contact the repository maintainer privately before sharing details.

Raphael's added memory index runs locally and reads source files without rewriting
them. Search reads local saved histories and context files. Local activity uses process
and presence records; it requires no provider authentication. Raphael retires
inherited provider usage/account monitoring, automatic cloud polling, and their
authentication prompts. Credentials and original sources are not deleted or changed.
Explicit user actions such as resuming an installed agent remain separate.
Prices for cost estimates are built in; the app does not download them.
The native privacy document is retained as upstream reference; see
[Raphael's current source boundary](docs/native-ux.md). The release is signed ad
hoc, not notarized, and has no update feed.

## Optional Local API and HTTPS tunnels

The native app now has an explicit browser-sharing option under Settings → Local
API. It is off at launch, binds only to `127.0.0.1`, and requires an access password
and explicit source scopes. The app stores only a verifier for the password, in a
file that your account alone can read. Configuring an HTTPS tunnel makes those
selected sources remotely reachable after browser sign-in. This is a distinct
boundary from the default local search and from the public marketing website.

Known secret patterns, system-prompt markers and marked internal records are
rejected by fixed export checks. No deterministic filter can recognize every
unlabelled secret; review shared sources. Sessions expire, passage IDs are scoped
to a session, and changing access settings or stopping sharing revokes access.
Use Instinct's secure vault for its password handoff, never chat or the repository.
See [the connection guide](docs/instinct.md) for the contract and limitations.

## Public website

The [website](https://raphael-henna.vercel.app/) is a static introduction with a
fictional example archive. It has no account system, remote memory search API,
analytics, or connection to a visitor's local folders. Public screenshots and
preview fixtures must not contain real private sessions or memory contents.

For implementation boundaries, see [architecture](docs/architecture.md) and
[source coverage](docs/native-ux.md).
