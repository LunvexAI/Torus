> **Language**: **English** · [简体中文](docs/zh-Hans/TERMS.md) · [繁體中文](docs/zh-Hant/TERMS.md) · [日本語](docs/ja/TERMS.md) · [한국어](docs/ko/TERMS.md)

# Terms of Use & Hardware Disclaimer

Effective Date: December 13, 2026

By downloading, building, installing, or using **Torus** ("the Software") or visiting `https://torus.lunvexai.com`, you agree to the terms below in addition to the [Apache License 2.0](LICENSE).

---

## 1. Open-Source License (Apache-2.0)

Torus is distributed under the permissive **Apache License, Version 2.0** ([LICENSE](LICENSE)). You are free to use, reproduce, modify, and distribute the Software, provided that you retain copyright/license notices, include attribution notices from [NOTICE](NOTICE), document changes in modified files, and respect the Apache 2.0 patent and trademark terms (no trademark grant is conveyed by the license).

---

## 2. "AS IS" Warranty Disclaimer

AS STATED IN SECTIONS 7 AND 8 OF THE APACHE LICENSE 2.0, THE SOFTWARE IS PROVIDED **"AS IS", WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND**, EITHER EXPRESS OR IMPLIED, INCLUDING WITHOUT LIMITATION ANY WARRANTIES OR CONDITIONS OF TITLE, NON-INFRINGEMENT, MERCHANTABILITY, OR FITNESS FOR A PARTICULAR PURPOSE. IN NO EVENT SHALL ANY CONTRIBUTOR BE LIABLE FOR ANY DIRECT, INDIRECT, SPECIAL, INCIDENTAL, OR CONSEQUENTIAL DAMAGES ARISING OUT OF THE USE OR INABILITY TO USE THE SOFTWARE.

---

## 3. Low-Level Hardware & System Control Notice

Torus interacts directly with macOS hardware and power interfaces (`IOKit`, `AppleSMC`, `IOAVService` DDC/CI, `CoreAudio`, `ColorSync`, and optional `SMAppService` `pmset` commands). Because firmware, displays, docks, and Apple Silicon/Intel SMC keys vary across hardware revisions:

- **AppleSMC Charge Limits (`TorusPowerHelper`)**: Writing SMC keys (`CH0B` / `CH0C` / `BCLM`) via the optional privileged helper alters battery charging behavior until reset. Although Torus enforces safety hysteresis, automatic restoration on app exit/disable, and hardware read-back verification, **you assume full responsibility for enabling privileged power control** on your machine.
- **Keep Awake & Clamshell Mode**: Disabling system sleep (especially AC clamshell keep-awake) can increase heat generation if a laptop is placed inside an enclosed bag while powered. Monitor thermal conditions accordingly.
- **External Monitor DDC/CI & Software Gamma**: Not all hubs, cables, or monitors comply cleanly with I2C DDC/CI specifications. If hardware read-back fails or your monitor freezes on malformed VCP writes from third-party firmware, use the built-in **Software Gamma Dimming** fallback or power-cycle the display.
- **Local JSON Icon Plugins**: Although Torus strictly parses plugins as read-only JSON (`64 KB` max) without executing commands, **you are responsible for any external scripts you run on your own machine** to populate `data.json`.

---

## 4. Distribution, Signing & Community Builds

- Official source code is hosted at `https://github.com/LunvexAI/Torus`.
- Community builds released as pure **ad-hoc signed** artifacts (without paid Apple Developer ID notarization) require explicit Gatekeeper approval (`xattr -cr /Applications/Torus.app` or System Settings -> Privacy & Security -> Open Anyway).
- Using `scripts/local-resign.sh` (`"Torus Local Signer"`) creates a local code-signing certificate inside **your own login keychain solely on your Mac** to preserve TCC permissions across ad-hoc upgrades; you can revoke and delete it anytime via Keychain Access.

---

## 5. Third-Party Trademarks

Torus is an independent open-source project and is **not affiliated with, endorsed by, or sponsored by Apple Inc.** or any hardware/media vendor.

`macOS`, `Apple Silicon`, `AirPods`, `Apple Music`, `Apple Intelligence`, `AppKit`, `SwiftUI`, `Spotify`, `YouTube`, `Bilibili`, and all other product names, logos, and brands mentioned in documentation or integrations remain the property of their respective owners and are used strictly for descriptive compatibility purposes.

---

## 6. Contact

Questions regarding licensing, terms, or attributions can be directed to `torus@lunvexai.com`.
