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
    case pending, analyzing, done, failed

    var label: String {
        switch self {
        case .pending: "排队中"
        case .analyzing: "分析中"
        case .done: "已分析"
        case .failed: "失败"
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
    var statusRaw: String = AnalysisStatus.pending.rawValue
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
