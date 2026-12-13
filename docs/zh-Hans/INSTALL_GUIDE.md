> **语言**: [English](../INSTALL_GUIDE.md) · **简体中文** · [繁體中文](../zh-Hant/INSTALL_GUIDE.md) · [日本語](../ja/INSTALL_GUIDE.md) · [한국어](../ko/INSTALL_GUIDE.md)

# Torus（环枢）安装与本机固定签名保姆级指南

由于 Torus 目前作为个人/社区开源项目免费发布，尚未接入付费的 Apple Developer ID 签名与公证服务（每年 \$99）。这份文档会用最简单直白的步骤，帮你顺畅完成首次安装，并解决「以后覆盖升级新版时定位/蓝牙权限丢失」的问题。

---

## 一、30 秒快速安装（适合大多数首次体验用户）

如果你只是想先把 Torus 跑起来看看效果，按下面 4 步即可，**全程不需要懂任何代码或证书**：

1. **下载安装包**：从 [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) 下载最新的 `Torus-*.dmg` 文件并双击打开。
2. **拖入应用程序**：在弹出的 DMG 窗口里，把 **Torus.app** 拖进旁边的 **Applications（应用程序）** 文件夹图标里。
3. **解除系统初次拦截**：因为社区版没有 Apple 官方公证，第一次打开时系统可能会提示 **“无法验证开发者”** 或 **“Torus 已损坏，无法打开”**（这是 macOS 的正常安全机制，应用本身并没有损坏）。任选下面一种方法放行即可：
   - **方法 1（纯鼠标点一点，适合不想开终端的用户）**：
     1. 先双击运行一次「应用程序」里的 **Torus**，系统弹窗后点 **取消 / 完成**。
     2. 打开 Mac 的 **系统设置 → 隐私与安全性**，页面一直往下拉到最底部的 **安全性** 区域。
     3. 你会看到 **“已阻止使用 Torus，因为无法验证开发者”**，点击旁边的 **仍要打开**，输入开机密码或按触控 ID 即可。
   - **方法 2（终端一行命令搞定，推荐）**：
     1. 按 `Command (⌘) + 空格`，输入 `终端`（或 `Terminal`）并回车。
     2. 复制下面这行命令粘贴到终端里，按回车执行：
        ```bash
        xattr -cr /Applications/Torus.app && open /Applications/Torus.app
        ```
4. **按需开启权限**：应用启动后顶部菜单栏会出现环枢图标。如果需要显示当前 Wi-Fi 名称和蓝牙耳机电量，按应用内引导点「前往授权」打开对应开关即可。

---

## 二、为什么覆盖升级新版后，之前授权过的定位和蓝牙会失效？

很多用户会发现一个现象：**“上次已经允许过定位和蓝牙了，怎么今天覆盖安装新版后，设置里又提示未授权？”**

这并不是 Torus 的 Bug，而是苹果 macOS 隐私保护机制（TCC）的强制规则：
- 没有 Apple 付费账号打包出来的应用，默认采用「临时签名（ad-hoc）」。
- 临时签名没有固定的开发者身份证，macOS 只能记住软件上一次的**文件内容指纹（cdhash）**。
- 每次软件更新代码并重新打包，新版本的指纹就会变化；你覆盖安装后，系统看到指纹对不上，就会出于安全考虑让旧版本的定位、蓝牙和辅助功能授权全部失效。

**解决办法很简单**：只要在这台 Mac 上用「一张属于你自己的本机固定证书」给 Torus 签一次名（以后升级时也用这同一张证书），系统每次都会认出是同一个应用，授权就再也不会掉了。

---

## 三、一劳永逸 —— 方案 A：一键本机固定签名脚本（最省心，强烈推荐）

我们在 DMG 安装包和源码仓库里都内置了透明开源的 `Local-Sign-Torus.command`（即 [scripts/local-resign.sh](../../scripts/local-resign.sh)）。**你不需要自己研究怎么建证书**，只需复制粘贴一条命令即可。

### 操作步骤

1. **先把应用拖进「应用程序」**：确保已经把 DMG 里的 **Torus.app** 拖到 **Applications（应用程序）** 里。
2. **打开终端运行一条命令**：按 `Command (⌘) + 空格` 搜索打开「终端」，根据你的方式任选一行运行：
   - **如果你是从 DMG 安装的（保持 DMG 处于打开挂载状态）**：
     ```bash
     bash /Volumes/Torus*/Local-Sign-Torus.command
     ```
   - **如果你是从源码仓库下载的**：
     ```bash
     bash scripts/local-resign.sh
     ```
3. **配合系统弹窗点确认（仅第一次需要）**：
   - 脚本会自动在你的「登录钥匙串」里生成一张名为 `Torus Local Signer`、有效期 10 年的本地证书。
   - 接着系统会弹出一个 **“钥匙串信任设置”** 确认窗，**直接输入你的 Mac 锁屏密码或按触控 ID 确认**。
   - 安全说明：这张证书的权限被严格限定为 **仅用于代码签名（codeSigning）**，完全不会影响网页浏览器证书，也不会向外部发送任何数据，更不需要 `sudo` 管理员权限。
