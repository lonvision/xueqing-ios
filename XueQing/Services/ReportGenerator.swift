import Foundation
import SwiftData
import SwiftUI

struct WeeklyStats {
    var submissionCount = 0
    var total = 0
    var correct = 0
    var errorTypeCounts: [(name: String, count: Int)] = []
    var pointCounts: [(name: String, count: Int)] = []

    var accuracy: Double? {
        total > 0 ? Double(correct) / Double(total) : nil
    }

    var accuracyText: String {
        accuracy.map { String(format: "%.0f%%", $0 * 100) } ?? "-"
    }

    var detailText: String {
        var lines: [String] = []
        if !errorTypeCounts.isEmpty {
            lines.append("错误类型：" + errorTypeCounts.map { "\($0.name) \($0.count) 次" }.joined(separator: "、"))
        }
        if !pointCounts.isEmpty {
            lines.append("薄弱知识点：" + pointCounts.prefix(5).map { "\($0.name) \($0.count) 次" }.joined(separator: "、"))
        }
        return lines.joined(separator: "\n")
    }
}

enum ReportError: LocalizedError {
    case noData
    var errorDescription: String? { "这一周还没有分析完成的作业。" }
}

enum ReportGenerator {
    static func submissions(of student: Student, weekStart: Date) -> [Submission] {
        student.submissions
            .filter { $0.status == .done && Week.contains($0.date, weekStart: weekStart) }
            .sorted { $0.date < $1.date }
    }

    static func stats(_ subs: [Submission]) -> WeeklyStats {
        var stats = WeeklyStats()
        stats.submissionCount = subs.count
        var types: [String: Int] = [:]
        var points: [String: Int] = [:]
        for sub in subs {
            stats.total += sub.totalCount
            stats.correct += sub.correctCount
            for m in sub.mistakes {
                types[m.type, default: 0] += 1
                if !m.point.trimmed.isEmpty { points[m.point.trimmed, default: 0] += 1 }
            }
        }
        stats.errorTypeCounts = types.sorted { $0.value > $1.value }.map { (name: $0.key, count: $0.value) }
        stats.pointCounts = points.sorted { $0.value > $1.value }.map { (name: $0.key, count: $0.value) }
        return stats
    }

    /// 生成（或覆盖）某个学生某一周的报告
    @MainActor
    static func generate(for student: Student, weekStart: Date, context: ModelContext) async throws -> WeeklyReport {
        let subs = Self.submissions(of: student, weekStart: weekStart)
        guard !subs.isEmpty else { throw ReportError.noData }
        let stats = Self.stats(subs)
        let lastWeek = Self.stats(Self.submissions(of: student, weekStart: Week.shift(weekStart, by: -1)))

        let audience = AppConfig.audience
        let callName = audience == "家长" ? "孩子" : "该生"
        let system = """
        你是一名\(AppConfig.grade)老师，需要根据学生一周的作业批改记录撰写学情周报，读者是\(audience)。
        要求：
        - 只依据提供的数据，不要编造没有出现的题目或表现；
        - 称呼学生为“\(callName)”，不要出现真实姓名；
        - 使用以下小标题，纯文本输出，不要使用 Markdown 符号：
          【本周概况】【做得好的地方】【需要加强】【典型错题】【下周建议】
        - 语气真诚、具体、有建设性，全文 400 字以内。
        """

        var lines: [String] = []
        lines.append("本周共 \(stats.submissionCount) 次作业，合计 \(stats.total) 题，正确 \(stats.correct) 题，正确率 \(stats.accuracyText)。")
        if lastWeek.submissionCount > 0 {
            lines.append("上周正确率 \(lastWeek.accuracyText)（\(lastWeek.submissionCount) 次作业）。")
        }
        if !stats.detailText.isEmpty { lines.append(stats.detailText) }
        lines.append("\n逐次记录：")
        for sub in subs {
            var line = "- \(sub.date.dayLabel) \(sub.subject)《\(sub.title)》：\(sub.correctCount)/\(sub.totalCount)"
            let ms = sub.mistakes
            if !ms.isEmpty {
                line += "；错题：" + ms.map { "第\($0.no)题（\($0.type)，\($0.point)：\($0.note)）" }.joined(separator: "；")
            }
            if !sub.summary.isEmpty { line += "；评语：\(sub.summary)" }
            lines.append(line)
        }

        let client = try ClaudeClient.fromSettings()
        let content = try await client.complete(
            system: system,
            content: [ClaudeClient.textBlock(lines.joined(separator: "\n"))]
        )

        // 同一周只保留一份
        for old in student.reports where Week.calendar.isDate(old.weekStart, inSameDayAs: weekStart) {
            context.delete(old)
        }

        let report = WeeklyReport(weekStart: weekStart)
        context.insert(report)
        report.student = student
        report.submissionCount = stats.submissionCount
        report.accuracy = stats.accuracy ?? 0
        report.statsText = stats.detailText
        report.content = content.trimmed
        try? context.save()
        return report
    }
}

/// 把报告渲染成 PDF（单页长图式），用于分享给家长
@MainActor
enum ReportPDF {
    static func make(_ report: WeeklyReport) -> URL? {
        let view = ReportContentView(report: report)
            .padding(32)
            .frame(width: 595, alignment: .topLeading)
            .background(Color.white)
            .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: view)
        let name = "\(report.student?.name ?? "学生")-\(Week.fileLabel(report.weekStart))-学情周报.pdf"
        let url = URL.temporaryDirectory.appending(path: name)
        var ok = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
            ok = true
        }
        return ok ? url : nil
    }
}
