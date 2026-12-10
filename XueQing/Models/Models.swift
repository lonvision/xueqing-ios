import Foundation
import SwiftData

// MARK: - 班级

@Model
final class ClassGroup {
    var name: String
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \Student.classGroup)
    var students: [Student] = []

    init(name: String) {
        self.name = name
    }

    var sortedStudents: [Student] {
        students.sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }
}

// MARK: - 学生

@Model
final class Student {
    var name: String
    var note: String = ""
    var sortIndex: Int = 0
    var createdAt: Date = Date.now
    var classGroup: ClassGroup?

    @Relationship(deleteRule: .cascade, inverse: \Submission.student)
    var submissions: [Submission] = []

    @Relationship(deleteRule: .cascade, inverse: \WeeklyReport.student)
    var reports: [WeeklyReport] = []

    init(name: String, sortIndex: Int = 0) {
        self.name = name
        self.sortIndex = sortIndex
    }

    /// 某个时间段的学情总结（起止日期都相同才算同一份）
    func report(for period: SummaryPeriod) -> WeeklyReport? {
        reports.first { $0.period == period }
    }
}

// MARK: - 一次作业提交（可包含多页照片）

enum AnalysisStatus: String, Codable {
    /// 只拍照存储，还没有批改
    case unanalyzed
    /// 已加入 AI 批改队列
    case pending
    case analyzing
    /// 已有批改结果（AI 批改或手动录入）
    case done
    case failed

    var label: String {
        switch self {
        case .unanalyzed: "未批改"
        case .pending: "排队中"
        case .analyzing: "AI 批改中"
        case .done: "已批改"
        case .failed: "批改失败"
        }
    }
}

struct Mistake: Codable, Hashable, Identifiable {
    var id = UUID()
    var no: String
    var type: String
    var point: String
    var note: String
    /// 错题在第几页照片（从 1 开始）；没有定位时为 nil
    var page: Int? = nil
    /// 错题在照片上的位置（0–1000 归一化坐标）；没有定位时为 nil
    var box: MarkBox? = nil

    enum CodingKeys: String, CodingKey {
        case no, type, point, note, page, box
    }

    var hasMark: Bool { page != nil && box != nil }
}

extension Mistake {
    /// 宽松解码：位置信息格式不对时只丢掉圈注，不影响整份批改结果
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        no = (try? c.decode(String.self, forKey: .no))
            ?? (try? c.decode(Int.self, forKey: .no)).map { String($0) } ?? ""
        type = (try? c.decode(String.self, forKey: .type)) ?? ""
        point = (try? c.decode(String.self, forKey: .point)) ?? ""
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        page = try? c.decodeIfPresent(Int.self, forKey: .page)
        box = (try? c.decodeIfPresent(MarkBox.self, forKey: .box))?.normalized()
    }
}

/// 矩形区域，坐标范围 0–1000（左上角 0,0，右下角 1000,1000）
struct MarkBox: Codable, Hashable {
    var x1: Int
    var y1: Int
    var x2: Int
    var y2: Int

    init(x1: Int, y1: Int, x2: Int, y2: Int) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    /// 修正顺序和范围；太小或越界的框视为无效
    func normalized() -> MarkBox? {
        let xs = [x1, x2].sorted()
        let ys = [y1, y2].sorted()
        guard xs[0] >= 0, ys[0] >= 0, xs[1] <= 1000, ys[1] <= 1000,
              xs[1] - xs[0] >= 5, ys[1] - ys[0] >= 5
        else { return nil }
        return MarkBox(x1: xs[0], y1: ys[0], x2: xs[1], y2: ys[1])
    }
}

extension MarkBox {
    /// 兼容模型返回小数或 0–1 比例坐标
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let values = try [CodingKeys.x1, .y1, .x2, .y2].map { try c.decode(Double.self, forKey: $0) }
        let scale: Double = values.allSatisfy { $0 >= 0 && $0 <= 1.0 } ? 1000 : 1
        self.init(
            x1: Int((values[0] * scale).rounded()),
            y1: Int((values[1] * scale).rounded()),
            x2: Int((values[2] * scale).rounded()),
            y2: Int((values[3] * scale).rounded())
        )
    }
}

@Model
final class Submission {
    var date: Date = Date.now
    var subject: String
    var title: String
    var imageFileNames: [String] = []
    var statusRaw: String = AnalysisStatus.unanalyzed.rawValue
    var errorMessage: String?
    var totalCount: Int = 0
    var correctCount: Int = 0
    var mistakesData: Data?
    var summary: String = ""
    var reviewed: Bool = false
    var student: Student?

    init(subject: String, title: String) {
        self.subject = subject
        self.title = title
    }

    var status: AnalysisStatus {
        get { AnalysisStatus(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }

    var mistakes: [Mistake] {
        get {
            guard let mistakesData else { return [] }
            return (try? JSONDecoder().decode([Mistake].self, from: mistakesData)) ?? []
        }
        set {
            mistakesData = try? JSONEncoder().encode(newValue)
        }
    }

    /// 还没有批改结果（未批改或 AI 批改失败）
    var needsGrading: Bool {
        status == .unanalyzed || status == .failed
    }

    /// 正在 AI 批改队列中
    var isGrading: Bool {
        status == .pending || status == .analyzing
    }

    var accuracy: Double? {
        totalCount > 0 ? Double(correctCount) / Double(totalCount) : nil
    }
}

// MARK: - 学情总结
// 类名沿用 WeeklyReport，避免旧数据迁移；weekStart 现在表示时间段的第一天

@Model
final class WeeklyReport {
    /// 时间段第一天
    var weekStart: Date
    /// 时间段结束（不含当天）；旧版周报为空，表示一周
    var periodEnd: Date?
    var createdAt: Date = Date.now
    var submissionCount: Int = 0
    var accuracy: Double = 0
    var statsText: String = ""
    var content: String = ""
    var student: Student?

    init(period: SummaryPeriod) {
        self.weekStart = period.start
        self.periodEnd = period.end
    }

    var period: SummaryPeriod {
        SummaryPeriod(start: weekStart, end: periodEnd ?? Week.end(of: weekStart))
    }
}
