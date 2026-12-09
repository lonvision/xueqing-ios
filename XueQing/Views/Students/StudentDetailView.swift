import SwiftUI
import SwiftData

/// 学生详情页（暗夜星卷视觉版）：暗夜星卷本周学情卡、AI 一键生成周报、历史报告与作业记录。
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
            Section {
                StarryHeroCard {
                    HStack {
                        Text("本周学情")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xC7D2FE))
                        Spacer()
                        SpectrumMiniBars()
                    }
                    .padding(.bottom, 12)

                    HStack(spacing: 10) {
                        StatTile(title: "已批改作业", value: "\(thisWeekStats.submissionCount) 份", darkTranslucent: true)
                        StatTile(
                            title: "本周正确率",
                            value: thisWeekStats.accuracyText,
                            darkTranslucent: true,
                            highlightColor: XueQingTheme.starlightGold
                        )
                    }
                    .padding(.bottom, 14)

                    Button {
                        Task { await generate() }
                    } label: {
                        HStack(spacing: 8) {
                            if generating {
                                ProgressView().tint(.white).controlSize(.small)
                                Text("正在生成…")
                            } else {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(XueQingTheme.starlightGold)
                                Text("生成本周学情报告")
                            }
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(XueQingTheme.aiMagicGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(generating)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if !reports.isEmpty {
                Section("历史报告") {
                    ForEach(reports) { report in
                        NavigationLink(value: report) {
                            HStack {
                                Text(Week.label(report.weekStart))
                                    .foregroundStyle(XueQingTheme.textPrimary)
                                Spacer()
                                Text(String(format: "%.0f%%", report.accuracy * 100))
                                    .font(.subheadline.monospacedDigit().weight(.bold))
                                    .foregroundStyle(XueQingTheme.emeraldGreen)
                            }
                        }
                        .listRowBackground(XueQingTheme.cardBackground)
                    }
                }
            }

            Section("作业记录") {
                let ungraded = submissions.filter(\.needsGrading)
                if !ungraded.isEmpty {
                    Button {
                        AnalysisCoordinator.shared.enqueueAll(ungraded)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(XueQingTheme.starlightGold)
                            Text("AI 批改未批改的（\(ungraded.count) 份）")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(XueQingTheme.aiMagicGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                ForEach(submissions) { sub in
                    NavigationLink(value: sub) { SubmissionRow(submission: sub) }
                        .listRowBackground(XueQingTheme.cardBackground)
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
        .scrollContentBackground(.hidden)
        .background(XueQingTheme.pageBackground.ignoresSafeArea())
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
