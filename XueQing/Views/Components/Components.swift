import SwiftUI

struct StatusBadge: View {
    let status: AnalysisStatus

    var body: some View {
        HStack(spacing: 4) {
            if status == .analyzing {
                ProgressView().controlSize(.mini)
            }
            Text(status.label)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.15), in: Capsule())
        .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .unanalyzed: .orange
        case .pending: .gray
        case .analyzing: .blue
        case .done: .green
        case .failed: .red
        }
    }
}

struct SubmissionRow: View {
    let submission: Submission
    var showStudent = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(showStudent ? (submission.student?.name ?? "未知学生") : "\(submission.subject) · \(submission.title)")
                    .font(.body)
                Text(showStudent ? "\(submission.subject) · \(submission.title)" : submission.date.shortLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if submission.status == .done {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(submission.correctCount)/\(submission.totalCount)")
                        .font(.callout.monospacedDigit())
                    if submission.reviewed {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(.green).font(.caption)
                    }
                }
            } else {
                StatusBadge(status: submission.status)
            }
        }
    }
}

struct ReportContentView: View {
    let report: WeeklyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(report.student?.name ?? "学生") · 学情周报")
                    .font(.title2.bold())
                Text(Week.label(report.weekStart))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                StatTile(title: "作业次数", value: "\(report.submissionCount)")
                StatTile(title: "正确率", value: String(format: "%.0f%%", report.accuracy * 100))
            }

            if !report.statsText.isEmpty {
                Text(report.statsText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Divider()

            Text(report.content)
                .font(.body)
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold().monospacedDigit())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

extension View {
    /// 绑定一个可选的错误文字，有值时弹出提示
    func errorAlert(_ text: Binding<String?>) -> some View {
        alert(
            "出错了",
            isPresented: Binding(
                get: { text.wrappedValue != nil },
                set: { if !$0 { text.wrappedValue = nil } }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(text.wrappedValue ?? "")
        }
    }
}
