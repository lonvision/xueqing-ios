import SwiftUI
import SwiftData

struct StudentDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var student: Student

    @State private var generating = false
    @State private var errorText: String?

    private var submissions: [Submission] {
        student.submissions.sorted { $0.date > $1.date }
    }

    private var reports: [WeeklyReport] {
        student.reports.sorted { $0.weekStart > $1.weekStart }
    }

    private var thisWeekStats: WeeklyStats {
        ReportGenerator.stats(ReportGenerator.submissions(of: student, weekStart: Week.start(of: .now)))
    }

    var body: some View {
        List {
            Section("本周") {
                HStack(spacing: 12) {
                    StatTile(title: "已批改作业", value: "\(thisWeekStats.submissionCount)")
                    StatTile(title: "正确率", value: thisWeekStats.accuracyText)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))

                Button {
                    Task { await generate() }
                } label: {
                    if generating {
                        HStack { ProgressView(); Text("正在生成…") }
                    } else {
                        Label("生成本周报告", systemImage: "sparkles")
                    }
                }
                .disabled(generating)
            }

            if !reports.isEmpty {
                Section("历史报告") {
                    ForEach(reports) { report in
                        NavigationLink(value: report) {
                            HStack {
                                Text(Week.label(report.weekStart))
                                Spacer()
                                Text(String(format: "%.0f%%", report.accuracy * 100))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("作业记录") {
                let ungraded = submissions.filter(\.needsGrading)
                if !ungraded.isEmpty {
                    Button("AI 批改未批改的（\(ungraded.count) 份）", systemImage: "sparkles") {
                        AnalysisCoordinator.shared.enqueueAll(ungraded)
                    }
                }
                ForEach(submissions) { sub in
                    NavigationLink(value: sub) { SubmissionRow(submission: sub) }
                }
                .onDelete { offsets in
                    let list = submissions
                    for i in offsets {
                        ImageStore.delete(list[i].imageFileNames)
                        context.delete(list[i])
                    }
                }
            }
        }
        .navigationTitle(student.name)
        .navigationDestination(for: Submission.self) { SubmissionDetailView(submission: $0) }
        .navigationDestination(for: WeeklyReport.self) { ReportDetailView(report: $0) }
        .errorAlert($errorText)
    }

    private func generate() async {
        generating = true
        defer { generating = false }
        do {
            _ = try await ReportGenerator.generate(for: student, weekStart: Week.start(of: .now), context: context)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
