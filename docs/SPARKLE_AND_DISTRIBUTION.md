> **Language**: **English** · [简体中文](zh-Hans/SPARKLE_AND_DISTRIBUTION.md) · [繁體中文](zh-Hant/SPARKLE_AND_DISTRIBUTION.md) · [日本語](ja/SPARKLE_AND_DISTRIBUTION.md) · [한국어](ko/SPARKLE_AND_DISTRIBUTION.md)

# Torus Distribution, Sparkle 2.x Updates & Privileged Helper Spec

This specification defines Torus's release pipeline covering **Universal 2 builds**, **Hardened Runtime signing & Apple Notarization**, **Sparkle 2.x dual-source updates (GitHub / Gitee)**, the **optional `TorusPowerHelper` daemon**, and **Homebrew Cask packaging**.

---

## 1. Packaging & Contract Overview

| Area | Specification | Details |
| :--- | :--- | :--- |
| **Bundle Layout** | `Torus.app/Contents` | Includes `MacOS/Torus`, `Frameworks/Sparkle.framework`, `Library/LaunchServices/TorusPowerHelper`, `Library/LaunchDaemons/com.torus.powerhelper.plist`, `Resources/AppIcon.icns`, `Resources/Torus_Torus.bundle`, and 5-locale `InfoPlist.strings` |
| **Architectures** | Universal 2 (`arm64` + `x86_64`) | Built via `swift build -c release --arch arm64 --arch x86_64`; `release.sh` verifies slices on both `Torus` and `TorusPowerHelper` |
| **Minimum OS** | macOS 14.0 Sonoma | Aligned across `Package.swift`, `Config/Info.plist`, and `Cask/torus.rb` |
| **Menu Bar Mode** | `LSUIElement = true` | Menu bar resident by default; Dock tile can be enabled in Settings |
| **Auto-Update** | **Sparkle 2.x (Key-Gated)** | `Package.swift` links Sparkle `>= 2.6.0`; activates `SPUStandardUpdaterController` only when a real 32-byte Base64 `SUPublicEDKey` and HTTPS `SUFeedURL` are injected at build time, falling back honestly to GitHub Releases checks otherwise |
| **Power Helper** | **Optional LaunchDaemon (XPC v4)** | Activated solely via user approval (`SMAppService.daemon`); executes bounded 3s `pmset` power-mode / clamshell-awake controls and verified AppleSMC charge limits with strict `SecCode` client verification |
| **Distribution** | GitHub Releases + Homebrew Cask | DMG + `.sha256` + `dist/torus.rb` + optional `dist/appcast.xml` |
| **Signing Boundary** | Ad-hoc requires explicit opt-in | `REQUIRE_SIGNING=0` outputs pure ad-hoc builds (`--sign -`) without `.release-ready`; signed/notarized production builds require Developer ID + notary credentials |

---

## 2. Hard Release Gate (`scripts/release.sh`)

`scripts/release.sh` defaults to `REQUIRE_SIGNING=1` and exits immediately if signing/notary credentials are absent—never silently disguising an ad-hoc build as a notarized release.

Required environment variables for notarized builds:
- `DEVELOPER_ID_APPLICATION`: Developer ID Application certificate identity;
- `NOTARY_KEYCHAIN_PROFILE`: Keychain profile stored via `xcrun notarytool store-credentials`.

Optional Sparkle EdDSA injection variables:
- `SPARKLE_PUBLIC_ED_KEY`: 32-byte Base64 Ed25519 public key (private key remains strictly in CI secrets);
- `SPARKLE_FEED_URL`: Production appcast URL;
- `SPARKLE_ED_SIGNATURE` / `SPARKLE_DOWNLOAD_URL`: EdDSA enclosure signature and download URL.

For open-source community ad-hoc packaging, run `VERSION=1.0.0 REQUIRE_SIGNING=0 bash scripts/release.sh`.

---

## 3. Homebrew Cask Workflow

`../Cask/torus.rb` is a **template** (`sha256 :no_check`, `auto_updates false`). After building and hashing the DMG, `scripts/release.sh` writes `dist/torus.rb` with the real SHA-256 digest (and enables `auto_updates true` only when Sparkle keys and `dist/appcast.xml` are present).

---

## 4. Public Messaging Boundaries

- Minimum macOS requirement: **macOS 14.0 Sonoma or later**;
- Signing honesty: only artifacts passing Section 2 with `dist/.release-ready` may be labeled "Developer ID signed and notarized"; ad-hoc community builds must be labeled clearly as ad-hoc;
- `TorusPowerHelper`: strictly optional and off by default, performing privileged writes only after explicit user registration and macOS Login Items approval.
