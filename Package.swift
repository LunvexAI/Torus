// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Torus",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Torus", targets: ["Torus"]),
        .executable(name: "TorusPowerHelper", targets: ["TorusPowerHelper"]),
        .library(name: "TorusCore", targets: ["TorusCore"]),
        .library(name: "TorusPowerHelperProtocol", targets: ["TorusPowerHelperProtocol"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        // 0. 特权电源守护进程共享 XPC 协议与 pmset 纯解析层
        .target(
            name: "TorusPowerHelperProtocol",
            dependencies: [],
            path: "Sources/TorusPowerHelperProtocol"
        ),

        // 0b. 可选特权 LaunchDaemon 可执行体（由 SMAppService.daemon 按需激活）
        .executableTarget(
            name: "TorusPowerHelper",
            dependencies: [
                "TorusPowerHelperProtocol",
                "TorusHardwareBridge"
            ],
            path: "Sources/TorusPowerHelper",
            linkerSettings: [
                .linkedFramework("Security", .when(platforms: [.macOS])),
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreFoundation", .when(platforms: [.macOS])),
                .linkedFramework("Foundation", .when(platforms: [.macOS]))
            ]
        ),

        // 1. C 硬件桥接层：sysctl 64位网卡计数器、AppleSMC 只读桥接、IOAVService DDC 桥接声明
        .target(
            name: "TorusHardwareBridge",
            dependencies: [],
            path: "Sources/TorusHardwareBridge",
            publicHeadersPath: "include",
            cSettings: [
                .define("OMNI_TARGET_MACOS", to: "1")
            ],
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreFoundation", .when(platforms: [.macOS]))
            ]
        ),

        // 2. 核心领域逻辑、传感器提供者、按需调度器与双图层渲染引擎
        .target(
            name: "TorusCore",
            dependencies: [
                "TorusHardwareBridge",
                "TorusPowerHelperProtocol"
            ],
            path: "Sources/TorusCore",
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("AppKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreAudio", .when(platforms: [.macOS])),
                .linkedFramework("AudioToolbox", .when(platforms: [.macOS])),
                .linkedFramework("CoreMediaIO", .when(platforms: [.macOS])),
                .linkedFramework("CoreGraphics", .when(platforms: [.macOS])),
                .linkedFramework("CoreWLAN", .when(platforms: [.macOS])),
                .linkedFramework("IOBluetooth", .when(platforms: [.macOS])),
                .linkedFramework("Carbon", .when(platforms: [.macOS])),
                .linkedFramework("EventKit", .when(platforms: [.macOS])),
                .linkedFramework("Security", .when(platforms: [.macOS])),
                .linkedFramework("SystemConfiguration", .when(platforms: [.macOS])),
                .linkedFramework("ServiceManagement", .when(platforms: [.macOS])),
                // macOS 14+ CoreWLAN 扫描结果受定位授权保护，需要 CoreLocation 查询/请求授权
                .linkedFramework("CoreLocation", .when(platforms: [.macOS])),
                // NWPathMonitor：为 Wi-Fi 八态分类提供 pathSatisfied / usesWiFi / expensive
                .linkedFramework("Network", .when(platforms: [.macOS])),
                // 剪贴板原生 SQLite 持久化与截图文字识别
                .linkedLibrary("sqlite3"),
                .linkedFramework("Vision", .when(platforms: [.macOS]))
            ]
        ),

        // 3. macOS 主应用目标 (NSStatusItem + OmniAnchoredPanel + SwiftUI OmniConsoleView + SettingsWindowController)
        .executableTarget(
            name: "Torus",
            dependencies: [
                "TorusCore",
                "TorusHardwareBridge",
                "TorusPowerHelperProtocol",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/Torus",
            resources: [.process("Localization")],
            linkerSettings: [
                .linkedFramework("UserNotifications", .when(platforms: [.macOS])),
                .linkedFramework("AppIntents", .when(platforms: [.macOS]))
            ]
        ),

        // 4. 核心模块与硬件探针单元测试套件
        .testTarget(
            name: "TorusCoreTests",
            dependencies: [
                "TorusCore",
                "TorusHardwareBridge",
                "TorusPowerHelperProtocol"
            ],
            path: "Tests/TorusCoreTests"
        )
    ]
)
