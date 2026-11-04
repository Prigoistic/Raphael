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
The native privacy document is retained as upstream reference; see
[Raphael's current source boundary](docs/native-ux.md). Raphael has no signed
release or configured automatic update feed yet.

## Public website

The [website](https://raphael-henna.vercel.app/) is a static introduction with a
fictional example archive. It has no account system, remote memory search API,
analytics, or connection to a visitor's local folders. Public screenshots and
preview fixtures must not contain real private sessions or memory contents.
The source repository being private does not make a deployed asset private.

For implementation boundaries, see [architecture](docs/architecture.md) and
[source coverage](docs/native-ux.md).
