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
                    if let group = selectedClass {
                        heroCard(group)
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
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SpectrumMiniBars().accessibilityHidden(true)
                }
            }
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

    // MARK: - 深空主卡片：周切换 + 每天正确率

    private func weekStats(_ group: ClassGroup, _ start: Date) -> WeeklyStats {
        ReportGenerator.stats(group.students.flatMap { ReportGenerator.submissions(of: $0, weekStart: start) })
    }

    /// 这周每天的全班正确率（周一到周日；周末没有作业时不显示）
    private func dailyAccuracies(_ group: ClassGroup) -> [(label: String, value: Double?)] {
        let subs = group.students.flatMap { ReportGenerator.submissions(of: $0, weekStart: weekStart) }
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        var result: [(label: String, value: Double?)] = []
        for offset in 0..<7 {
            guard let day = Week.calendar.date(byAdding: .day, value: offset, to: weekStart) else { continue }
            let list = subs.filter { Week.calendar.isDate($0.date, inSameDayAs: day) }
            let total = list.reduce(0) { $0 + $1.totalCount }
            let correct = list.reduce(0) { $0 + $1.correctCount }
            let value: Double? = total > 0 ? Double(correct) / Double(total) : nil
            if offset >= 5 && value == nil { continue }
            result.append((label: names[offset], value: value))
        }
        return result
    }

    private func heroCard(_ group: ClassGroup) -> some View {
        let stats = weekStats(group, weekStart)
        let last = weekStats(group, Week.shift(weekStart, by: -1))
        var change = "上周无数据"
        var changeColor = Color(hex: 0x94A3B8)
        if let now = stats.accuracy, let before = last.accuracy {
            let diff = Int(((now - before) * 100).rounded())
            change = diff == 0 ? "与上周持平" : "较上周 \(diff > 0 ? "+" : "")\(diff)%"
            changeColor = diff > 0 ? Color(hex: 0x7DD3FC) : diff < 0 ? Color(hex: 0xFDA4AF) : Color(hex: 0x94A3B8)
        }
        let days = dailyAccuracies(group)
        let best = days.compactMap { $0.value }.max()

        return StarryHeroCard(padding: 16) {
            VStack(spacing: 14) {
                HStack {
                    weekButton("chevron.left", label: "上一周") { weekStart = Week.shift(weekStart, by: -1) }
                    Spacer()
                    VStack(spacing: 3) {
                        Text((isThisWeek ? "本周 · " : "") + Week.label(weekStart))
                            .font(.subheadline.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        HStack(spacing: 4) {
                            Text("平均正确率").foregroundStyle(Color(hex: 0x94A3B8))
                            Text(stats.accuracyText).fontWeight(.heavy)
                            Text("·").foregroundStyle(Color(hex: 0x94A3B8))
                            Text(change).foregroundStyle(changeColor)
                        }
                        .font(.caption)
                    }
                    Spacer()
                    weekButton("chevron.right", label: "下一周") { weekStart = Week.shift(weekStart, by: 1) }
                        .disabled(isThisWeek)
                        .opacity(isThisWeek ? 0.35 : 1)
                }

                if days.allSatisfy({ $0.value == nil }) {
                    Text("这周还没有已批改的作业")
                        .font(.footnote)
                        .foregroundStyle(Color(hex: 0x94A3B8))
                        .frame(maxWidth: .infinity, minHeight: 60)
                } else {
                    HStack(alignment: .bottom) {
                        ForEach(days.indices, id: \.self) { i in
                            dayBar(days[i].label, value: days[i].value, isBest: days[i].value != nil && days[i].value == best)
                        }
                    }
                    .frame(height: 140, alignment: .bottom)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func dayBar(_ label: String, value: Double?, isBest: Bool) -> some View {
        VStack(spacing: 5) {
            if isBest {
                AIStar(size: 13)
            }
            Text(value.map { percentText($0) } ?? "-")
                .font(.caption.weight(.heavy).monospacedDigit())
            Capsule()
                .fill(value.map { Theme.gradient(forAccuracy: $0) } ?? LinearGradient(colors: [Color.white.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 8 + 70 * max(0, (value ?? 0) - 0.4) / 0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(Color(hex: 0x94A3B8))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("周\(label) \(value.map { percentText($0) } ?? "无数据")")
    }

    private func weekButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func ungradedBanner(_ group: ClassGroup) -> some View {
        let ungraded = ungradedSubmissions(group)
        if !ungraded.isEmpty {
            HStack(spacing: 10) {
                AIStar(size: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text("还有 \(ungraded.count) 份未批改")
                        .font(.subheadline.weight(.bold))
                    Text("周报只统计已批改的作业")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button {
                    AnalysisCoordinator.shared.enqueueAll(ungraded)
                } label: {
                    Text("AI 批改")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(Color(hex: 0x1C1917))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(XueQingTheme.starlightGold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .card(padding: 12)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(XueQingTheme.starlightGold.opacity(0.45), lineWidth: 1)
            )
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
                           fill: Theme.gradient(forErrorType: top[i].name))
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
            CardHeader(title: "学生报告") {
                Text("已生成 \(group.students.filter { $0.report(forWeek: weekStart) != nil }.count) / \(group.students.count)")
            }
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
                    StudentAvatar(name: student.name, size: 30)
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
                StudentAvatar(name: student.name, size: 30)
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
            GradientButtonLabel {
                HStack(spacing: 8) {
                    if batchRunning { ProgressView().tint(.white) } else { AIStar(size: 16) }
                    Text(title)
                }
            }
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
