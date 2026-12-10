# Connect Raphael to Instinct

Raphael can serve a small, password-protected HTML search interface from the native
Mac app. It is separate from the painted public website. Sharing is off at launch;
no server or tunnel starts automatically. Every source scope starts excluded.

![Authenticated HTML search with generated fixture records](images/instinct-search.jpg)

<sub>Generated test archive through a temporary HTTPS tunnel. No private sessions or real memory contents were used.</sub>

## Set up on the Mac

1. Build the updated app with `make build-local`, open the printed `Raphael.app`,
   and open **Settings → Local API**.
2. Choose a long access password (at least 16 UTF-8 bytes) and save it.
   Do not put it in a chat, source file, shell command, or repository.
3. Select a small, reviewed file scope. Memory and instructions are separate;
   ordinary notes exclude recognized instruction files. Conversation access can be
   selected per exact project and provider. Cursor and Grok also offer an explicit
   all-local-conversations scope bounded to the provider's data root. All choices start off.
4. Keep the default port `4777` or choose an unused port from 1024 to 65535, then
   apply connection settings and choose **Start sharing**.
5. Install Cloudflare's official `cloudflared` client if needed. With Homebrew:

   ```bash
   brew install cloudflared
   ```

6. Copy the tunnel command from Settings and run it in a terminal:

   ```bash
   cloudflared tunnel --url http://127.0.0.1:4777
   ```

7. Copy the HTTPS origin printed by the tunnel, such as
   `https://example-name.trycloudflare.com`, into **Public HTTPS origin**. Omit the
   trailing slash. Apply the change, then start sharing again. Until that exact
   origin is configured, requests using its Host header are rejected.
8. Open **Open shared search**, enter the access password, choose source scopes
   for that query, and search. Open a result to read its bounded original passage.

The quick tunnel changes address each run. For a persistent address use a named
Cloudflare tunnel or Tailscale Funnel and configure that exact HTTPS origin. Do
not add a domain to the public marketing website to expose this native server.

Cloudflare's [quick tunnel guide](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/)
and [named tunnel guide](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/)
explain the separate tunnel lifecycle. Quick tunnels are for testing. The local
server always binds IPv4 loopback, regardless of the tunnel configuration.

## Handoff to Instinct

Send Instinct the HTTPS address after verifying the scopes yourself. Save the
password in the secure vault link Instinct supplies; it should not travel in chat.
Then choose one known test query and have Instinct sign in, submit the ordinary
search form, and open a passage. Compare the citation and source scope together.
That external Instinct test is a separate acceptance step; local/browser tests do
not establish that Instinct has connected to your real archive.

Changing a scope, port, public origin, or password stops the server and revokes all
sessions and passage links. **Stop and revoke sessions** disconnects access
immediately. Quit the tunnel process as well when finished. App restarts require
starting sharing again; credentials and explicit grants persist locally.

## If the password is rejected

Open **Settings → Local API**, enter the same password into the secure field, and
choose **Check saved password**. The check stays inside the native app. It does
not replace the password, send it to the website, stop sharing, or reveal its value.

- **Matches the saved password and running server:** use that exact value in a
  fresh web login. Clear any older browser autofill or password-manager entry.
- **Does not match the saved password:** the entered value differs from the saved one. If
  you intend to replace it, choose **Save password** yourself and then
  **Start sharing**. Update Instinct's secure vault to the same value.
- **Matches the saved password, but the server has not loaded it:** stop and start sharing
  to reload the saved credentials.
- **Matches the saved password; sharing is stopped:** start sharing before the
  web sign-in.

Saves are read back and checked internally before success is reported. Changing
a password still revokes existing sessions and stops sharing. Do not send the
password through chat for troubleshooting.

## Browser contract

