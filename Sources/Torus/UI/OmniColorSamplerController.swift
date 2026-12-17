import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit

/// 原生屏幕取色器控制器：调用系统 `NSColorSampler`（无需录屏授权），取色后转换 sRGB 并输出 `OmniRGBAColor`
@MainActor
public final class OmniColorSamplerController {
    public static let shared = OmniColorSamplerController()
    private var isSampling = false

    private init() {}

    public func pickColor(completion: @escaping @MainActor (OmniColorSwatch?) -> Void) {
        guard !isSampling else { return }
        isSampling = true
        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            Task { @MainActor [weak self] in
                self?.isSampling = false
                guard let selectedColor else {
                    completion(nil)
                    return
                }
                let converted = selectedColor.usingColorSpace(.sRGB) ?? selectedColor
                let rgba = OmniRGBAColor(
                    red: Double(converted.redComponent),
                    green: Double(converted.greenComponent),
                    blue: Double(converted.blueComponent),
                    alpha: Double(converted.alphaComponent)
                )
                completion(OmniColorSwatch(color: rgba, capturedAt: Date()))
            }
        }
    }
}
#endif
