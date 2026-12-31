# CameraMobile4Sport (`cm4s_*`)

[![Dart SDK](https://img.shields.io/badge/Dart-%5E3.10.8-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.38%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Android](https://img.shields.io/badge/Android-API%2024%2B-3DDC84?logo=android&logoColor=white)](https://developer.android.com)
[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

**CameraMobile4Sport** is the open-source, **sport-agnostic** mobile live-production and dual-smartphone P2P framework maintained by **Engineering4Sport** (*Engineering for Change*).

It provides reusable Dart/Flutter packages and a native Android Kotlin hardware-encoding plugin so discipline-specific applications — such as [VolleyLive](https://github.com/The-GoGoShawk-Labs/VolleyLive) (developed in GoGoShawk Lab) or future discipline apps — can focus purely on their sport rules, overlays, and community workflows without duplicating streaming, P2P, or security infrastructure.

---

## Ecosystem Map

`Engineering4Sport` (**`CameraMobile4Sport`** framework, standards, AI/MCP) → Discipline Layers (e.g., `Engineering4Volleyball`) → Community Labs (e.g., [`The-GoGoShawk-Labs`](https://github.com/The-GoGoShawk-Labs)) → Sport Applications (e.g., [`VolleyLive`](https://github.com/The-GoGoShawk-Labs/VolleyLive)).

See [GOVERNANCE.md](GOVERNANCE.md) for strict architecture boundaries, licensing (`Apache-2.0` / `CERN-OHL-S-2.0` / `CC BY-SA 4.0`), youth-protection standards, and Google Play *Repetitive Content* compliance rules.

---

## Packages (Dart Pub Workspaces)

Dependencies are strictly unidirectional (`cm4s_streaming` & `cm4s_ui_kit` → `cm4s_core`; **zero sport-specific rules or app imports**):

| Package | Path | Runtime | Responsibilities |
| :--- | :--- | :--- | :--- |
| **`cm4s_core`** | [`packages/cm4s_core`](packages/cm4s_core) | Pure Dart (`^3.10.8`) | `MatchStateContract`, `ScoreboardOverlayContract`, `StreamSessionConfig`, `OfflineEventQueue`, `LogSanitizer`, `OAuthConfig`, `PairingSchemeHelper`, P2P message & recovery session models |
| **`cm4s_streaming`** | [`packages/cm4s_streaming`](packages/cm4s_streaming) | Flutter Plugin (Dart + Android Kotlin) | Camera & RootEncoder (`2.8.2`) RTMP/RTMPS hardware streaming (`Cm4sStreamingPlugin`, `Cm4sOverlayBitmapRenderer` SPI), simultaneous MP4 recording, LAN WebSocket + UDP P2P discovery & auto-recovery, YouTube Live OAuth 2.0 + PKCE (RFC 8252), foreground keep-alive & power guard |
| **`cm4s_ui_kit`** | [`packages/cm4s_ui_kit`](packages/cm4s_ui_kit) | Flutter UI (no networking/sport logic) | High-contrast venue-ready design tokens (`Cm4sTheme`), responsive Portrait/Landscape operator controls (`ScorerCameraQuickStrip`), `MatchTimerPill`, `RecoveryBanner` |

---

## Consuming in a Sport Application (Tagged Git Dependencies)

Pin all three packages to the same release tag (e.g., `v0.1.0`):

```yaml
dependencies:
  cm4s_core:
    git:
      url: https://github.com/Engineering4Sport/CameraMobile4Sport.git
      path: packages/cm4s_core
      tag_pattern: 'v{{version}}'
    version: ^0.1.0
  cm4s_streaming:
    git:
      url: https://github.com/Engineering4Sport/CameraMobile4Sport.git
      path: packages/cm4s_streaming
      tag_pattern: 'v{{version}}'
    version: ^0.1.0
  cm4s_ui_kit:
    git:
      url: https://github.com/Engineering4Sport/CameraMobile4Sport.git
      path: packages/cm4s_ui_kit
      tag_pattern: 'v{{version}}'
    version: ^0.1.0
```

Configure app-specific namespaces once at startup before accessing channels or OAuth:

```dart
Cm4sStreamingOptions.configure(
  channelNamespace: 'com.example.mysport',
  oauthRedirectScheme: 'com.example.mysport',
  pairingScheme: 'mysport',
);
```

On Android, register your sport's OpenGL ES bitmap renderer implementing `Cm4sOverlayBitmapRenderer` inside `MainActivity.configureFlutterEngine(...)` via `Cm4sStreamingPlugin.registerOverlayRendererFactory(...)`.

---

## Local Development & Verification

```powershell
# Resolve workspace dependencies
flutter pub get

# Static analysis across all packages
dart analyze packages/cm4s_core packages/cm4s_streaming packages/cm4s_ui_kit

# Run tests
dart test packages/cm4s_core/test
flutter test packages/cm4s_streaming/test
flutter test packages/cm4s_ui_kit/test
```

---

## Governance, Security & License

- **Governance:** [GOVERNANCE.md](GOVERNANCE.md)
- **Contributing:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Security Policy (Zero Secrets & RFC 8252 PKCE):** [SECURITY.md](SECURITY.md)
- **Citation:** [CITATION.cff](CITATION.cff)
- **License:** [Apache License 2.0](LICENSE)
