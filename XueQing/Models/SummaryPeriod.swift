import Foundation

/// 学情总结的时间段：[start, end)，按天对齐
struct SummaryPeriod: Equatable {
    var start: Date
    /// 不含当天（最后一天的第二天 0 点）
    var end: Date

    init(start: Date, end: Date) {
        let cal = Week.calendar
        let s = cal.startOfDay(for: start)
        var e = cal.startOfDay(for: end)
        if e <= s { e = cal.date(byAdding: .day, value: 1, to: s) ?? s.addingTimeInterval(86_400) }
        self.start = s
        self.end = e
    }

    /// 用「第一天、最后一天」（都包含）构造
    init(firstDay: Date, lastDay: Date) {
        let cal = Week.calendar
        let a = min(firstDay, lastDay)
        let b = max(firstDay, lastDay)
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: b)) ?? b
        self.init(start: a, end: end)
    }

    var lastDay: Date {
        Week.calendar.date(byAdding: .day, value: -1, to: end) ?? start
    }

    var dayCount: Int {
        max(1, Week.calendar.dateComponents([.day], from: start, to: end).day ?? 1)
    }

    func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    /// 紧挨在前面、长度相同的时间段（用于对比）
    var previous: SummaryPeriod {
        let s = Week.calendar.date(byAdding: .day, value: -dayCount, to: start) ?? start
        return SummaryPeriod(start: s, end: start)
    }

    /// 例如「12月8日 - 12月14日」；跨年或不是今年时带年份；只有一天时只写一天
    var label: String {
        let cal = Week.calendar
        let thisYear = cal.component(.year, from: .now)
        let showYear = cal.component(.year, from: start) != thisYear || cal.component(.year, from: lastDay) != thisYear
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = showYear ? "yyyy年M月d日" : "M月d日"
        if dayCount == 1 { return f.string(from: start) }
        return "\(f.string(from: start)) - \(f.string(from: lastDay))"
    }

    var fileLabel: String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return dayCount == 1 ? f.string(from: start) : "\(f.string(from: start))-\(f.string(from: lastDay))"
    }

    static func week(containing date: Date) -> SummaryPeriod {
        let s = Week.start(of: date)
        return SummaryPeriod(start: s, end: Week.end(of: s))
    }
}

/// 常用时间段
enum PeriodPreset: String, CaseIterable, Identifiable {
    case thisWeek
    case lastWeek
    case thisMonth
    case last30
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .thisWeek: "本周"
        case .lastWeek: "上周"
        case .thisMonth: "本月"
        case .last30: "近 30 天"
        case .custom: "自定义"
        }
    }

    func period(customStart: Date, customEnd: Date, now: Date = .now) -> SummaryPeriod {
        let cal = Week.calendar
        switch self {
        case .thisWeek:
            return .week(containing: now)
        case .lastWeek:
            return .week(containing: cal.date(byAdding: .day, value: -7, to: now) ?? now)
        case .thisMonth:
            let s = cal.dateInterval(of: .month, for: now)?.start ?? cal.startOfDay(for: now)
            return SummaryPeriod(firstDay: s, lastDay: now)
        case .last30:
            let s = cal.date(byAdding: .day, value: -29, to: now) ?? now
            return SummaryPeriod(firstDay: s, lastDay: now)
        case .custom:
            return SummaryPeriod(firstDay: customStart, lastDay: customEnd)
        }
    }
}

/// 「学情」页和学生详情页共用的时间段选择（存在 UserDefaults）
enum PeriodStore {
    static let presetKey = "summary.preset"
    static let customStartKey = "summary.customStart"
    static let customEndKey = "summary.customEnd"

    /// 自定义的默认值：近 14 天
    static var defaultCustomStart: Double {
        (Week.calendar.date(byAdding: .day, value: -13, to: .now) ?? .now).timeIntervalSince1970
    }

    static var defaultCustomEnd: Double {
        Date.now.timeIntervalSince1970
    }

    static func resolve(preset: String, customStart: Double, customEnd: Double) -> SummaryPeriod {
        (PeriodPreset(rawValue: preset) ?? .thisWeek).period(
            customStart: Date(timeIntervalSince1970: customStart),
            customEnd: Date(timeIntervalSince1970: customEnd)
        )
    }
}
