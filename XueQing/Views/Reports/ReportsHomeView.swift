import SwiftUI
import SwiftData

/// 「周报告」主页（暗夜星卷视觉版）：按周切换、三阶色全班学情总览卡、AI 批量生成与学生列表。
struct ReportsHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]

    @State private var selectedClassID: PersistentIdentifier?
    @State private var weekStart = Week.start(of: .now)
    @State private var generatingIDs: Set<PersistentIdentifier> = []
    @State private var batchRunning = false
    @State private var errorText: String?

    private var selectedClass: ClassGroup? {
        classes.first { $0.persistentModelID == selectedClassID } ?? classes.first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                XueQingTheme.pageBackground.ignoresSafeArea()

                if classes.isEmpty {
                    ContentUnavailableView(
                        "暂无班级",
                        systemImage: "chart.bar",
                        description: Text("先到「学生」页添加班级")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            headerBar
                            weekSwitcher
                            if let group = selectedClass {
                                classOverview(group)
                                ungradedBanner(group)
                                batchGenerateButton(group)
                                studentsCard(group)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: WeeklyReport.self) { ReportDetailView(report: $0) }
            .onAppear {
                if selectedClassID == nil { selectedClassID = classes.first?.persistentModelID }
            }
            .errorAlert($errorText)
        }
    }

    private var headerBar: some View {
        HStack {
            Text("周报告")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(XueQingTheme.textPrimary)
            Spacer()
            if let current = selectedClass {
                Menu {
                    ForEach(classes) { group in
                        Button {
                            selectedClassID = group.persistentModelID
                        } label: {
                            if current.persistentModelID == group.persistentModelID {
                                Label(group.name, systemImage: "checkmark")
                            } else {
                                Text(group.name)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(current.name)
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(XueQingTheme.chipForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(XueQingTheme.chipBackground, in: Capsule())
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private var weekSwitcher: some View {
        XueQingCard(padding: 10) {
            HStack {
                Button {
                    weekStart = Week.shift(weekStart, by: -1)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left")
                        Text("上周")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XueQingTheme.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(Week.label(weekStart) + (weekStart >= Week.start(of: .now) ? "（本周）" : ""))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(XueQingTheme.textPrimary)

                Spacer()

                let isLatest = weekStart >= Week.start(of: .now)
                Button {
                    weekStart = Week.shift(weekStart, by: 1)
                } label: {
                    HStack(spacing: 2) {
                        Text("下周")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XueQingTheme.textSecondary.opacity(isLatest ? 0.35 : 1))
                }
                .buttonStyle(.plain)
                .disabled(isLatest)
            }
            .padding(.horizontal, 4)
        }
    }

    private func classOverview(_ group: ClassGroup) -> some View {
        let subs = group.students.flatMap { ReportGenerator.submissions(of: $0, weekStart: weekStart) }
        let stats = ReportGenerator.stats(subs)

        return StarryHeroCard {
            HStack {
                Text("全班学情总览")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xC7D2FE))
                Spacer()
                SpectrumMiniBars()
            }
            .padding(.bottom, 12)

            HStack(spacing: 10) {
                StatTile(title: "已批改作业", value: "\(stats.submissionCount) 份", darkTranslucent: true)
                StatTile(
                    title: "平均正确率",
                    value: stats.accuracyText,
                    darkTranslucent: true,
                    highlightColor: XueQingTheme.starlightGold
                )
            }

            if !stats.errorTypeCounts.isEmpty {
                HStack(spacing: 6) {
                    Text("高频错误")
                        .font(.caption2)
                        .foregroundStyle(Color(hex: 0x94A3B8))
                    ForEach(Array(stats.errorTypeCounts.prefix(3).enumerated()), id: \.offset) { idx, item in
                        let tint = idx == 0 ? Color(hex: 0xFB7185) : Color(hex: 0xFBBF24)
                        Text("\(item.name)×\(item.count)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xFDE2E7))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(tint.opacity(0.24), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                .padding(.top, 12)
            }

            if !stats.pointCounts.isEmpty {
                Text("共性薄弱：" + stats.pointCounts.prefix(3).map(\.name).joined(separator: "、"))
                    .font(.caption)
                    .foregroundStyle(Color(hex: 0xE2E8F0))
                    .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func ungradedBanner(_ group: ClassGroup) -> some View {
        let ungraded = ungradedSubmissions(group)
        if !ungraded.isEmpty {
            XueQingCard(padding: 12) {
                HStack {
                    Text("本周还有 \(ungraded.count) 份未批改（周报只统计已批改）")
                        .font(.caption)
                        .foregroundStyle(XueQingTheme.textSecondary)
                    Spacer()
                    Button("AI 批改") {
                        AnalysisCoordinator.shared.enqueueAll(ungraded)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XueQingTheme.chipForeground)
                }
            }
        }
    }

    private func batchGenerateButton(_ group: ClassGroup) -> some View {
        let hasGraded = group.students.contains { !ReportGenerator.submissions(of: $0, weekStart: weekStart).isEmpty }
        return Button {
            Task { await generateAll(group) }
        } label: {
            HStack(spacing: 8) {
                if batchRunning {
                    ProgressView().tint(.white).controlSize(.small)
                } else {
                    Image(systemName: "sparkles")
                        .foregroundStyle(XueQingTheme.starlightGold)
                }
                Text(batchRunning ? "正在逐个生成…" : "为全班生成周报（支持导出 PDF）")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                (batchRunning || !hasGraded)
                    ? AnyShapeStyle(Color.gray.opacity(0.35))
                    : AnyShapeStyle(XueQingTheme.aiMagicGradient),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .disabled(batchRunning || !hasGraded)
    }

    @ViewBuilder
    private func studentsCard(_ group: ClassGroup) -> some View {
        let sorted = group.sortedStudents
        if !sorted.isEmpty {
            XueQingCard(padding: 0) {
                ForEach(Array(sorted.enumerated()), id: \.element.persistentModelID) { idx, student in
                    studentRow(student)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                    if idx < sorted.count - 1 {
                        Divider().padding(.horizontal, 14)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func studentRow(_ student: Student) -> some View {
        let count = ReportGenerator.submissions(of: student, weekStart: weekStart).count
        if let report = student.report(forWeek: weekStart) {
            NavigationLink(value: report) {
                HStack(spacing: 11) {
                    StudentAvatar(name: student.name, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(student.name)
                            .font(.body.weight(.bold))
                            .foregroundStyle(XueQingTheme.textPrimary)
                        Text("本周 \(count) 份作业 · 已生成周报")
                            .font(.caption)
                            .foregroundStyle(XueQingTheme.textSecondary)
                    }
                    Spacer()
                    Text(String(format: "%.0f%%", report.accuracy * 100))
                        .font(.caption.monospacedDigit().weight(.heavy))
                        .foregroundStyle(XueQingTheme.emeraldGreen)
                    Text("PDF ↗")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(XueQingTheme.chipForeground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(XueQingTheme.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 11) {
                StudentAvatar(name: student.name, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(student.name)
                        .font(.body.weight(.bold))
                        .foregroundStyle(XueQingTheme.textPrimary)
                    Text("本周 \(count) 份已批改")
                        .font(.caption)
                        .foregroundStyle(XueQingTheme.textSecondary)
                }
                Spacer()
                if generatingIDs.contains(student.persistentModelID) {
                    ProgressView().controlSize(.small)
                } else {
                    Button {
                        Task { await generate(student) }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "sparkles").font(.caption2)
                            Text("生成").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(count > 0 ? .white : XueQingTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            count > 0 ? XueQingTheme.nebulaIndigo : XueQingTheme.cardAltBackground,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(count == 0)
                }
            }
        }
    }

    private func ungradedSubmissions(_ group: ClassGroup) -> [Submission] {
        group.students.flatMap { student in
            student.submissions.filter { $0.needsGrading && Week.contains($0.date, weekStart: weekStart) }
        }
    }

    private func generate(_ student: Student) async {
        let id = student.persistentModelID
        generatingIDs.insert(id)
        defer { generatingIDs.remove(id) }
        do {
            _ = try await ReportGenerator.generate(for: student, weekStart: weekStart, context: context)
        } catch {
            errorText = "\(student.name)：\(error.localizedDescription)"
        }
    }

    private func generateAll(_ group: ClassGroup) async {
        batchRunning = true
        defer { batchRunning = false }
        var failures: [String] = []
        for student in group.sortedStudents where !ReportGenerator.submissions(of: student, weekStart: weekStart).isEmpty {
            let id = student.persistentModelID
            generatingIDs.insert(id)
            do {
                _ = try await ReportGenerator.generate(for: student, weekStart: weekStart, context: context)
            } catch {
                failures.append("\(student.name)：\(error.localizedDescription)")
            }
            generatingIDs.remove(id)
        }
        if !failures.isEmpty { errorText = failures.joined(separator: "\n") }
    }
}
