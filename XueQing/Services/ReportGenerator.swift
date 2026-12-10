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
    var errorDescription: String? { "这段时间还没有已批改的作业。请先 AI 批改或手动录入结果，或者换一个时间段。" }
}

enum ReportGenerator {
    static func submissions(of student: Student, in period: SummaryPeriod) -> [Submission] {
        student.submissions
            .filter { $0.status == .done && period.contains($0.date) }
            .sorted { $0.date < $1.date }
    }

    static func submissions(of student: Student, weekStart: Date) -> [Submission] {
        submissions(of: student, in: SummaryPeriod(start: weekStart, end: Week.end(of: weekStart)))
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

    /// 生成（或覆盖）某个学生某个时间段的学情总结
    @MainActor
    static func generate(for student: Student, period: SummaryPeriod, context: ModelContext) async throws -> WeeklyReport {
        let subs = Self.submissions(of: student, in: period)
        guard !subs.isEmpty else { throw ReportError.noData }
        let stats = Self.stats(subs)
        let previous = period.previous
        let before = Self.stats(Self.submissions(of: student, in: previous))

        let audience = AppConfig.audience
        let callName = audience == "家长" ? "孩子" : "该生"
        let system = """
        你是一名\(AppConfig.grade)老师，需要根据学生在一段时间内的作业批改记录撰写学情总结，读者是\(audience)。
        要求：
        - 只依据提供的数据，不要编造没有出现的题目或表现；
        - 称呼学生为“\(callName)”，不要出现真实姓名；
        - 使用以下小标题，纯文本输出，不要使用 Markdown 符号：
          【总体情况】【做得好的地方】【需要加强】【典型错题】【接下来的建议】
        - 时间段较长时，注意描述前后变化趋势；
        - 语气真诚、具体、有建设性，全文 \(period.dayCount > 14 ? 600 : 400) 字以内。
        """

        var lines: [String] = []
        lines.append("统计时间：\(period.label)，共 \(period.dayCount) 天。")
        lines.append("这段时间共 \(stats.submissionCount) 次作业，合计 \(stats.total) 题，正确 \(stats.correct) 题，正确率 \(stats.accuracyText)。")
        if before.submissionCount > 0 {
            lines.append("之前同样长度的时间段（\(previous.label)）正确率 \(before.accuracyText)（\(before.submissionCount) 次作业）。")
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

        let client = try AIClient.make(for: .report)
        let content = try await client.complete(system: system, text: lines.joined(separator: "\n"))

        // 同一时间段只保留一份
        for old in student.reports where old.period == period {
            context.delete(old)
        }

        let report = WeeklyReport(period: period)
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
        let name = "\(report.student?.name ?? "学生")-\(report.period.fileLabel)-学情总结.pdf"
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
