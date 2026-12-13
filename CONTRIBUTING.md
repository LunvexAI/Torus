> **Language**: **English** · [简体中文](docs/zh-Hans/CONTRIBUTING.md) · [繁體中文](docs/zh-Hant/CONTRIBUTING.md) · [日本語](docs/ja/CONTRIBUTING.md) · [한국어](docs/ko/CONTRIBUTING.md)

# Contributing to Torus

Thank you for your interest in contributing to **Torus**. Before submitting code or documentation changes, please review our engineering guardrails and local verification workflow (full specification in [AGENTS.md](AGENTS.md)).

## Development Requirements

- macOS 14.0 (Sonoma) or later (Apple Silicon or Intel)
- Xcode 16+ / Swift 6 toolchain (Swift 6 Strict Concurrency enabled)
- `cc` and `python3` (for C hardware bridge tests and release preflight scripts)

## Architecture & Engineering Rules

1. **Strict Unidirectional Dependencies**:
   - `Torus` -> `TorusCore` -> `TorusHardwareBridge` (alongside the shared `TorusPowerHelperProtocol` contract).
   - Reverse dependencies are forbidden. Keep domain logic in `TorusCore` and low-level C/IOKit/Mach/SMC probes in `TorusHardwareBridge`.
2. **Honesty Policy**:
   - Hardware and system writes (DDC/CI brightness/volume, `pmset`, AppleSMC charge limits, Bluetooth adjustments) **must verify actual system return codes and read-back values**. Never fake success.
   - Follow ADR-004: never introduce background polling loops while displays are asleep or telemetry surfaces are closed.
3. **5-Language Localization Parity**:
   - Hardcoded user-facing strings are not allowed; always read copy via `OmniL10n.tr("key")` or `OmniL10n.trFormat(...)`.
   - Any added or modified key must update all five locales in `Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` (and matching `Config/*.lproj/InfoPlist.strings` for permission prompts), with zero emojis.
   - `PreferencesAndLocalizationTests.testLocalizationKeyParity` fails immediately if any key diverges across languages.

## Local Verification Workflow

Run full verification before opening a Pull Request:

```bash
# Run C hardware bridge unit tests + Swift 6 unit test suite
bash scripts/verify-local.sh

# Run full preflight (5-language parity, AppIcon, Sparkle/Cask checks, helper self-test)
bash scripts/release-preflight.sh
```

If running inside a restricted local terminal sandbox, SwiftPM `--disable-sandbox` is already configured in the verification scripts.

## Commits & Pull Requests

- Use clear semantic commit prefixes (`feat:`, `fix:`, `perf:`, `docs:`, `refactor:`, `test:`).
- Keep each PR focused on a single well-defined change and complete the verification checklist in the PR template.
- Participation is governed by our [Code of Conduct](CODE_OF_CONDUCT.md).
