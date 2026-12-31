# Security Policy — CameraMobile4Sport (`Engineering4Sport`)

## Reporting a Vulnerability

If you discover a security vulnerability in **CameraMobile4Sport** (`cm4s_core`, `cm4s_streaming`, `cm4s_ui_kit`), please **do not** open a public GitHub issue.

1. Use GitHub's **Private Vulnerability Reporting** (Security tab → *Report a vulnerability*) if enabled.
2. Otherwise contact the **Engineering4Sport** maintainers directly with:
   - Affected package/file and release tag or commit hash.
   - Reproduction steps or proof of concept.
   - Potential impact and suggested mitigation.

---

## Security Invariants Enforced by `CameraMobile4Sport`

- **Zero Secrets in Git / Artifacts:** No OAuth `client_secret`, API keys, tokens, or stream keys are ever committed or persisted in plaintext `SharedPreferences`.
- **OAuth 2.0 + PKCE (RFC 8252):** YouTube Live auth uses system Chrome Custom Tabs (`flutter_appauth`) with enforced PKCE S256 and application-configured redirect schemes.
- **Hardware-Backed Credential Storage:** Refresh tokens and stream keys live exclusively in Android Keystore via `SecureStorageService` (`flutter_secure_storage`) and are scrubbed from P2P discovery/sync payloads.
- **Encrypted Broadcast Transport (`SEC-3`):** `RootEncoderLiveStreamService.kt` enforces **RTMPS (TLS :443)** over IPv4 without silent downgrade to plaintext `rtmp://`.
- **Automated Secret Guard:** `packages/cm4s_streaming/test/security_streaming_guard_test.dart` verifies source files and `SEC-3` invariants on every CI run.
