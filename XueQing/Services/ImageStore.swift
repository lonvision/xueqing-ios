import UIKit

/// 作业照片存放在 App 的 Documents/Pages 目录，数据库只记录文件名。
enum ImageStore {
    static var directory: URL {
        let url = URL.documentsDirectory.appending(path: "Pages", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(for name: String) -> URL {
        directory.appending(path: name)
    }

    /// 压缩后保存，返回文件名。长边限制在 1600px，足够识别手写，又能控制 API 费用。
    static func save(_ image: UIImage, maxDimension: CGFloat = 1600, quality: CGFloat = 0.75) throws -> String {
        let resized = resize(image, maxDimension: maxDimension)
        guard let data = resized.jpegData(compressionQuality: quality) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let name = UUID().uuidString + ".jpg"
        try data.write(to: url(for: name), options: .atomic)
        return name
    }

    static func load(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: name).path(percentEncoded: false))
    }

    static func data(_ name: String) -> Data? {
        try? Data(contentsOf: url(for: name))
    }

    static func delete(_ names: [String]) {
        for name in names {
            try? FileManager.default.removeItem(at: url(for: name))
        }
    }

    private static func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
