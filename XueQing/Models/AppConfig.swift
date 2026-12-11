import Foundation

/// 用户偏好设置（非敏感信息存 UserDefaults，API Key 存钥匙串）
enum AppConfig {
    /// 旧版本的单一 AI 设置，只用于首次升级时迁移
    enum LegacyKeys {
        static let model = "ai.model"
        static let baseURL = "ai.baseURL"
    }

    enum Keys {
        static let defaultSubject = "capture.defaultSubject"
        static let errorTypes = "analysis.errorTypes"
        static let grade = "teaching.grade"
        static let audience = "report.audience"
        static let autoAnalyze = "capture.autoAnalyze"
        static let themeMode = "ui.themeMode"
        static let ocrEngine = "ocr.engine"
    }

    static let defaultErrorTypes = ["计算错误", "概念不清", "审题错误", "步骤缺失", "书写不规范", "未完成"]
    static let quickSubjects = ["数学", "语文", "英语"]

    private static var defaults: UserDefaults { .standard }

    static var grade: String {
        defaults.string(forKey: Keys.grade) ?? ""
    }

    /// 拍完照后是否自动加入 AI 批改（默认关闭，只存储）
    static var autoAnalyze: Bool {
        defaults.bool(forKey: Keys.autoAnalyze)
    }

    /// "家长" 或 "老师"
    static var audience: String {
        defaults.string(forKey: Keys.audience).nonEmpty ?? "家长"
    }

    static var errorTypes: [String] {
        get {
            guard let data = defaults.data(forKey: Keys.errorTypes),
                  let list = try? JSONDecoder().decode([String].self, from: data),
                  !list.isEmpty
            else { return defaultErrorTypes }
            return list
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: Keys.errorTypes)
        }
    }
}

// MARK: - 周的计算（周一为一周开始）

enum Week {
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        cal.locale = Locale(identifier: "zh_CN")
        cal.timeZone = .current
        return cal
    }

    static func start(of date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func end(of weekStart: Date) -> Date {
        calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 86_400)
    }

    static func shift(_ weekStart: Date, by weeks: Int) -> Date {
        calendar.date(byAdding: .day, value: 7 * weeks, to: weekStart) ?? weekStart
    }

    static func contains(_ date: Date, weekStart: Date) -> Bool {
        date >= weekStart && date < end(of: weekStart)
    }

    static func label(_ weekStart: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        let last = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return "\(f.string(from: weekStart)) - \(f.string(from: last))"
    }

    static func fileLabel(_ weekStart: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f.string(from: weekStart)
    }
}

// MARK: - 小工具

extension Optional where Wrapped == String {
    var nonEmpty: String? {
        guard let s = self?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Date {
    var shortLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: self)
    }

    var dayLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f.string(from: self)
    }
}

extension Bundle {
    var appVersion: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(v) (\(b))"
    }

    /// 打包进 App 的配置是否允许 http（用于排查 ATS 拦截）
    var allowsHTTP: Bool {
        let ats = infoDictionary?["NSAppTransportSecurity"] as? [String: Any]
        return (ats?["NSAllowsArbitraryLoads"] as? Bool) == true
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
