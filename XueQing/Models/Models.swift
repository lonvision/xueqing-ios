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

    func report(forWeek weekStart: Date) -> WeeklyReport? {
        reports.first { Week.calendar.isDate($0.weekStart, inSameDayAs: weekStart) }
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

    enum CodingKeys: String, CodingKey {
        case no, type, point, note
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

// MARK: - 周报告

@Model
final class WeeklyReport {
    var weekStart: Date
    var createdAt: Date = Date.now
    var submissionCount: Int = 0
    var accuracy: Double = 0
    var statsText: String = ""
    var content: String = ""
    var student: Student?

    init(weekStart: Date) {
        self.weekStart = weekStart
    }
}
