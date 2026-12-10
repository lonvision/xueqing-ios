import SwiftUI
import PhotosUI
import Photos
import ImageIO

/// 从相册导入的一张作业照片，以及识别出的拍摄日期
struct ImportedPhoto {
    let image: UIImage
    /// 拍摄时间；识别不到为 nil
    let date: Date?
}

/// 按天分好的一组照片（导入后每组存成一份作业）
struct ImportGroup: Identifiable {
    let id = UUID()
    var date: Date
    var images: [UIImage]
    /// 日期是从照片里识别出来的（否则是默认的今天）
    var recognized: Bool
    var title: String
    /// 科目；自动识别失败时用默认科目
    var subject: String = ""
    /// 科目是自动识别出来的
    var subjectDetected = false
    /// 刚识别完时的科目（用来判断老师有没有改过）
    var initialSubject = ""
}

/// 相册导入：读取照片并识别拍摄日期
///
/// 识别顺序：
/// 1. 照片自带的 EXIF 拍摄时间（相机拍的照片都有，不需要额外权限）；
/// 2. 相册里记录的创建时间（截图、微信保存的图片等没有 EXIF 时使用，需要读取相册权限，只在需要时申请）；
/// 3. 都没有时视为「未识别」，默认今天，可以手动改。
enum PhotoImport {
    static func load(_ items: [PhotosPickerItem]) async -> [ImportedPhoto] {
        var result: [ImportedPhoto] = []
        var missing: [(index: Int, identifier: String)] = []

        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data)
            else { continue }
            let date = exifDate(from: data)
            if date == nil, let id = item.itemIdentifier {
                missing.append((index: result.count, identifier: id))
            }
            result.append(ImportedPhoto(image: image, date: date))
        }

        if !missing.isEmpty {
            let dates = await libraryDates(for: missing.map { $0.identifier })
            for entry in missing {
                if let date = dates[entry.identifier] {
                    result[entry.index] = ImportedPhoto(image: result[entry.index].image, date: date)
                }
            }
        }
        return result
    }

    /// 按拍摄日期（同一天）分组，组内按时间排序；没有日期的照片单独一组
    static func groupByDay(_ photos: [ImportedPhoto], defaultTitle: (Date) -> String) -> [ImportGroup] {
        let cal = Calendar.current
        var dated: [Date: [ImportedPhoto]] = [:]
        var undated: [UIImage] = []
        for photo in photos {
            if let date = photo.date {
                dated[cal.startOfDay(for: date), default: []].append(photo)
            } else {
                undated.append(photo.image)
            }
        }
        var groups = dated.keys.sorted().map { day -> ImportGroup in
            let list = (dated[day] ?? []).sorted { ($0.date ?? day) < ($1.date ?? day) }
            let first = list.first?.date ?? day
            return ImportGroup(date: first, images: list.map(\.image), recognized: true, title: defaultTitle(first))
        }
        if !undated.isEmpty {
            groups.append(ImportGroup(date: .now, images: undated, recognized: false, title: defaultTitle(.now)))
        }
        return groups
    }

    // MARK: - EXIF

    static func exifDate(from data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let raw = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (exif?[kCGImagePropertyExifDateTimeDigitized] as? String)
            ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
        guard let raw else { return nil }
        let offset = (exif?[kCGImagePropertyExifOffsetTimeOriginal] as? String)
            ?? (exif?[kCGImagePropertyExifOffsetTime] as? String)
        return parseExif(raw, offset: offset)
    }

    /// EXIF 时间格式「2026:12:03 08:41:22」，时区单独存放（如「+08:00」），没有时按本机时区
    static func parseExif(_ text: String, offset: String?) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if let offset, !offset.isEmpty {
            f.dateFormat = "yyyy:MM:dd HH:mm:ssXXXXX"
            if let date = f.date(from: text.trimmed + offset.trimmed) { return sanity(date) }
        }
        f.timeZone = .current
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: text.trimmed).flatMap(sanity)
    }

    /// 排除明显错误的时间（相机没设时间时常见 1970、2000 年或未来时间）
    private static func sanity(_ date: Date) -> Date? {
        guard date > Date(timeIntervalSince1970: 1_262_304_000), // 2010-01-01
              date < Date.now.addingTimeInterval(86_400)
        else { return nil }
        return date
    }

    // MARK: - 相册创建时间

    private static func libraryDates(for identifiers: [String]) async -> [String: Date] {
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        guard status == .authorized || status == .limited else { return [:] }
        var result: [String: Date] = [:]
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        assets.enumerateObjects { asset, _, _ in
            if let date = asset.creationDate.flatMap(sanity) {
                result[asset.localIdentifier] = date
            }
        }
        return result
    }
}
