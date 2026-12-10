import SwiftUI
import SwiftData

/// 「学情」页：自定义时间段、全班概况、高频错误、每个学生的学情总结状态
struct ReportsHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]

    @AppStorage(SelectedClass.key) private var selectedClassName = ""
    @AppStorage(PeriodStore.presetKey) private var presetRaw = PeriodPreset.thisWeek.rawValue
    @AppStorage(PeriodStore.customStartKey) private var customStart = PeriodStore.defaultCustomStart
    @AppStorage(PeriodStore.customEndKey) private var customEnd = PeriodStore.defaultCustomEnd
    @State private var editingCustom = false
    @State private var draftStart = Date.now
    @State private var draftEnd = Date.now
    @State private var generatingIDs: Set<PersistentIdentifier> = []
    @State private var batchRunning = false
    @State private var batchDone = 0
    @State private var batchTotal = 0
    @State private var errorText: String?

    private var selectedClass: ClassGroup? {
        SelectedClass.resolve(classes, name: selectedClassName)
    }

    private var preset: PeriodPreset { PeriodPreset(rawValue: presetRaw) ?? .thisWeek }

    private var period: SummaryPeriod {
        PeriodStore.resolve(preset: presetRaw, customStart: customStart, customEnd: customEnd)
    }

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
            .navigationTitle("学情总结")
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
            .sheet(isPresented: $editingCustom) { customSheet }
        }
    }

    // MARK: - 自定义时间段

    private var customSheet: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("开始", selection: $draftStart, in: ...Date.now, displayedComponents: .date)
                    DatePicker("结束", selection: $draftEnd, in: draftStart...Date.now, displayedComponents: .date)
                } footer: {
                    Text("共 \(SummaryPeriod(firstDay: draftStart, lastDay: draftEnd).dayCount) 天。总结只统计这段时间里已批改的作业。")
                }
                Section("快速选择") {
                    ForEach([7, 14, 30, 60, 90], id: \.self) { days in
                        Button("最近 \(days) 天") {
                            draftEnd = .now
                            draftStart = Week.calendar.date(byAdding: .day, value: -(days - 1), to: .now) ?? .now
                        }
                    }
                }
            }
            .navigationTitle("自定义时间段")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { editingCustom = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        customStart = draftStart.timeIntervalSince1970
                        customEnd = max(draftStart, draftEnd).timeIntervalSince1970
                        presetRaw = PeriodPreset.custom.rawValue
                        editingCustom = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func openCustom() {
        draftStart = Date(timeIntervalSince1970: customStart)
        draftEnd = min(Date(timeIntervalSince1970: customEnd), .now)
        if preset != .custom {
            draftStart = period.start
            draftEnd = min(period.lastDay, .now)
        }
        editingCustom = true
    }

    // MARK: - 深空主卡片：时间段选择 + 正确率走势

    private func periodStats(_ group: ClassGroup, _ p: SummaryPeriod) -> WeeklyStats {
        ReportGenerator.stats(group.students.flatMap { ReportGenerator.submissions(of: $0, in: p) })
    }

    /// 把时间段切成若干根柱子：7 天以内按天，更长按若干天一组（最多 8 根）
    private func buckets(_ group: ClassGroup) -> [(label: String, value: Double?)] {
        let p = period
        let cal = Week.calendar
        let subs = group.students.flatMap { ReportGenerator.submissions(of: $0, in: p) }
        let days = p.dayCount
        let count = days <= 7 ? days : min(8, Int((Double(days) / 7).rounded(.up)))
        let size = Int((Double(days) / Double(max(count, 1))).rounded(.up))
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = days <= 7 ? "EEEEE" : "M/d"
        var result: [(label: String, value: Double?)] = []
        var i = 0
        while i < days {
            guard let s = cal.date(byAdding: .day, value: i, to: p.start),
                  let e = cal.date(byAdding: .day, value: min(i + size, days), to: p.start)
            else { break }
            let list = subs.filter { $0.date >= s && $0.date < e }
            let total = list.reduce(0) { $0 + $1.totalCount }
            let correct = list.reduce(0) { $0 + $1.correctCount }
            result.append((label: f.string(from: s), value: total > 0 ? Double(correct) / Double(total) : nil))
            i += size
        }
        return result
    }

    private func heroCard(_ group: ClassGroup) -> some View {
        let p = period
        let stats = periodStats(group, p)
        let before = periodStats(group, p.previous)
        var change = "之前无数据"
        var changeColor = Color(hex: 0x94A3B8)
        if let now = stats.accuracy, let old = before.accuracy {
            let diff = Int(((now - old) * 100).rounded())
            change = diff == 0 ? "与之前持平" : "较之前 \(diff > 0 ? "+" : "")\(diff)%"
            changeColor = diff > 0 ? Color(hex: 0x7DD3FC) : diff < 0 ? Color(hex: 0xFDA4AF) : Color(hex: 0x94A3B8)
        }
        let bars = buckets(group)
        let best = bars.compactMap { $0.value }.max()

        return StarryHeroCard(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(PeriodPreset.allCases) { item in
                            let selected = item == preset
                            Button {
                                if item == .custom {
                                    openCustom()
                                } else {
                                    presetRaw = item.rawValue
                                }
                            } label: {
                                Text(item.label)
                                    .font(.subheadline.weight(selected ? .bold : .regular))
                                    .foregroundStyle(selected ? Color.white : Color(hex: 0xCBD5E1))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 34)
                                    .background(selected ? AnyShapeStyle(Theme.actionGradient) : AnyShapeStyle(Color.white.opacity(0.10)),
                                                in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.label)
                            .font(.headline.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("共 \(p.dayCount) 天 · 对比之前 \(p.dayCount) 天")
                            .font(.caption)
                            .foregroundStyle(Color(hex: 0x94A3B8))
                    }
                    Spacer()
                    if preset == .custom {
                        Button("修改") { openCustom() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xA5B4FC))
                            .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 4) {
                    Text("平均正确率").foregroundStyle(Color(hex: 0x94A3B8))
                    Text(stats.accuracyText).fontWeight(.heavy)
                    Text("·").foregroundStyle(Color(hex: 0x94A3B8))
                    Text(change).foregroundStyle(changeColor)
                    Spacer()
                    Text("\(stats.submissionCount) 份作业").foregroundStyle(Color(hex: 0x94A3B8))
                }
                .font(.caption)

                if bars.allSatisfy({ $0.value == nil }) {
                    Text("这段时间还没有已批改的作业")
                        .font(.footnote)
                        .foregroundStyle(Color(hex: 0x94A3B8))
                        .frame(maxWidth: .infinity, minHeight: 60)
                } else {
                    HStack(alignment: .bottom) {
                        ForEach(bars.indices, id: \.self) { i in
                            dayBar(bars[i].label, value: bars[i].value, isBest: bars[i].value != nil && bars[i].value == best)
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
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Capsule()
                .fill(value.map { Theme.gradient(forAccuracy: $0) } ?? LinearGradient(colors: [Color.white.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 8 + 70 * max(0, (value ?? 0) - 0.4) / 0.6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color(hex: 0x94A3B8))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value.map { percentText($0) } ?? "无数据")")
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
                    Text("学情总结只统计已批改的作业")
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
        let stats = periodStats(group, period)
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
            CardHeader(title: "学生学情总结") {
                Text("已生成 \(group.students.filter { $0.report(for: period) != nil }.count) / \(group.students.count)")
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
        let subs = ReportGenerator.submissions(of: student, in: period)
        let stats = ReportGenerator.stats(subs)
        let low = (stats.accuracy ?? 1) < 0.6
        if let report = student.report(for: period) {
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
                    Chip(text: "无已批改作业")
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
            $0.report(for: period) == nil && !ReportGenerator.submissions(of: $0, in: period).isEmpty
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
            title = "为全班生成学情总结（\(pending.count) 人）"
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
            student.submissions.filter { $0.needsGrading && period.contains($0.date) }
        }
    }

    private func generate(_ student: Student) async {
        let id = student.persistentModelID
        generatingIDs.insert(id)
        defer { generatingIDs.remove(id) }
        do {
            _ = try await ReportGenerator.generate(for: student, period: period, context: context)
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
                _ = try await ReportGenerator.generate(for: student, period: period, context: context)
            } catch {
                failures.append("\(student.name)：\(error.localizedDescription)")
            }
            generatingIDs.remove(id)
            batchDone += 1
        }
        if !failures.isEmpty { errorText = failures.joined(separator: "\n") }
    }
}
