import XCTest
@testable import TorusCore

final class TierOneTwoRoadmapTests: XCTestCase {

    // MARK: - 1. 截图自动收纳过滤与路径解析

    func testScreenshotFileFilterMatchesLocalizedAndStandardNamesButSkipsHiddenAndNonImages() {
        XCTAssertTrue(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "Screenshot 2026-12-05 at 21.10.00.png"))
        XCTAssertTrue(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "Screen Shot 2026-12-05 at 21.10.00.png"))
        XCTAssertTrue(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "截屏2026-12-05 21.10.00.png"))
        XCTAssertTrue(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "螢幕截圖 2026-12-05.png"))
        XCTAssertTrue(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "Bildschirmfoto 2026-12-05.jpg"))

        XCTAssertFalse(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: ".Screenshot 2026-12-05 at 21.10.00.png"))
        XCTAssertFalse(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "Screenshot 2026-12-05.txt"))
        XCTAssertFalse(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "notes.png"))
        XCTAssertFalse(OmniScreenshotFileFilter.isScreenshotCandidate(fileName: "Screenshot.part"))
    }

    // MARK: - 2. 启动项与后台代理审查

    func testStartupItemsParserHandlesPlistLaunchctlAndRootReadOnlyBoundary() async throws {
        let launchctlOutput = """
        PID\tStatus\tLabel
        -\t0\tcom.example.idle
        4321\t0\tcom.example.running
        """
        let listMap = OmniStartupItemsParser.parseLaunchctlList(launchctlOutput)
        XCTAssertEqual(listMap["com.example.running"] ?? nil, 4321)
        XCTAssertTrue(listMap.keys.contains("com.example.idle"))
        XCTAssertNil(listMap["com.example.idle"] ?? Int32(0))

        let disabledOutput = """
        disabled services = {
        \t"com.example.disabled" => disabled
        \t"com.example.enabled" => enabled
        }
        """
        let overrides = OmniStartupItemsParser.parseDisabledOverrides(disabledOutput)
        XCTAssertEqual(overrides["com.example.disabled"], true)
        XCTAssertEqual(overrides["com.example.enabled"], false)

        let plistDict: [String: Any] = [
            "Label": "com.torus.helper",
            "ProgramArguments": ["/usr/local/bin/helper", "--daemon"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        let parsed = OmniStartupItemsParser.parsePlistData(
            plistData,
            plistPath: "/Users/test/Library/LaunchAgents/com.torus.helper.plist",
            domain: .userAgent
        )
        XCTAssertEqual(parsed?.label, "com.torus.helper")
        XCTAssertEqual(parsed?.executablePath, "/usr/local/bin/helper")
        XCTAssertEqual(parsed?.runAtLoad, true)
        XCTAssertEqual(parsed?.keepAlive, false)

        // 系统守护进程/全局代理禁止非特权修改或移至废纸篓，必须诚实返回 requiresAdministrator
        let rootItem = OmniStartupItem(
            label: "com.apple.system.test",
            displayName: "System Test",
            plistPath: "/Library/LaunchDaemons/com.apple.system.test.plist",
            executablePath: "/usr/libexec/test",
            domain: .systemDaemon,
            isRunning: true,
            pid: 120,
            isDisabled: false,
            runAtLoad: true,
            keepAlive: true,
            signatureTrust: .apple,
            signingAuthority: "Apple"
        )
        XCTAssertFalse(rootItem.domain.canModifyWithoutRoot)
        let provider = OmniStartupItemsProvider()
        let toggleResult = await provider.setItemEnabled(rootItem, enabled: false)
        let trashResult = await provider.moveItemToTrash(rootItem)
        if case .requiresAdministrator = toggleResult { } else {
            XCTFail("Expected requiresAdministrator for root LaunchDaemon toggle")
        }
        if case .requiresAdministrator = trashResult { } else {
            XCTFail("Expected requiresAdministrator for root LaunchDaemon trash")
        }
    }

    func testStartupItemsPrintServicesParserAndScheduleFormatting() throws {
        let printOutput = """
        system = {
            type = system
            services = {
                  766      - \tcom.apple.runningboardd
                    0      - \tcom.apple.idlehelper
                 4128     15 \tcom.vendor.updater
            }
        }
        """
        let parsedServices = OmniStartupItemsParser.parseLaunchctlPrintServices(printOutput)
        XCTAssertEqual(parsedServices["com.apple.runningboardd"] ?? nil, 766)
        XCTAssertTrue(parsedServices.keys.contains("com.apple.idlehelper"))
        XCTAssertNil(parsedServices["com.apple.idlehelper"] ?? Int32(0))
        XCTAssertEqual(parsedServices["com.vendor.updater"] ?? nil, 4128)

        XCTAssertEqual(
            OmniStartupItemsParser.cleanDeveloperName(from: "Developer ID Application: Docker Inc (9BNSXJN65R)"),
            "Docker Inc"
        )
        XCTAssertEqual(
            OmniStartupItemsParser.cleanDeveloperName(from: "Apple Development: John Doe (A1B2C3D4E5)"),
            "John Doe"
        )
        XCTAssertEqual(
            OmniStartupItemsParser.formatScheduleSummary(from: ["StartInterval": 3600]),
            "每 1h"
        )
        XCTAssertEqual(
            OmniStartupItemsParser.formatScheduleSummary(from: ["StartInterval": 300]),
            "每 5m"
        )
        XCTAssertEqual(
            OmniStartupItemsParser.formatScheduleSummary(from: ["StartCalendarInterval": ["Hour": 3]]),
            "定时计划"
        )
    }

    func testStartupItemsMasqueradingDetectionSearchByPIDAndBackup() throws {
        let genuineApple = OmniStartupItem(
            label: "com.apple.authentic.agent",
            displayName: "authentic",
            plistPath: "/System/Library/LaunchAgents/com.apple.authentic.agent.plist",
            executablePath: "/usr/libexec/authentic",
            domain: .globalAgent,
            isRunning: true,
            pid: 200,
            isDisabled: false,
            runAtLoad: true,
            keepAlive: false,
            signatureTrust: .apple,
            signingAuthority: "Apple"
        )
        XCTAssertFalse(genuineApple.isMasquerading)
        XCTAssertFalse(genuineApple.hasSecurityAlert)

        let fakeApple = OmniStartupItem(
            label: "com.apple.fakeupdater.agent",
            displayName: "fakeupdater",
            plistPath: "/Users/test/Library/LaunchAgents/com.apple.fakeupdater.agent.plist",
            executablePath: "/tmp/evil",
            domain: .userAgent,
            isRunning: true,
            pid: 9876,
            isDisabled: false,
            runAtLoad: true,
            keepAlive: true,
            signatureTrust: .untrustedCertificate,
            signingAuthority: "SelfSigned Root"
        )
        XCTAssertTrue(fakeApple.isMasquerading, "com.apple.* 前缀但未锚定 Apple 根 CA 必须被标为疑似伪装")
        XCTAssertTrue(fakeApple.hasSecurityAlert)

        let items = [genuineApple, fakeApple]
        let byPID = OmniStartupItemsParser.filterItems(items, query: "9876", domain: nil, mode: .all)
        XCTAssertEqual(byPID.map(\.label), ["com.apple.fakeupdater.agent"])

        let alertsOnly = OmniStartupItemsParser.filterItems(items, query: "", domain: nil, mode: .alerts)
        XCTAssertEqual(alertsOnly.map(\.label), ["com.apple.fakeupdater.agent"])

        // 二进制 plist 转可读 XML 与删前自动本地备份验证
        let sampleDict: [String: Any] = ["Label": "com.torus.backup.sample", "StartInterval": 1800]
        let binaryPlist = try PropertyListSerialization.data(fromPropertyList: sampleDict, format: .binary, options: 0)
        let xml = try XCTUnwrap(OmniStartupItemsParser.renderReadablePlistXML(from: binaryPlist))
        XCTAssertTrue(xml.contains("<key>Label</key>"))
        XCTAssertTrue(xml.contains("com.torus.backup.sample"))

        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("torus-startup-test-\(UUID().uuidString)", isDirectory: true)
        let sourcePlist = tempRoot.appendingPathComponent("com.torus.sample.plist")
        let backupRoot = tempRoot.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try binaryPlist.write(to: sourcePlist)

        let backedUpURL = try OmniStartupItemsProvider.backupPlist(atPath: sourcePlist.path, into: backupRoot)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backedUpURL.path))
        XCTAssertEqual(try Data(contentsOf: backedUpURL), binaryPlist)
    }

    // MARK: - 4. Now Playing 解析边界

    func testNowPlayingParserValidatesPipeDelimitedOutput() {
        let valid = OmniNowPlayingParser.parseAppleScriptOutput("playing||Midnight City||M83", playerName: "Music")
        XCTAssertEqual(valid?.isPlaying, true)
        XCTAssertEqual(valid?.title, "Midnight City")
        XCTAssertEqual(valid?.artist, "M83")
        XCTAssertEqual(valid?.playerName, "Music")

        // 6 字段扩展输出解析（Apple Music 秒数与 Spotify 毫秒时长归一化）
        let extendedMusic = OmniNowPlayingParser.parseAppleScriptOutput(
            "playing||OAOA (现在就是永远)||五月天||第二人生||245.5||92.0",
            playerName: "Music"
        )
        XCTAssertEqual(extendedMusic?.album, "第二人生")
        XCTAssertEqual(extendedMusic?.subtitleText, "五月天 · 第二人生")
        XCTAssertEqual(extendedMusic?.durationSeconds ?? 0, 245.5, accuracy: 0.01)
        XCTAssertEqual(extendedMusic?.positionSeconds ?? 0, 92.0, accuracy: 0.01)
        XCTAssertEqual(extendedMusic?.formattedPosition, "1:32")
        XCTAssertEqual(extendedMusic?.formattedDuration, "4:05")
        XCTAssertGreaterThan(extendedMusic?.progressFraction ?? 0, 0.35)
        XCTAssertLessThan(extendedMusic?.progressFraction ?? 1, 0.40)

        let spotifyMs = OmniNowPlayingParser.parseAppleScriptOutput(
            "paused||Time||Pink Floyd||The Dark Side of the Moon||413000||65.0",
            playerName: "Spotify"
        )
        XCTAssertEqual(spotifyMs?.isPlaying, false)
        XCTAssertEqual(spotifyMs?.durationSeconds ?? 0, 413.0, accuracy: 0.1)
        XCTAssertEqual(spotifyMs?.formattedDuration, "6:53")
        XCTAssertEqual(spotifyMs?.compactMenuBarLabel, "Time")

        XCTAssertNil(OmniNowPlayingParser.parseAppleScriptOutput("", playerName: "Spotify"))
        XCTAssertNil(OmniNowPlayingParser.parseAppleScriptOutput("paused||   ||Artist", playerName: "Music"))
    }

    // MARK: - 5. 向后兼容默认值、TCC 安全边界与按需休眠策略

    func testDefaultsRespectZeroPermissionBoundariesAndLegacyDecodingCompatibility() throws {
        var defaultScene = OmniSceneState()
        XCTAssertTrue(defaultScene.showsNowPlayingMediaBar)
        XCTAssertFalse(defaultScene.readsRunningMediaTrackInfo, "读取播放曲目默认关闭以避免启动即触发 Automation TCC")
        XCTAssertFalse(defaultScene.showsNowPlayingCapsule, "正在播放菜单栏胶囊默认关闭，按需开启")
        XCTAssertFalse(defaultScene.clipboardPreferences.autoCollectScreenshots)
        XCTAssertFalse(defaultScene.clipboardPreferences.movesCollectedScreenshotsToTrash)

        // 正在播放胶囊布局宽度与持久化往返校验（紧凑宽度 + 无元数据收缩为紧凑小图标）
        let activeNowPlayingW = OmniStatusBarStripLayout.slotWidth(
            for: .nowPlaying,
            iconSizePt: 18,
            nowPlayingHasMetadata: true
        )
        XCTAssertGreaterThanOrEqual(activeNowPlayingW, 46.0)
        XCTAssertLessThanOrEqual(activeNowPlayingW, 56.0)
        XCTAssertEqual(
            OmniStatusBarStripLayout.slotWidth(
                for: .nowPlaying,
                iconSizePt: 18,
                nowPlayingHasMetadata: false
            ),
            16.0,
            accuracy: 0.1
        )
        XCTAssertEqual(
            OmniNowPlayingSnapshot(isPlaying: true, title: "晴天", artist: "周杰伦", playerName: "Music").marqueeMenuBarLabel,
            "晴天 · 周杰伦"
        )
        defaultScene.setCapsuleEnabled(.nowPlaying, true)
        XCTAssertTrue(defaultScene.showsNowPlayingCapsule)
        XCTAssertTrue(defaultScene.activeMenuBarCapsules.contains(.nowPlaying))

        let savedPrefs = OmniPreferencesStore.AppearancePreferences(scene: defaultScene)
        let savedData = try JSONEncoder().encode(savedPrefs)
        let restoredPrefs = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: savedData)
        XCTAssertTrue(restoredPrefs.showsNowPlayingCapsule)
        var restoredScene = OmniSceneState()
        restoredPrefs.apply(to: &restoredScene)
        XCTAssertTrue(restoredScene.showsNowPlayingCapsule)
        XCTAssertEqual(OmniPanelRoute.nowPlayingDetails.rawValue, "nowPlayingDetails")

        // 模拟含已废弃字段（如 showsAIQuotaCapsule / enablesTopEdgeDropShelf）或缺失新字段的旧磁盘偏好 JSON 反序列化
        let fullData = try JSONEncoder().encode(OmniPreferencesStore.Preferences())
        var jsonObj = try XCTUnwrap(try JSONSerialization.jsonObject(with: fullData) as? [String: Any])
        jsonObj.removeValue(forKey: "hotKeyCaptureRegionToPin")
        jsonObj.removeValue(forKey: "hotKeyCaptureRegionToOCR")
        if var appearanceObj = jsonObj["appearance"] as? [String: Any] {
            appearanceObj["showsAIQuotaCapsule"] = true
            appearanceObj["enablesTopEdgeDropShelf"] = true
            appearanceObj.removeValue(forKey: "showsNowPlayingMediaBar")
            appearanceObj.removeValue(forKey: "readsRunningMediaTrackInfo")
            appearanceObj.removeValue(forKey: "showsNowPlayingCapsule")
            jsonObj["appearance"] = appearanceObj
        }
        let legacyData = try JSONSerialization.data(withJSONObject: jsonObj)
        let decodedPrefs = try JSONDecoder().decode(OmniPreferencesStore.Preferences.self, from: legacyData)
        XCTAssertTrue(decodedPrefs.appearance.showsNowPlayingMediaBar)
        XCTAssertFalse(decodedPrefs.appearance.readsRunningMediaTrackInfo)
        XCTAssertFalse(decodedPrefs.appearance.showsNowPlayingCapsule)
        XCTAssertNil(decodedPrefs.hotKeyCaptureRegionToPin)
        XCTAssertNil(decodedPrefs.hotKeyCaptureRegionToOCR)

        // 历史排序列表中残存的已移除模块 rawValue 需自动忽略并补全当前合法模块
        let normalizedWithObsolete = OmniPopupSectionOrder.normalized(["aiQuota", "awake", "battery"])
        XCTAssertEqual(normalizedWithObsolete.first, .awake)
        XCTAssertEqual(normalizedWithObsolete.count, OmniPopupSection.allCases.count)
    }

    func testModuleResourcePolicyEnforcesDormancyForNewBackgroundServices() {
        var dormantScene = OmniSceneState()
        dormantScene.enabledPopupSections = [.awake, .volume]
        dormantScene.clipboardPreferences.autoCollectScreenshots = false
        dormantScene.showsNowPlayingCapsule = false

        let dormantServices = OmniModuleResourcePolicy.requiredServices(
            for: dormantScene,
            hotKeys: [:]
        )
        XCTAssertFalse(dormantServices.contains(.screenshotWatcher))
        XCTAssertFalse(dormantServices.contains(.nowPlaying))

        // 仅当开启对应能力或注册相关全局快捷键时按需激活
        var activeScene = dormantScene
        activeScene.clipboardPreferences.autoCollectScreenshots = true
        activeScene.showsNowPlayingCapsule = true
        let activeServices = OmniModuleResourcePolicy.requiredServices(
            for: activeScene,
            hotKeys: [.captureRegionToPin: OmniHotKeyCombo(keyCode: 18, modifiers: 768)]
        )
        XCTAssertTrue(activeServices.contains(.screenshotWatcher))
        XCTAssertTrue(activeServices.contains(.nowPlaying))
    }

    // MARK: - 6. 菜单栏往复跑马灯与按路由自适应面板尺寸

    func testMarqueeOffsetCalculatorAndPanelSizeResolver() {
        // 未溢出时恒返回 0
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(textWidth: 64, viewportWidth: 80, elapsedSeconds: 3.0),
            0.0,
            accuracy: 0.001
        )

        // overflow = 60, speed = 20 -> travel = 3.0s, pause = 1.0s, cycle = 8.0s
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(
                textWidth: 140, viewportWidth: 80, elapsedSeconds: 0.5, edgePauseSeconds: 1.0, scrollSpeedPtPerSec: 20
            ),
            0.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(
                textWidth: 140, viewportWidth: 80, elapsedSeconds: 2.5, edgePauseSeconds: 1.0, scrollSpeedPtPerSec: 20
            ),
            30.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(
                textWidth: 140, viewportWidth: 80, elapsedSeconds: 4.5, edgePauseSeconds: 1.0, scrollSpeedPtPerSec: 20
            ),
            60.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(
                textWidth: 140, viewportWidth: 80, elapsedSeconds: 6.5, edgePauseSeconds: 1.0, scrollSpeedPtPerSec: 20
            ),
            30.0,
            accuracy: 0.001
        )
        // 跨周期回归起点停顿
        XCTAssertEqual(
            OmniMarqueeOffsetCalculator.pingPongOffset(
                textWidth: 140, viewportWidth: 80, elapsedSeconds: 8.2, edgePauseSeconds: 1.0, scrollSpeedPtPerSec: 20
            ),
            0.0,
            accuracy: 0.001
        )

        // 面板尺寸按路由精确匹配：主摘要遵循用户预设，正在播放等详情页消除留白
        let summaryPanoramic = OmniPanelSizeResolver.designSize(for: .summary, preset: .panoramic)
        XCTAssertEqual(summaryPanoramic.width, 500.0, accuracy: 0.1)
        XCTAssertEqual(summaryPanoramic.height, 840.0, accuracy: 0.1)

        let summaryWide = OmniPanelSizeResolver.designSize(for: .summary, preset: .wide)
        XCTAssertEqual(summaryWide.width, 660.0, accuracy: 0.1)
        XCTAssertEqual(summaryWide.height, 780.0, accuracy: 0.1)

        let nowPlayingActive = OmniPanelSizeResolver.designSize(
            for: .nowPlayingDetails,
            preset: .panoramic,
            readsRunningMediaTrackInfo: true
        )
        XCTAssertEqual(nowPlayingActive.width, 416.0, accuracy: 0.1)
        XCTAssertEqual(nowPlayingActive.height, 544.0, accuracy: 0.1)

        let nowPlayingDisabled = OmniPanelSizeResolver.designSize(
            for: .nowPlayingDetails,
            preset: .panoramic,
            readsRunningMediaTrackInfo: false
        )
        XCTAssertEqual(nowPlayingDisabled.height, 320.0, accuracy: 0.1)

        let audioPanel = OmniPanelSizeResolver.designSize(for: .audioDetails, preset: .panoramic)
        XCTAssertLessThan(audioPanel.height, summaryPanoramic.height)
    }

    func testDesktopAndWebNowPlayingParsers() {
        let netease = OmniDesktopPlayerTitleParser.parse(
            windowTitle: "七里香 - 周杰伦 - 网易云音乐",
            bundleID: "com.netease.163music"
        )
        XCTAssertEqual(netease?.title, "七里香")
        XCTAssertEqual(netease?.artist, "周杰伦")
        XCTAssertEqual(netease?.playerName, "NetEase Music")
        XCTAssertEqual(netease?.sourceBundleID, "com.netease.163music")

        // 非曲目系统/空窗口标题必须严格过滤
        XCTAssertNil(OmniDesktopPlayerTitleParser.parse(windowTitle: "网易云音乐", bundleID: "com.netease.163music"))
        XCTAssertNil(OmniDesktopPlayerTitleParser.parse(windowTitle: "   ", bundleID: "com.tencent.QQMusicMac"))

        let bili = OmniWebMediaTabParser.parse(
            urlString: "https://www.bilibili.com/video/BV1xx411c7mD/",
            tabTitle: "【现场】五月天 OAOA_哔哩哔哩_bilibili",
            browserBundleID: "com.google.Chrome"
        )
        XCTAssertEqual(bili?.title, "【现场】五月天 OAOA")
        XCTAssertEqual(bili?.playerName, "Bilibili")
        XCTAssertEqual(bili?.sourceBundleID, "com.google.Chrome")

        let ytMusic = OmniWebMediaTabParser.parse(
            urlString: "https://music.youtube.com/watch?v=123",
            tabTitle: "夜曲 - 周杰伦 - YouTube Music",
            browserBundleID: "company.thebrowser.Browser"
        )
        XCTAssertEqual(ytMusic?.title, "夜曲")
        XCTAssertEqual(ytMusic?.artist, "周杰伦")
        XCTAssertEqual(ytMusic?.playerName, "YouTube Music")

        // 非播放视频路径（如 YouTube 首页）不得误判为正在播放媒体
        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://www.youtube.com/",
            tabTitle: "YouTube",
            browserBundleID: "com.apple.Safari"
        ))
        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://github.com/LunvexAI/Torus",
            tabTitle: "LunvexAI/Torus",
            browserBundleID: "com.google.Chrome"
        ))

        // 新增平台：抖音 / 爱奇艺 / 腾讯视频 / 小宇宙 / Twitch 与 ▶ 前缀剥离
        let douyin = OmniWebMediaTabParser.parse(
            urlString: "https://www.douyin.com/video/7400000001",
            tabTitle: "▶ 冰岛自驾记录 - 抖音",
            browserBundleID: "com.google.Chrome"
        )
        XCTAssertEqual(douyin?.title, "冰岛自驾记录")
        XCTAssertEqual(douyin?.playerName, "Douyin")
        XCTAssertEqual(douyin?.isVideoPlatform, true)

        let iqiyi = OmniWebMediaTabParser.parse(
            urlString: "https://www.iqiyi.com/v_123456.html",
            tabTitle: "繁花第1集-高清正版视频在线观看-爱奇艺"
        )
        XCTAssertEqual(iqiyi?.title, "繁花第1集")
        XCTAssertEqual(iqiyi?.playerName, "iQIYI")

        let tencentVideo = OmniWebMediaTabParser.parse(
            urlString: "https://v.qq.com/x/cover/mzc00200/test.html",
            tabTitle: "三体 第01集_1080P在线观看平台_腾讯视频"
        )
        XCTAssertEqual(tencentVideo?.title, "三体 第01集")
        XCTAssertEqual(tencentVideo?.playerName, "Tencent Video")

        let xiaoyuzhou = OmniWebMediaTabParser.parse(
            urlString: "https://www.xiaoyuzhoufm.com/episode/abc",
            tabTitle: "AI 时代的工作流 - 科技乱炖 - 小宇宙"
        )
        XCTAssertEqual(xiaoyuzhou?.title, "AI 时代的工作流")
        XCTAssertEqual(xiaoyuzhou?.artist, "科技乱炖")
        XCTAssertEqual(xiaoyuzhou?.playerName, "Xiaoyuzhou")
        XCTAssertEqual(xiaoyuzhou?.isVideoPlatform, false)

        let twitch = OmniWebMediaTabParser.parse(
            urlString: "https://www.twitch.tv/shroud",
            tabTitle: "Live Ranked - shroud - Twitch"
        )
        XCTAssertEqual(twitch?.title, "Live Ranked - shroud")
        XCTAssertEqual(twitch?.playerName, "Twitch")
        XCTAssertEqual(twitch?.isVideoPlatform, true)

        // 浏览器后台标签页与前台激活页优先级选择
        let sep = OmniWebMediaTabParser.batchFieldSeparator
        let batch = """
        0\(sep)https://github.com/torus\(sep)Torus Repo
        2\(sep)https://www.bilibili.com/video/BV1abc\(sep)后台播放的视频_哔哩哔哩_bilibili
        1\(sep)https://www.youtube.com/watch?v=xyz\(sep)其他窗口激活视频 - YouTube
        """
        let selectedFromBatch = OmniWebMediaTabParser.parseBrowserTabsBatch(
            batch,
            browserBundleID: "com.google.Chrome"
        )
        XCTAssertEqual(selectedFromBatch?.title, "其他窗口激活视频")
        XCTAssertEqual(selectedFromBatch?.playerName, "YouTube")

        let backgroundOnlyBatch = """
        0\(sep)https://docs.swift.org/\(sep)Swift Documentation
        2\(sep)https://www.bilibili.com/video/BV1abc\(sep)后台标签页B站视频_哔哩哔哩_bilibili
        """
        let bgHit = OmniWebMediaTabParser.parseBrowserTabsBatch(backgroundOnlyBatch)
        XCTAssertEqual(bgHit?.title, "后台标签页B站视频")
        XCTAssertEqual(bgHit?.playerName, "Bilibili")

        // 无 Automation 权限或 Firefox / Zen 等浏览器的窗口标题兜底解析
        let firefoxBili = OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "深度解析 SwiftUI 渲染管线_哔哩哔哩_bilibili — Mozilla Firefox",
            browserBundleID: "org.mozilla.firefox"
        )
        XCTAssertEqual(firefoxBili?.title, "深度解析 SwiftUI 渲染管线")
        XCTAssertEqual(firefoxBili?.playerName, "Bilibili")
        XCTAssertEqual(firefoxBili?.sourceBundleID, "org.mozilla.firefox")

        let chromeNetEase = OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "🔊 富士山下 - 陈奕迅 - 网易云音乐 - Google Chrome",
            browserBundleID: "com.google.Chrome"
        )
        XCTAssertEqual(chromeNetEase?.title, "富士山下")
        XCTAssertEqual(chromeNetEase?.artist, "陈奕迅")
        XCTAssertEqual(chromeNetEase?.playerName, "NetEase Web")
        XCTAssertEqual(chromeNetEase?.isVideoPlatform, false)

        XCTAssertNil(OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "YouTube — Mozilla Firefox",
            browserBundleID: "org.mozilla.firefox"
        ))

        // 桌面视频与播客播放器解析与空闲窗口过滤
        let iina = OmniDesktopPlayerTitleParser.parse(
            windowTitle: "Oppenheimer.2023.4K.mkv — IINA",
            bundleID: "com.colliderli.iina"
        )
        XCTAssertEqual(iina?.title, "Oppenheimer.2023.4K.mkv")
        XCTAssertEqual(iina?.playerName, "IINA")
        XCTAssertEqual(iina?.isVideoPlatform, true)

        let vlc = OmniDesktopPlayerTitleParser.parse(
            windowTitle: "Dune - Part Two.mp4 - VLC media player",
            bundleID: "org.videolan.vlc"
        )
        XCTAssertEqual(vlc?.title, "Dune - Part Two.mp4")
        XCTAssertEqual(vlc?.artist, "")
        XCTAssertEqual(vlc?.isVideoPlatform, true)

        let biliDesktop = OmniDesktopPlayerTitleParser.parse(
            windowTitle: "手把手写 macOS 状态栏应用 - 哔哩哔哩",
            bundleID: "com.bilibili.bilibili"
        )
        XCTAssertEqual(biliDesktop?.title, "手把手写 macOS 状态栏应用")
        XCTAssertEqual(biliDesktop?.playerName, "Bilibili")
        XCTAssertEqual(biliDesktop?.isVideoPlatform, true)

        let himalaya = OmniDesktopPlayerTitleParser.parse(
            windowTitle: "明朝那些事儿 - 历史讲坛 - 喜马拉雅",
            bundleID: "com.ximalaya.tingmac"
        )
        XCTAssertEqual(himalaya?.title, "明朝那些事儿")
        XCTAssertEqual(himalaya?.artist, "历史讲坛")
        XCTAssertEqual(himalaya?.isVideoPlatform, false)

        XCTAssertNil(OmniDesktopPlayerTitleParser.parse(windowTitle: "IINA", bundleID: "com.colliderli.iina"))
        XCTAssertNil(OmniDesktopPlayerTitleParser.parse(windowTitle: "VLC media player", bundleID: "org.videolan.vlc"))
        XCTAssertNil(OmniDesktopPlayerTitleParser.parse(windowTitle: "哔哩哔哩", bundleID: "com.bilibili.bilibili"))
    }

    func testAudioProcessAttributionAndUniversalWebMediaFallback() {
        // 1. CoreAudio 活跃音频进程归属解析：Helper 链追溯、Safari WebContent PID 收集与系统杂音过滤
        let runningApps = [
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.google.Chrome", localizedName: "Google Chrome", pid: 100),
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.apple.Safari", localizedName: "Safari", pid: 200),
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.torus.app", localizedName: "Torus", pid: 300)
        ]
        let processes = [
            OmniActiveAudioProcess(pid: 105, bundleID: "com.google.Chrome.helper", isRunningOutput: true),
            OmniActiveAudioProcess(pid: 209, bundleID: "com.apple.WebKit.WebContent", isRunningOutput: true),
            OmniActiveAudioProcess(pid: 300, bundleID: "com.torus.app", isRunningOutput: true),
            OmniActiveAudioProcess(pid: 99, bundleID: "com.apple.systemuiserver", isRunningOutput: true),
            OmniActiveAudioProcess(pid: 400, bundleID: "com.tencent.xinWeChat", isRunningOutput: false)
        ]
        let parentMap: [pid_t: pid_t] = [105: 102, 102: 100, 209: 1]
        let attributed = OmniAudioProcessAttribution.attribute(
            processes: processes,
            runningApps: runningApps,
            parentPIDProvider: { parentMap[$0] }
        )

        XCTAssertTrue(attributed.isAudible(bundleID: "com.google.Chrome"))
        XCTAssertTrue(attributed.isAudible(bundleID: "com.apple.Safari"))
        XCTAssertFalse(attributed.isAudible(bundleID: "com.torus.app"))
        XCTAssertFalse(attributed.isAudible(bundleID: "com.apple.systemuiserver"))
        XCTAssertFalse(attributed.isAudible(bundleID: "com.tencent.xinWeChat"))
        XCTAssertTrue(attributed.audibleWebContentPIDs.contains(209))

        // 2. Safari audibleWebContentPIDs 精确锁定未知小众网站后台发声标签页
        let sep = OmniWebMediaTabParser.batchFieldSeparator
        let safariBatch = """
        0\(sep)201\(sep)https://www.apple.com/\(sep)Apple
        2\(sep)209\(sep)https://course.example.edu/lecture/42\(sep)计算机体系结构 第4讲
        """
        let safariPidHit = OmniWebMediaTabParser.parseBrowserTabsBatch(
            safariBatch,
            browserBundleID: "com.apple.Safari",
            browserDisplayName: "Safari",
            audibleWebContentPIDs: [209],
            allowGenericActiveTabFallback: false
        )
        XCTAssertEqual(safariPidHit?.title, "计算机体系结构 第4讲")
        XCTAssertEqual(safariPidHit?.playerName, "course.example.edu")
        XCTAssertEqual(safariPidHit?.sourceBundleID, "com.apple.Safari")

        // 3. 出声浏览器全站通吃激活标签页，并严格过滤内置空白/设置页；未发声时不误判普通网页
        let genericBatch = """
        0\(sep)0\(sep)https://play.customvod.net/watch/8899\(sep)流浪地球3 预告片
        """
        let audibleUnknown = OmniWebMediaTabParser.parseBrowserTabsBatch(
            genericBatch,
            browserBundleID: "com.google.Chrome",
            browserDisplayName: "Google Chrome",
            allowGenericActiveTabFallback: true
        )
        XCTAssertEqual(audibleUnknown?.title, "流浪地球3 预告片")
        XCTAssertEqual(audibleUnknown?.playerName, "play.customvod.net")

        let silentUnknown = OmniWebMediaTabParser.parseBrowserTabsBatch(
            genericBatch,
            browserBundleID: "com.google.Chrome",
            browserDisplayName: "Google Chrome",
            allowGenericActiveTabFallback: false
        )
        XCTAssertNil(silentUnknown)

        let chromeInternalBatch = """
        0\(sep)0\(sep)chrome://settings/\(sep)Settings
        """
        XCTAssertNil(OmniWebMediaTabParser.parseBrowserTabsBatch(
            chromeInternalBatch,
            browserBundleID: "com.google.Chrome",
            browserDisplayName: "Google Chrome",
            allowGenericActiveTabFallback: true
        ))

        // 4. 无 Automation 权限或 Firefox 等浏览器的出声窗口标题全站兜底 + 新增网站规则
        let firefoxGeneric = OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "MIT 6.824 Lecture 10: Raft — Mozilla Firefox",
            browserBundleID: "org.mozilla.firefox",
            browserDisplayName: "Firefox",
            allowGenericFallback: true
        )
        XCTAssertEqual(firefoxGeneric?.title, "MIT 6.824 Lecture 10: Raft")
        XCTAssertEqual(firefoxGeneric?.playerName, "Firefox")

        // 混合内容/网盘站点在未确认发声时不误判，仅在证实浏览器发声（isBrowserAudible: true）时匹配
        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://www.xiaohongshu.com/explore/abc123",
            tabTitle: "极简桌面搭建灵感 - 小红书",
            isBrowserAudible: false
        ))
        let xhs = OmniWebMediaTabParser.parse(
            urlString: "https://www.xiaohongshu.com/explore/abc123",
            tabTitle: "极简桌面搭建灵感 - 小红书",
            isBrowserAudible: true
        )
        XCTAssertEqual(xhs?.title, "极简桌面搭建灵感")
        XCTAssertEqual(xhs?.playerName, "Xiaohongshu")
        XCTAssertEqual(xhs?.isVideoPlatform, true)

        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://x.com/elonmusk/status/12345",
            tabTitle: "Starship Flight 7 Launch on X",
            isBrowserAudible: false
        ))
        let xPost = OmniWebMediaTabParser.parse(
            urlString: "https://x.com/elonmusk/status/12345",
            tabTitle: "Starship Flight 7 Launch on X",
            isBrowserAudible: true
        )
        XCTAssertEqual(xPost?.title, "Starship Flight 7 Launch")
        XCTAssertEqual(xPost?.playerName, "X")
        XCTAssertEqual(xPost?.isVideoPlatform, true)

        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://pan.quark.cn/s/987654",
            tabTitle: "沙丘2.mkv - 夸克网盘",
            isBrowserAudible: false
        ))
        let quark = OmniWebMediaTabParser.parse(
            urlString: "https://pan.quark.cn/s/987654",
            tabTitle: "沙丘2.mkv - 夸克网盘",
            isBrowserAudible: true
        )
        XCTAssertEqual(quark?.title, "沙丘2.mkv")
        XCTAssertEqual(quark?.playerName, "Quark")
        XCTAssertEqual(quark?.isVideoPlatform, true)

        // 5. 本机 CoreAudio 进程枚举安全性验证（应安全执行不崩溃）
        let liveAudio = OmniSystemHardwareBridge.enumerateActiveAudioOutputProcesses()
        XCTAssertNotNil(liveAudio)
    }

    func testNowPlayingRejectsSilentAndNonMediaBrowsing() {
        let sep = OmniWebMediaTabParser.batchFieldSeparator

        // 1. 知乎问答与专栏文章即使在浏览器发声场景下也不得作为媒体播放源
        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://www.zhihu.com/question/123456",
            tabTitle: "如何评价原生 macOS 状态栏工具？ - 知乎",
            isBrowserAudible: true
        ))
        XCTAssertNil(OmniWebMediaTabParser.parse(
            urlString: "https://zhuanlan.zhihu.com/p/999",
            tabTitle: "Swift 并发实战指南 - 知乎",
            isBrowserAudible: true
        ))
        XCTAssertTrue(OmniWebMediaTabParser.isLikelyNonMediaWebPage(
            urlString: "https://www.zhihu.com/question/123456",
            tabTitle: "如何评价原生 macOS 状态栏工具？ - 知乎"
        ))

        // 2. X 首页、微博首页、小红书首页、抖音首页、YouTube 搜索页与 B 站首页绝不误判
        let nonMediaURLs: [(String, String)] = [
            ("https://x.com/home", "Home / X"),
            ("https://weibo.com/", "微博 – 随时随地发现新鲜事"),
            ("https://www.xiaohongshu.com/", "小红书 - 你的生活兴趣社区"),
            ("https://www.douyin.com/", "抖音-记录美好生活"),
            ("https://www.youtube.com/results?search_query=swift", "swift - YouTube"),
            ("https://www.bilibili.com/", "哔哩哔哩 (゜-゜)つロ 干杯~-bilibili")
        ]
        for (url, title) in nonMediaURLs {
            XCTAssertNil(
                OmniWebMediaTabParser.parse(urlString: url, tabTitle: title, isBrowserAudible: true),
                "Expected nil for non-media URL \(url)"
            )
            XCTAssertTrue(
                OmniWebMediaTabParser.isLikelyNonMediaWebPage(urlString: url, tabTitle: title),
                "Expected non-media guard for \(url)"
            )
        }

        // 3. 出声浏览器激活常见日常开发/AI/云平台/论坛/文章/官网等非媒体网页时不得在通用兜底中误判为正在播放
        let blockedAudiblePages: [(String, String)] = [
            ("https://github.com/LunvexAI/Torus", "LunvexAI/Torus: Native macOS control center"),
            ("https://dash.cloudflare.com/overview", "Cloudflare Dashboard"),
            ("https://al.geekfunlab.com/settings", "Settings | Umami"),
            ("https://chatgpt.com/c/12345", "ChatGPT"),
            ("https://www.google.com/search?q=mac", "mac - Google Search"),
            ("http://localhost:4173/", "Torus Local Preview"),
            ("https://linux.do/t/topic/1776670", "新推广方式：开源推广 - LINUX DO"),
            ("https://torus.lunvexai.com/", "Torus（环枢）— 原生 macOS 菜单栏控制中心"),
            ("https://www.v2ex.com/t/1024000", "Mac 菜单栏工具有什么推荐 - V2EX"),
            ("https://juejin.cn/post/73123456789", "SwiftUI 性能优化实践 - 掘金"),
            ("https://news.ycombinator.com/item?id=12345", "Show HN: Native macOS Status Center | Hacker News")
        ]
        for (url, title) in blockedAudiblePages {
            let batch = "0\(sep)0\(sep)\(url)\(sep)\(title)"
            XCTAssertNil(
                OmniWebMediaTabParser.parseBrowserTabsBatch(
                    batch,
                    browserBundleID: "com.google.Chrome",
                    browserDisplayName: "Google Chrome",
                    allowGenericActiveTabFallback: true,
                    isBrowserAudible: true
                ),
                "Generic fallback must ignore daily web page \(url)"
            )
            XCTAssertFalse(
                OmniWebMediaTabParser.hasPositiveWebMediaSignal(urlString: url, tabTitle: title),
                "Non-media page \(url) must not pass positive media gate"
            )
        }

        // 无 AppleScript 浏览器窗口标题兜底同样拒绝非媒体论坛/官网标题，仅放行明确媒体/播放标识标题
        XCTAssertNil(OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "新推广方式：开源推广 - LINUX DO - Google Chrome",
            browserBundleID: "com.google.Chrome",
            browserDisplayName: "Google Chrome",
            allowGenericFallback: true
        ))
        XCTAssertNil(OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "Torus — macOS 状态中心 — Mozilla Firefox",
            browserBundleID: "org.mozilla.firefox",
            browserDisplayName: "Firefox",
            allowGenericFallback: true
        ))
        XCTAssertNotNil(OmniWebMediaTabParser.parseBrowserWindowTitle(
            windowTitle: "▶ 播客访谈 Ep.12 — Mozilla Firefox",
            browserBundleID: "org.mozilla.firefox",
            browserDisplayName: "Firefox",
            allowGenericFallback: true
        ))

        // 4. 出声浏览器访问小众视频站仍正常识别，且不抢占已知非媒体标签页
        let customVideoBatch = "0\(sep)0\(sep)https://play.customvod.net/watch/8899\(sep)流浪地球3 预告片"
        let hit = OmniWebMediaTabParser.parseBrowserTabsBatch(
            customVideoBatch,
            browserBundleID: "com.google.Chrome",
            browserDisplayName: "Google Chrome",
            allowGenericActiveTabFallback: true,
            isBrowserAudible: true
        )
        XCTAssertEqual(hit?.title, "流浪地球3 预告片")
        XCTAssertEqual(hit?.playerName, "play.customvod.net")

        // 5. Safari 指定了真实发声 WebContent PID，但候选中无匹配 PID 时不得越权返回其他无声页
        let safariMismatchBatch = """
        0\(sep)201\(sep)https://www.bilibili.com/video/BV1abc\(sep)未播放标签页_哔哩哔哩_bilibili
        """
        XCTAssertNil(OmniWebMediaTabParser.parseBrowserTabsBatch(
            safariMismatchBatch,
            browserBundleID: "com.apple.Safari",
            browserDisplayName: "Safari",
            audibleWebContentPIDs: [999],
            allowGenericActiveTabFallback: true,
            isBrowserAudible: true
        ))

        // 6. 开发与系统通知音工具应从 AudioProcessAttribution 中排除，避免提示音触发误判
        let devRunning = [
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.apple.dt.xcode", localizedName: "Xcode", pid: 410),
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.apple.Terminal", localizedName: "Terminal", pid: 411),
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.microsoft.VSCode", localizedName: "Code", pid: 412),
            OmniAudioProcessAttribution.RunningAppInfo(bundleID: "com.apple.mail", localizedName: "Mail", pid: 413)
        ]
        let devAudio = devRunning.map {
            OmniActiveAudioProcess(pid: $0.pid, bundleID: $0.bundleID, isRunningOutput: true)
        }
        let devAttr = OmniAudioProcessAttribution.attribute(
            processes: devAudio,
            runningApps: devRunning,
            parentPIDProvider: { _ in nil }
        )
        XCTAssertTrue(devAttr.audibleHosts.isEmpty)

        // 7. OmniNowPlayingSnapshot.hasSameDisplayState(as:) 忽略 sampleDate 差异，但对真实播放状态/曲目/整秒进度敏感
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let snapA = OmniNowPlayingSnapshot(
            isPlaying: true,
            title: "Track One",
            artist: "Artist",
            playerName: "Music",
            durationSeconds: 180.0,
            positionSeconds: 42.1,
            sourceBundleID: "com.apple.Music",
            sampleDate: t0
        )
        let snapSameSec = OmniNowPlayingSnapshot(
            isPlaying: true,
            title: "Track One",
            artist: "Artist",
            playerName: "Music",
            durationSeconds: 180.0,
            positionSeconds: 42.9,
            sourceBundleID: "com.apple.Music",
            sampleDate: t0.addingTimeInterval(3.0)
        )
        let snapNextSec = OmniNowPlayingSnapshot(
            isPlaying: true,
            title: "Track One",
            artist: "Artist",
            playerName: "Music",
            durationSeconds: 180.0,
            positionSeconds: 43.0,
            sourceBundleID: "com.apple.Music",
            sampleDate: t0.addingTimeInterval(4.0)
        )
        XCTAssertTrue(snapA.hasSameDisplayState(as: snapSameSec))
        XCTAssertFalse(snapA.hasSameDisplayState(as: snapNextSec))
    }
}
