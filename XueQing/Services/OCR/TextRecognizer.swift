import UIKit

/// 本机文字识别引擎（都在手机上运行，不联网、不花 API 费用）
enum OCREngine: String, CaseIterable, Identifiable {
    /// iOS 自带的文字识别（Vision）
    case system
    /// 内置的 PaddleOCR PP-OCRv5 手机版模型（Core ML）
    case paddle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "手机自带"
        case .paddle: "PaddleOCR"
        }
    }

    var detail: String {
        switch self {
        case .system: "iOS 系统文字识别，印刷体好，手写一般"
        case .paddle: "内置 PP-OCRv5 手机版模型，中文手写更好"
        }
    }

    /// 设置里选的引擎，默认 PaddleOCR
    static var current: OCREngine {
        OCREngine(rawValue: UserDefaults.standard.string(forKey: AppConfig.Keys.ocrEngine) ?? "") ?? .paddle
    }
}

/// 识别出的一行文字
struct OCRLine: Identifiable, Sendable {
    let id = UUID()
    let text: String
    /// 在照片上的位置，0–1 的比例坐标，左上角为原点（照片已按正确方向摆正）
    let rect: CGRect
    let confidence: Double
}

struct OCRResult: Sendable {
    let engine: OCREngine
    let lines: [OCRLine]
    /// 识别耗时（秒）
    let duration: Double

    var text: String { lines.map { $0.text }.joined(separator: "\n") }
}

enum OCRError: LocalizedError {
    case badImage
    case modelMissing

    var errorDescription: String? {
        switch self {
        case .badImage: "照片无法读取"
        case .modelMissing: "安装包里缺少 PaddleOCR 模型文件"
        }
    }
}

enum TextRecognizer {
    /// 识别一张照片；engine 不传时用设置里选的引擎
    static func recognize(_ image: UIImage, engine: OCREngine = .current) async throws -> OCRResult {
        try await Task.detached(priority: .userInitiated) {
            guard let cg = uprightCGImage(image) else { throw OCRError.badImage }
            let start = Date()
            let lines: [OCRLine]
            switch engine {
            case .system: lines = try VisionOCR.recognize(cg)
            case .paddle: lines = try PaddleOCR.shared.recognize(cg)
            }
            return OCRResult(engine: engine, lines: lines, duration: Date().timeIntervalSince(start))
        }.value
    }

    /// 只要文字；PaddleOCR 出错时自动退回系统识别
    static func text(of image: UIImage, engine: OCREngine = .current) async -> String {
        if let result = try? await recognize(image, engine: engine) { return result.text }
        if engine != .system, let result = try? await recognize(image, engine: .system) { return result.text }
        return ""
    }

    /// 按拍摄方向摆正，并把长边限制在 maxSide 以内（手机照片很大，没必要全分辨率识别）
    static func uprightCGImage(_ image: UIImage, maxSide: CGFloat = 2000) -> CGImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        if image.imageOrientation == .up, let cg = image.cgImage,
           CGFloat(max(cg.width, cg.height)) <= maxSide {
            return cg
        }
        let scale = min(1, maxSide / max(size.width * image.scale, size.height * image.scale))
        let target = CGSize(width: (size.width * image.scale * scale).rounded(),
                            height: (size.height * image.scale * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.cgImage
    }

    /// 把 CGImage 缩放到 width × height，返回 RGBA 字节
    static func rgbaPixels(_ image: CGImage, width: Int, height: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }
}
