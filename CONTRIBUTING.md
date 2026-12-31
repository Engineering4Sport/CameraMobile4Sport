# Contributing to CameraMobile4Sport (`Engineering4Sport`)

Thank you for contributing to **CameraMobile4Sport**!

## Core Boundary Rules (Mandatory)

1. **`cm4s_core` must remain Pure Dart:** Zero imports of `package:flutter/*`, `dart:ui`, `shared_preferences`, or platform plugins.
2. **Zero Sport-Specific Logic in Core:** Never add volleyball, football, basketball, or club-specific rules, scoring terminology, or branding into `packages/cm4s_*`. Sport-specific behavior belongs in downstream discipline apps (e.g., `The-GoGoShawk-Labs/VolleyLive`) via `MatchStateContract`, `ScoreboardOverlayContract`, and `Cm4sOverlayBitmapRenderer`.
3. **`cm4s_ui_kit` stays pure UI:** Zero imports of `provider`, `camera`, `http`, or networking layers.
4. **Zero-Secrets Policy:** Never commit credentials, OAuth client IDs/secrets, keystores, or stream keys. Always sanitize logs with `LogSanitizer`.

## Verification Checklist Before Opening a PR

- `dart analyze packages/cm4s_core packages/cm4s_streaming packages/cm4s_ui_kit` passes with 0 errors.
- `dart test packages/cm4s_core/test` passes.
- `flutter test packages/cm4s_streaming/test` passes (including `security_streaming_guard_test.dart`).
- `flutter test packages/cm4s_ui_kit/test` passes.
- Follow Conventional Commits (`feat:`, `fix:`, `refactor:`, `perf:`, `docs:`, `test:`, `chore:`, `ci:`).

See [GOVERNANCE.md](GOVERNANCE.md) for ecosystem governance, licensing (`Apache-2.0` / `CERN-OHL-S-2.0` / `CC BY-SA 4.0`), and recognition standards.
