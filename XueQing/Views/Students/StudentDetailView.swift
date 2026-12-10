import SwiftUI
import SwiftData
import PhotosUI

/// 学生详情页：所选时间段的学情卡、AI 一键生成学情总结、历史总结与作业记录。
struct StudentDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var student: Student

    @AppStorage(PeriodStore.presetKey) private var presetRaw = PeriodPreset.thisWeek.rawValue
    @AppStorage(PeriodStore.customStartKey) private var customStart = PeriodStore.defaultCustomStart
    @AppStorage(PeriodStore.customEndKey) private var customEnd = PeriodStore.defaultCustomEnd
    @State private var generating = false
    @State private var importItems: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var errorText: String?

    private var submissions: [Submission] {
        student.submissions.sorted { $0.date > $1.date }
    }

    private var reports: [WeeklyReport] {
        student.reports.sorted { $0.weekStart > $1.weekStart }
    }

    /// 和「学情」页共用的时间段
    private var period: SummaryPeriod {
        PeriodStore.resolve(preset: presetRaw, customStart: customStart, customEnd: customEnd)
    }

    private var periodTitle: String {
        let preset = PeriodPreset(rawValue: presetRaw) ?? .thisWeek
        return preset == .custom ? period.label : "\(preset.label) · \(period.label)"
    }

    private var thisWeekStats: WeeklyStats {
        ReportGenerator.stats(ReportGenerator.submissions(of: student, in: period))
    }

    var body: some View {
        List {
            Section {
                StarryHeroCard {
                    HStack {
                        Text(periodTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xC7D2FE))
                        Spacer()
                        SpectrumMiniBars()
                    }
                    .padding(.bottom, 12)

                    HStack(spacing: 10) {
                        StatTile(title: "已批改作业", value: "\(thisWeekStats.submissionCount) 份", darkTranslucent: true)
                        StatTile(
                            title: "正确率",
                            value: thisWeekStats.accuracyText,
                            darkTranslucent: true,
                            highlightColor: XueQingTheme.starlightGold
                        )
                    }
                    .padding(.bottom, 8)

                    Text("时间段在「学情」页切换")
                        .font(.caption2)
                        .foregroundStyle(Color(hex: 0x94A3B8))
                        .padding(.bottom, 10)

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
                                Text(student.report(for: period) == nil ? "生成学情总结" : "重新生成学情总结")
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
                Section("历史学情总结") {
                    ForEach(reports) { report in
                        NavigationLink(value: report) {
                            HStack {
                                Text(report.period.label)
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

            Section {
                PhotosPicker(selection: $importItems, maxSelectionCount: 30, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .foregroundStyle(Theme.sky)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("从相册导入作业")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(XueQingTheme.textPrimary)
                            Text("自动识别拍摄日期，同一天的照片合成一份")
                                .font(.caption)
                                .foregroundStyle(XueQingTheme.textSecondary)
                        }
                    }
                }
                .listRowBackground(XueQingTheme.cardBackground)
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
        .onChange(of: importItems) { _, items in
            if !items.isEmpty { importing = true }
        }
        .sheet(isPresented: $importing, onDismiss: { importItems = [] }) {
            PhotoImportSheet(student: student, items: importItems)
        }
    }

    private func generate() async {
        generating = true
        defer { generating = false }
        do {
            _ = try await ReportGenerator.generate(for: student, period: period, context: context)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
