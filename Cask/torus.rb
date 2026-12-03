# 模板文件 —— 不可直接发布。
# Cask 里的 sha256 :no_check 会让 Homebrew 跳过完整性校验，属于发布硬伤。
# scripts/release.sh 会在 DMG 生成后计算真实 sha256，并把 version / sha256 注入
# dist/torus.rb；只有 dist/torus.rb 才能随 GitHub Release / tap 发布。
# CI 的 Enforce release gate 会校验 dist/torus.rb 里是 64 位十六进制摘要。
cask "torus" do
  version "1.0.0"
  sha256 :no_check

  url "https://github.com/LunvexAI/Torus/releases/download/v#{version}/Torus-#{version}.dmg"
  name "Torus"
  desc "All-in-one status bar & hardware control center for macOS"
  homepage "https://github.com/LunvexAI/Torus"

  livecheck do
    url :url
    strategy :github_latest
  end

  # Package.swift 已链接 Sparkle 2.6+，但仓库不预置假 Ed25519 公钥。
  # 发布打包注入真实 SUPublicEDKey 与 appcast 后，release.sh 会将生成版 dist/torus.rb 升级为 true。
  auto_updates false
  depends_on macos: ">= :sonoma"

  app "Torus.app"

  uninstall quit: "com.torus.app"

  zap trash: [
    "~/Library/Application Support/Torus",
    "~/Library/Application Support/com.torus.app",
    "~/Library/Caches/com.torus.app",
    "~/Library/Preferences/com.torus.app.plist",
    "~/Library/Saved Application State/com.torus.app.savedState",
  ]
end
