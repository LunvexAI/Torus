import XCTest
import Foundation
@testable import TorusCore
#if canImport(AppKit)
import AppKit
#endif

final class IconGuideCatalogTests: XCTestCase {

    func testCatalogCoversAllPrimaryIconStylesWithConsistentMetadata() {
        let theme = OmniAccentTheme.teal
        let bg = OmniDockBackgroundStyle.dark

        let expectedCounts: [OmniPrimaryIconStyle: Int] = [
            .prismCapsule: 15,
            .splitTorus: 10,
            .classicRing: 15
        ]

        var subtitleKeys = Set<String>()
        for style in OmniPrimaryIconStyle.allCases {
            let summaryKey = OmniIconGuideCatalog.subtitleKey(for: style)
            XCTAssertFalse(summaryKey.isEmpty, "\(style.rawValue) 必须提供非空的样式摘要键")
            subtitleKeys.insert(summaryKey)

            let demos = OmniIconGuideCatalog.demos(
                for: style,
                accentTheme: theme,
                dockBackgroundStyle: bg
            )
            XCTAssertEqual(demos.count, expectedCounts[style], "\(style.rawValue) 的图鉴数量应符合预期")

            var seenIDs = Set<String>()
            for item in demos {
                XCTAssertTrue(seenIDs.insert(item.id).inserted, "\(style.rawValue) 不得存在重复 id：\(item.id)")
                XCTAssertFalse(item.titleKey.isEmpty)
                XCTAssertFalse(item.subtitleKey.isEmpty)
                XCTAssertEqual(item.scene.primaryIconStyle, style, "\(item.id) 的主图标样式必须与所选样式一致")
                XCTAssertEqual(item.scene.accentTheme, theme, "\(item.id) 的主题强调色必须透传一致")
                XCTAssertEqual(item.scene.dockBackgroundStyle, bg, "\(item.id) 的 Dock 背景配置必须透传一致")
            }
        }

        XCTAssertEqual(subtitleKeys.count, OmniPrimaryIconStyle.allCases.count, "全部 3 套主图标样式应具有互不相同的摘要文案键")
    }

    func testThreePrimaryStylesProduceDistinctRenderedBitmaps() throws {
        #if canImport(AppKit)
        var bitmapByStyle: [OmniPrimaryIconStyle: Data] = [:]
        let renderSize = CGSize(width: 34, height: 34)

        for style in OmniPrimaryIconStyle.allCases {
            let demos = OmniIconGuideCatalog.demos(
                for: style,
                accentTheme: .mono,
                dockBackgroundStyle: .system
            )
            let first = try XCTUnwrap(demos.first)
            let layers = OmniWidgetRenderer.renderAppKitLayers(size: renderSize, scale: 2.0, scene: first.scene)
            XCTAssertTrue(layers.templateImage.isTemplate)
            let templateData = try XCTUnwrap(layers.templateImage.tiffRepresentation)
            bitmapByStyle[style] = templateData
        }

        let prismData = try XCTUnwrap(bitmapByStyle[.prismCapsule])
        let splitData = try XCTUnwrap(bitmapByStyle[.splitTorus])
        let classicData = try XCTUnwrap(bitmapByStyle[.classicRing])

        XCTAssertNotEqual(prismData, splitData, "双豁口方环与双弧环枢渲染像素必须明显区分")
        XCTAssertNotEqual(splitData, classicData, "双弧环枢与经典三合一微环渲染像素必须明显区分")
        XCTAssertNotEqual(prismData, classicData, "双豁口方环与经典三合一微环渲染像素必须明显区分")
        #endif
    }

    func testSplitTorusGuideStatesProduceRealPixelDifferences() throws {
        #if canImport(AppKit)
        let demos = OmniIconGuideCatalog.demos(
            for: .splitTorus,
            accentTheme: .mono,
            dockBackgroundStyle: .system
        )
        let byID = Dictionary(uniqueKeysWithValues: demos.map { ($0.id, $0) })

        let normalItem = try XCTUnwrap(byID["splitTorus.normal"])
        let disconnectedItem = try XCTUnwrap(byID["splitTorus.disconnected"])
        let mutedItem = try XCTUnwrap(byID["splitTorus.muted"])

        let renderSize = CGSize(width: 34, height: 34)
        let normalLayers = OmniWidgetRenderer.renderAppKitLayers(size: renderSize, scale: 2.0, scene: normalItem.scene)
        let disconnectedLayers = OmniWidgetRenderer.renderAppKitLayers(size: renderSize, scale: 2.0, scene: disconnectedItem.scene)
        let mutedLayers = OmniWidgetRenderer.renderAppKitLayers(size: renderSize, scale: 2.0, scene: mutedItem.scene)

        let normalTemplate = try XCTUnwrap(normalLayers.templateImage.tiffRepresentation)
        let disconnectedTemplate = try XCTUnwrap(disconnectedLayers.templateImage.tiffRepresentation)
        let mutedTemplate = try XCTUnwrap(mutedLayers.templateImage.tiffRepresentation)

        XCTAssertNotEqual(normalTemplate, disconnectedTemplate, "双弧环枢断网状态中心应切为空心圆环并产生真实像素差异")
        XCTAssertNotEqual(normalTemplate, mutedTemplate, "双弧环枢静音状态右弧归零且中心点转移至彩色斜杠层")
        XCTAssertNotNil(mutedLayers.chromaticImage, "双弧环枢静音状态必须产出包含红色斜杠的 chromatic 图层")
        let mutedChromatic = try XCTUnwrap(mutedLayers.chromaticImage?.tiffRepresentation)
        XCTAssertNotEqual(mutedChromatic, normalLayers.chromaticImage?.tiffRepresentation)
        #endif
    }
}
