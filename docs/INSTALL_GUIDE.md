> **Language**: **English** · [简体中文](zh-Hans/INSTALL_GUIDE.md) · [繁體中文](zh-Hant/INSTALL_GUIDE.md) · [日本語](ja/INSTALL_GUIDE.md) · [한국어](ko/INSTALL_GUIDE.md)

# Torus Installation & Local Self-Signing Guide

Because Torus is currently distributed free of charge as a community open-source project without a paid Apple Developer ID signing and notarization certificate, this guide walks you through smooth first-time installation and explains how to keep Location, Bluetooth, and Accessibility permissions intact across overwrite upgrades.

---

## 1. 30-Second Quick Install (Recommended for First-Time Users)

If you simply want to get Torus running right away, follow these 4 steps—no coding or certificate knowledge required:

1. **Download the Installer**: Download the latest `Torus-*.dmg` from [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) and double-click to mount it.
2. **Move to Applications**: Drag **Torus.app** into the **Applications** folder shortcut inside the DMG window.
3. **Allow First-Launch Gatekeeper Check**: Because community builds use ad-hoc signing instead of Apple Notarization, macOS may show *"Torus cannot be opened because the developer cannot be verified"* or *"Torus is damaged and can't be opened"* (this is normal macOS Gatekeeper behavior—the bundle itself is intact). Approve it using either method below:
   - **Option 1 (UI Only)**:
     1. Double-click **Torus** in `/Applications` once, then click **Cancel / Done** on the prompt.
     2. Open **System Settings -> Privacy & Security** and scroll to the **Security** section at the bottom.
     3. Next to *"Torus was blocked from use because it is not from an identified developer"*, click **Open Anyway** and confirm with Touch ID or your login password.
   - **Option 2 (One Terminal Command, Recommended)**:
     1. Press `Command (⌘) + Space`, type `Terminal`, and press Return.
     2. Paste and run:
        ```bash
        xattr -cr /Applications/Torus.app && open /Applications/Torus.app
        ```
4. **Grant Optional Permissions on Demand**: The Torus icon will appear in your menu bar. To show active Wi-Fi SSIDs or AirPods battery levels, follow the in-app prompts to authorize only the permissions you want.

---

## 2. Why Do Location & Bluetooth Permissions Reset After Overwrite Upgrades?

This is not a Torus bug—it is enforced by macOS Privacy Protection (TCC):
- Community builds without a paid Apple Developer certificate use temporary **ad-hoc** signing (`--sign -`).
- Without a fixed developer identity, macOS records only the app binary's hash (`cdhash`).
- Each new version changes the binary hash, so after an overwrite update macOS invalidates earlier Location, Bluetooth, and Accessibility grants as a security precaution.

**The fix is simple**: sign Torus on your own Mac using one persistent local certificate created inside your own login keychain, and reuse that same certificate when upgrading.

---

## 3. Set Once & Forget — Option A: Bundled Local Self-Signing Script (Recommended)

Both the DMG release and the source repository include the open-source script `Local-Sign-Torus.command` ([scripts/local-resign.sh](../scripts/local-resign.sh)). You do not need to create certificates manually:

### Steps

1. **Move Torus to Applications first**: Make sure **Torus.app** is copied into `/Applications`.
2. **Run one command in Terminal**:
   - **If installing from the mounted DMG**:
     ```bash
     bash /Volumes/Torus*/Local-Sign-Torus.command
     ```
   - **If building from source**:
     ```bash
     bash scripts/local-resign.sh
     ```
3. **Approve the Keychain Trust Prompt (First Time Only)**:
   - The script creates a 10-year local certificate named `Torus Local Signer` in your login keychain.
   - When macOS asks to trust the certificate, authenticate with your Mac password or Touch ID.
   - Security note: This certificate is scoped strictly to **Code Signing (`codeSigning`)**. It does not affect web/TLS certificates, requires no `sudo`, and never leaves your Mac.
4. **Done**: The script clears quarantine flags, signs inner frameworks (`Sparkle`, `TorusPowerHelper`) and the main app from inside out, verifies the signature, and relaunches Torus.

### Keeping Permissions on Future Upgrades

1. Download the new `.dmg`, drag **Torus.app** into `/Applications`, and click **Replace**.
2. Run the same command once more:
   ```bash
   bash /Volumes/Torus*/Local-Sign-Torus.command
   ```
3. The script detects your existing `Torus Local Signer` certificate and reuses it without prompting to create a new one—preserving your Location, Bluetooth, and Accessibility permissions.

### How to Remove the Local Certificate Completely (100% Reversible)

1. Open **Keychain Access** on your Mac.
2. Search for `Torus Local Signer` in the top-right search bar.
3. Right-click and delete the certificate and matching private key.

---

## 4. Manual Option B: Create & Apply a Local Certificate via Keychain Access

If you prefer performing every step manually without running scripts:

1. Open **Keychain Access** (`Command + Space` -> `Keychain Access`).
2. From the menu bar, select **Keychain Access -> Certificate Assistant -> Create a Certificate...**.
3. Fill in strictly:
   - **Name**: `Torus Local Signer`
   - **Identity Type**: `Self Signed Root`
   - **Certificate Type**: **`Code Signing`**
4. Click **Create** -> **Continue** -> **Done**.
5. In the **login** keychain -> **My Certificates**, double-click `Torus Local Signer`, expand **Trust**, and set **Code Signing** to **Always Trust**, then close the window and authenticate.
6. Run the following commands in Terminal to sign inside-out while preserving entitlements:

```bash
osascript -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
xattr -cr /Applications/Torus.app

CERT="Torus Local Signer"
SPARKLE="/Applications/Torus.app/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  find "$SPARKLE" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r | while read -r item; do
    codesign --force --sign "$CERT" "$item"
  done
  [ -f "$SPARKLE/Versions/B/Autoupdate" ] && codesign --force --sign "$CERT" "$SPARKLE/Versions/B/Autoupdate"
  codesign --force --sign "$CERT" "$SPARKLE"
fi
[ -f "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper" ] && \
  codesign --force --sign "$CERT" "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper"

codesign --force --preserve-metadata=entitlements --sign "$CERT" /Applications/Torus.app
codesign --verify --strict --deep /Applications/Torus.app
open /Applications/Torus.app
```

---

## 5. FAQ & Boundaries

1. **Why do permissions reset one last time when switching from ad-hoc to `Torus Local Signer`?**
   macOS sees a transition from the old temporary binary hash to your new local certificate identity. Once granted under `Torus Local Signer`, subsequent upgrades signed with that same certificate retain permissions automatically.
2. **A toggle in System Settings is ON, yet Torus still reports unauthorized?**
   Toggle the **Torus** switch off and back on in **System Settings -> Privacy & Security** (for **Accessibility**, remove Torus with **`-`** and re-add `/Applications/Torus.app` with **`+`**), then restart Torus.
3. **Boundaries of Local Self-Signing**:
   - A local self-signed certificate works **only on the Mac where you created it**;
   - **Optional `TorusPowerHelper`**: On modern macOS releases, `SMAppService` privileged `LaunchDaemon` registration typically still requires an Apple Developer ID signature and notarization. Even without `TorusPowerHelper`, the battery card provides a direct shortcut to **System Settings -> Battery** while all other cockpit modules work normally.
