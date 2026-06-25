# SECURITY_NOTES — Companion-iOS

Hardening ported from the Odysseus-iOS red-team review (2026-06-24). REGRA ZERO applied first
(initial git snapshot + tag `pre-security-fix-snapshot`; work on branch `security-url-hardening`;
backup + bundle in `_backups/`). Bundled models / build artifacts are gitignored.

| Issue | Fix |
|-------|-----|
| **SSRF / scheme smuggling** — `OWConfig.normalize` accepted any scheme (`file://`, `data:`). | Scheme allowlist (http/https only) + host validation. |
| **Cleartext consistency** — schemeless local hosts now correctly get http, public hosts https (real IPv4/IPv6 private-range detection), so a LAN GPU server works without exposing the Bearer token on a public host. | `isLocalHost` added. |
| **Path/param smuggling** — server-supplied ids interpolated raw into authenticated URLs (16 sites). | `OpenWebUIClient.encPath` applied at all id call sites. |
| **ATS blanket cleartext** — `NSAllowsArbitraryLoads: true` (×2). | Dropped; kept `NSAllowsLocalNetworking`. |

Verified: `OpenWebUIKit` package builds clean (`swift build`). Team id already safe (`${DEVELOPMENT_TEAM}` env via setup.sh). Full-app build pending SPM/whisper DNS resolution (known env blocker).

Deferred / shared with Odysseus (tracked there): per-server cookie/token isolation, biometric app-lock, TLS pinning.
