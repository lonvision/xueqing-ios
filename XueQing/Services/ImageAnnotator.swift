import UIKit
import Photos

/// 在作业照片上用红圈标出错题，并在圈旁标注题号。
/// 屏幕显示和保存到相册用的是同一张渲染结果，所见即所得。
enum ImageAnnotator {
    /// - Parameters:
    ///   - pageIndex: 照片下标（从 0 开始）
    ///   - highlightID: 要突出显示的错题（只用于屏幕显示，保存时不传）
    static func render(_ image: UIImage, mistakes: [Mistake], pageIndex: Int, highlightID: UUID? = nil) -> UIImage {
        let marks = mistakes.filter { $0.page == pageIndex + 1 && $0.box != nil }
        guard !marks.isEmpty else { return image }

        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true

        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))

            let shortSide = min(size.width, size.height)
            let lineWidth = max(3, shortSide * 0.006)
            let fontSize = max(14, shortSide * 0.032)
            let red = UIColor(red: 0.92, green: 0.12, blue: 0.12, alpha: 0.9)

            for mark in marks {
                guard let b = mark.box else { continue }
                var rect = CGRect(
                    x: CGFloat(b.x1) / 1000 * size.width,
                    y: CGFloat(b.y1) / 1000 * size.height,
                    width: CGFloat(b.x2 - b.x1) / 1000 * size.width,
                    height: CGFloat(b.y2 - b.y1) / 1000 * size.height
                )
                // 椭圆比框略大，避免压住字
                rect = rect.insetBy(dx: -(rect.width * 0.06 + lineWidth), dy: -(rect.height * 0.15 + lineWidth))

                let ellipse = UIBezierPath(ovalIn: rect)
                let highlighted = mark.id == highlightID
                if highlighted {
                    UIColor(red: 1, green: 0.85, blue: 0.1, alpha: 0.28).setFill()
                    ellipse.fill()
                }
                ellipse.lineWidth = highlighted ? lineWidth * 1.8 : lineWidth
                red.setStroke()
                ellipse.stroke()

                // 题号徽标
                let label = mark.no.trimmed.isEmpty ? "?" : mark.no.trimmed
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: fontSize),
                    .foregroundColor: UIColor.white,
                ]
                let textSize = (label as NSString).size(withAttributes: attrs)
                let badgeHeight = textSize.height + fontSize * 0.3
                let badgeWidth = max(badgeHeight, textSize.width + fontSize * 0.8)
                var origin = CGPoint(x: rect.minX, y: rect.minY - badgeHeight * 0.4)
                origin.x = min(max(origin.x, 0), size.width - badgeWidth)
                origin.y = min(max(origin.y, 0), size.height - badgeHeight)
                let badge = CGRect(origin: origin, size: CGSize(width: badgeWidth, height: badgeHeight))

                red.setFill()
                UIBezierPath(roundedRect: badge, cornerRadius: badgeHeight / 2).fill()
                (label as NSString).draw(
                    at: CGPoint(x: badge.midX - textSize.width / 2, y: badge.midY - textSize.height / 2),
                    withAttributes: attrs
                )
            }
        }
    }
}

enum PhotoSaveError: LocalizedError {
    case denied

    var errorDescription: String? {
        "没有相册写入权限。请到 iPhone 设置 → 隐私与安全性 → 照片 → 学情助手，允许「仅添加照片」。"
    }
}

/// 保存图片到系统相册（只申请「仅添加」权限）
enum PhotoSaver {
    static func save(_ images: [UIImage]) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoSaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            for image in images {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
        }
    }
}