| Route | Behavior |
| :--- | :--- |
| `GET /` | One password field before sign-in; scoped search after sign-in. |
| `POST /login` | Same-origin form plus a signed, expiring CSRF token; successful sign-in redirects to search. |
| `GET /search?q=…&scope=…` | Authenticated HTML results. A nonempty query and explicit enabled scope IDs are required. |
| `GET /passage?id=…` | A session-bound opaque ID resolves only to an eligible passage from that session's latest search. |
| `POST /logout` | Same-origin, signed-CSRF sign-out; clears the cookie and cached capabilities. |

No custom headers, JavaScript client, or request tooling are needed. Optional JSON
was not added: HTML is the complete interface. Sources are read-only; the only
POST operations change the browser's authentication state.

## Retrieval and fixed exclusions

File queries use `PersonalMemoryIndex` in a fresh, private temporary index for the
selected root and kind. The export filter runs before indexing, including for
unchanged files, so rejected documents cannot produce hits. File passages retain
original line ranges. Notes grants cannot implicitly include instruction files.

Conversations use the existing `SearchCoordinator` and provider adapters with
candidates restricted to the selected project/provider or explicitly selected provider data root before searching. The
shared global conversation FTS index is not used for this export. A result must
also match eligible dialogue: system, developer, tool, reasoning, commentary,
metadata, housekeeping, subagent, and title-only records are excluded. Excerpts
are limited to 12 messages and 24,000 characters, with source/session references.
The endpoint is a bounded excerpt view, not a raw transcript export.

Fixed path/content checks reject known credential locations and secret patterns,
private keys, system-prompt files/markers, and marked internal/operational material.
They cannot be disabled by source grants. Exported source text and metadata are
escaped; raw provider JSON and tool payloads are never returned.

**These deterministic checks cannot prove arbitrary text is safe.** Unlabelled
private information or an unknown credential format may evade detection. Share
reviewed, narrow roots and conversations deliberately. No automatic classifier is
claimed to recognize every secret or internal record. A tunnel also introduces
its own operator and transport boundary; use an operator you trust.

Before passage access, files are rechecked for scope, symlinks, safety and revision.
Changed or missing sources invalidate the result and require another search.
Disabling a conversation provider also prevents its cached passages from opening.

![A bounded original passage with its citation](images/instinct-passage.jpg)

## Authentication and resource limits

- Salted PBKDF2-HMAC-SHA256 password verifier, 210,000 rounds, stored only in
  `~/Library/Application Support/Raphael/local-api-credential.json` (mode 600), so
  Raphael never prompts for the login Keychain. Passwords are never stored in UserDefaults.
- HMAC-signed, host-bound sessions with a fresh in-memory signing key on each
  start. Cookies are `HttpOnly; Secure; SameSite=Strict; Path=/`, with a 30-minute
  expiry. HTTPS is required for external browser use; Secure is never disabled.
- Exact Host and Origin validation, CSRF protection for login/logout, no CORS,
  no-store responses, restrictive CSP, no framing and origin-only referrers.
- Eight failed sign-ins per ten minutes, one login verification at a time, at most
  16 sessions and connections, and 30 searches per minute per session. Only one
  retrieval is active at a time.
- At most 200 results, 32 query terms, 1024 query bytes, 24,000 characters per
  passage, 8 KiB headers and 4 KiB request bodies. Slow connections close after
  20 seconds. Memory files retain the existing 2 MiB and traversal limits.
- No request/access log, password, query or result logging in the new service.
  Configuration and temporary indexes remain outside the repository.

## Verification

```bash
make check-local-api
make check
make preview
make build-local
```

The focused script executes production authentication, HTTP parsing, export policy,
index filtering, scoped results and passage authorization against isolated fixtures.
It also has an explicit synthetic-only server mode for browser/tunnel QA. Tests
never load the user's archive or saved password.

See [validation](validation.md) for executed checks and remaining limits. Full
Xcode/XCTest still requires Xcode. A successful synthetic tunnel test does not
complete the user's password/vault handoff or Instinct's own live acceptance test.