4. **完成**：脚本会自动清理下载隔离标记、把应用主体和内部插件（`Sparkle`、`TorusPowerHelper`）全部签好名、校验通过并重新启动 Torus。

### 以后发布新版本怎么升级不掉权限？

1. 下载新版 `.dmg`，把新 **Torus.app** 拖进 **Applications（应用程序）** 选择 **替换**。
2. 在启动应用前（或启动后），再在终端运行一次同一条命令：
   ```bash
   bash /Volumes/Torus*/Local-Sign-Torus.command
   ```
3. 脚本会自动检测到你 Mac 上已有的 `Torus Local Signer` 证书并直接复用（不再弹窗建新证书），**原有定位、蓝牙、辅助功能权限全部自动保留**。

### 如何彻底删除这个本地证书？（完全可逆）

如果你以后不想再使用，随时可以彻底清理：
1. 打开 Mac 自带的 **钥匙串访问（Keychain Access）**。
2. 在右上角搜索框输入 `Torus Local Signer`。
3. 选中搜出来的证书和同名私钥，右键删除即可。

---

## 四、完全手动操作 —— 方案 B：自己用「钥匙串访问」创建证书并签名（不运行脚本）

如果你习惯完全由自己手动点击、不想运行脚本，也可以按下面 5 步纯手动完成（全程约 2 分钟）：

### 第 1 步：打开钥匙串访问
按 `Command (⌘) + 空格`，输入 `钥匙串访问`（英文系统输入 `Keychain Access`）并回车打开。如果弹出选择新旧界面，选打开「钥匙串访问」。

### 第 2 步：启动证书助理
点击屏幕最顶部菜单栏的：**钥匙串访问 → 证书助理 → 创建证书…**

### 第 3 步：填写本地代码签名证书信息
在弹出窗口中严格按以下 3 项填写（其它保持默认）：
- **名称**：`Torus Local Signer`
- **身份类型**：`自签名根证书`
- **证书类型**：**`代码签名`**（这一项一定要改成「代码签名」，不要留成默认）

点击 **创建** → 提示「将要创建自签名根证书」时点 **继续** → 提示创建成功后点 **完成**。

### 第 4 步：设置信任规则
1. 回到钥匙串访问主窗口，在左上角选中 **登录**，分类选中 **我的证书**（或直接在右上角搜索 `Torus Local Signer`）。
2. 双击刚才新建的 **Torus Local Signer** 证书（注意是带图标的证书条目）。
3. 点开 **信任** 左侧的小三角，只将 **代码签名** 这一行从「使用系统默认」改为 **始终信任**。
4. 关闭这个详情小窗，系统会提示输入 Mac 登录密码或按触控 ID 保存设置。

### 第 5 步：在终端用你的新证书签署应用
打开 **终端（Terminal）**，把下面整段命令**完整复制粘贴**进去按回车即可（必须先签内部组件再签主程序，不能省略参数，否则 Sparkle 更新组件或应用权限会出错）：

```bash
# 1. 如果 Torus 正在运行先退出，并清除下载隔离属性
osascript -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
xattr -cr /Applications/Torus.app

# 2. 按由内向外顺序签署内嵌框架与辅助进程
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

# 3. 保留原有 Entitlements 权限声明签署主程序，并验证签名树
codesign --force --preserve-metadata=entitlements --sign "$CERT" /Applications/Torus.app
codesign --verify --strict --deep /Applications/Torus.app
open /Applications/Torus.app
```

看到没有报错且 Torus 自动重启打开，即表示本机固定签名成功。以后下载新版覆盖到 `/Applications` 后，只需再粘贴执行第 5 步这段命令即可继续保留全部权限。

---

## 五、常见问题与能力边界

1. **为什么之前没用固定签名、今天换用本地自签证书后，刚换上的这一次还是要重新授权一次？**
   因为系统这次会从旧的「临时哈希身份」切换到「你的本地证书身份」。**这次重新授权完成后，以后只要一直用这同一张本地证书签名升级，就不会再失效了。**
2. **去系统设置看「定位服务 / 蓝牙 / 辅助功能」里 Torus 的开关明明是开着的，但应用里依然提示未授权怎么办？**
   这是系统缓存了旧版本签名造成的界面残留。前往 **系统设置 → 隐私与安全性** 对应项中，把 **Torus** 开关**先关闭再重新打开**（在「辅助功能」中请选中 Torus 点左下角 **`-`** 删除，再点 **`+`** 重新添加 `/Applications/Torus.app`），然后重启应用即可恢复。
3. **本地自签证书有哪些边界需要了解？**
   - 本机自签证书**仅在你创建该证书的这台 Mac 上生效**，不能打包发给其他人的电脑免签打开。
   - **可选特权电源助手（`TorusPowerHelper`）**：在较新的 macOS 上，`SMAppService` 特权守护进程通常仍需要正式的 Apple Developer ID 签名公证才会被系统登录项审批通过。即使不启用特权助手，电池信息卡内也会诚实提供直达「系统设置 → 电池」的快捷跳转按钮，不影响主控制台其它全部模块功能。
