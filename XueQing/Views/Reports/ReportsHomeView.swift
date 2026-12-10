import SwiftUI
import SwiftData

/// 「周报」页：周切换、全班概况、高频错误、每个学生的报告状态
struct ReportsHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]

    @AppStorage(SelectedClass.key) private var selectedClassName = ""
    @State private var weekStart = Week.start(of: .now)
    @State private var generatingIDs: Set<PersistentIdentifier> = []
    @State private var batchRunning = false
    @State private var batchDone = 0
    @State private var batchTotal = 0
    @State private var errorText: String?

    private var selectedClass: ClassGroup? {
        SelectedClass.resolve(classes, name: selectedClassName)
    }

    private var isThisWeek: Bool { weekStart >= Week.start(of: .now) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    weekSwitcher
                    if let group = selectedClass {
                        overview(group)
                        ungradedBanner(group)
                        errorChart(group)
                        studentList(group)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                if let group = selectedClass {
                    generateAllButton(group)
                }
            }
            .navigationTitle("周报")
            .navigationDestination(for: WeeklyReport.self) { ReportDetailView(report: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ClassMenu(classes: classes, selectedName: $selectedClassName)
                }
            }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView("暂无班级", systemImage: "chart.bar.doc.horizontal", description: Text("先到「学生」页添加班级"))
                }
            }
            .errorAlert($errorText)
        }
    }

    // MARK: - 周切换

    private var weekSwitcher: some View {
        HStack {
            weekButton("chevron.left", label: "上一周") { weekStart = Week.shift(weekStart, by: -1) }
            Spacer()
            VStack(spacing: 2) {
                Text((isThisWeek ? "本周 · " : "") + Week.label(weekStart))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("第 \(Week.number(weekStart)) 周")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            weekButton("chevron.right", label: "下一周") { weekStart = Week.shift(weekStart, by: 1) }
                .disabled(isThisWeek)
                .opacity(isThisWeek ? 0.35 : 1)
        }
        .padding(6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func weekButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - 概况

    private func weekStats(_ group: ClassGroup, _ start: Date) -> WeeklyStats {
        ReportGenerator.stats(group.students.flatMap { ReportGenerator.submissions(of: $0, weekStart: start) })
    }

    private func overview(_ group: ClassGroup) -> some View {
        let stats = weekStats(group, weekStart)
        let last = weekStats(group, Week.shift(weekStart, by: -1))
        let ungraded = ungradedSubmissions(group).count
        let reports = group.students.filter { $0.report(forWeek: weekStart) != nil }.count

        var change: String?
        var changeColor = Theme.neutral
        if let now = stats.accuracy, let before = last.accuracy {
            let diff = Int(((now - before) * 100).rounded())
            change = diff == 0 ? "与上周持平" : "较上周 \(diff > 0 ? "+" : "")\(diff)%"
            changeColor = diff > 0 ? Theme.success : diff < 0 ? Theme.danger : Theme.neutral
        }

        return HStack(spacing: 10) {
            MetricTile(title: "平均正确率", value: stats.accuracyText, footnote: change ?? "上周无数据", footnoteColor: changeColor)
            MetricTile(title: "已批改", value: "\(stats.submissionCount)",
                       footnote: ungraded > 0 ? "\(ungraded) 份未批改" : "全部已批改",
                       footnoteColor: ungraded > 0 ? Theme.warning : Theme.neutral)
            MetricTile(title: "报告", value: "\(reports)/\(group.students.count)", footnote: "已生成")
        }
    }

    @ViewBuilder
    private func ungradedBanner(_ group: ClassGroup) -> some View {
        let ungraded = ungradedSubmissions(group)
        if !ungraded.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(Theme.warning)
                Text("周报只统计已批改的作业，还有 \(ungraded.count) 份未批改")
                    .font(.subheadline)
                Spacer(minLength: 4)
                Button("AI 批改") {
                    AnalysisCoordinator.shared.enqueueAll(ungraded)
                }
                .font(.subheadline.bold())
                .buttonStyle(.borderedProminent)
                .tint(Theme.warning)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: - 高频错误

    @ViewBuilder
    private func errorChart(_ group: ClassGroup) -> some View {
        let stats = weekStats(group, weekStart)
        if !stats.errorTypeCounts.isEmpty {
            let top = Array(stats.errorTypeCounts.prefix(5))
            let maxCount = top.first?.count ?? 1
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: "全班高频错误")
                ForEach(top.indices, id: \.self) { i in
                    BarRow(label: top[i].name, count: top[i].count, maxCount: maxCount,
                           tint: Theme.color(forErrorType: top[i].name))
                }
                if !stats.pointCounts.isEmpty {
                    Divider()
                    Text("共性薄弱点：" + stats.pointCounts.prefix(3).map { $0.name }.joined(separator: "、"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .card()
        }
    }

    // MARK: - 学生报告

    private func studentList(_ group: ClassGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "学生报告")
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            ForEach(group.sortedStudents) { student in
                Divider().padding(.leading, 14)
                studentRow(student)
            }
        }
        .cardBackground()
    }

    @ViewBuilder
    private func studentRow(_ student: Student) -> some View {
        let subs = ReportGenerator.submissions(of: student, weekStart: weekStart)
        let stats = ReportGenerator.stats(subs)
        let low = (stats.accuracy ?? 1) < 0.6
        if let report = student.report(forWeek: weekStart) {
            NavigationLink(value: report) {
                HStack(spacing: 10) {
                    Text(student.name)
                    Spacer()
                    Text(percentText(report.accuracy))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(report.accuracy < 0.6 ? Theme.danger : .secondary)
                    Chip(text: "已生成", color: Theme.success)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 10) {
                Text(student.name)
                Spacer()
                if subs.isEmpty {
                    Chip(text: "本周无已批改作业")
                } else {
                    Text(stats.accuracyText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(low ? Theme.danger : .secondary)
                    if generatingIDs.contains(student.persistentModelID) {
                        ProgressView().frame(width: 52)
                    } else {
                        Button {
                            Task { await generate(student) }
                        } label: {
                            Chip(text: "生成", color: Theme.info, systemImage: "sparkles")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(batchRunning)
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
        }
    }

    // MARK: - 一键生成

    private func pendingStudents(_ group: ClassGroup) -> [Student] {
        group.sortedStudents.filter {
            $0.report(forWeek: weekStart) == nil && !ReportGenerator.submissions(of: $0, weekStart: weekStart).isEmpty
        }
    }

    private func generateAllButton(_ group: ClassGroup) -> some View {
        let pending = pendingStudents(group)
        let title: String
        if batchRunning {
            title = "正在生成 \(batchDone)/\(batchTotal)…"
        } else if pending.isEmpty {
            title = "没有需要生成的报告"
        } else {
            title = "为全班生成\(isThisWeek ? "本周" : "这周")报告（\(pending.count) 人）"
        }
        return Button {
            Task { await generateAll(pending) }
        } label: {
            HStack(spacing: 8) {
                if batchRunning { ProgressView().tint(.white) }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(pending.isEmpty && !batchRunning ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(batchRunning || pending.isEmpty)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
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

    private func generateAll(_ students: [Student]) async {
        guard !students.isEmpty else { return }
        batchRunning = true
        batchDone = 0
        batchTotal = students.count
        defer { batchRunning = false }
        var failures: [String] = []
        for student in students {
            let id = student.persistentModelID
            generatingIDs.insert(id)
            do {
                _ = try await ReportGenerator.generate(for: student, weekStart: weekStart, context: context)
            } catch {
                failures.append("\(student.name)：\(error.localizedDescription)")
            }
            generatingIDs.remove(id)
            batchDone += 1
        }
        if !failures.isEmpty { errorText = failures.joined(separator: "\n") }
    }
}
