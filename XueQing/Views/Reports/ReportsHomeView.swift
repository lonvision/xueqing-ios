import SwiftUI
import SwiftData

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
            List {
                Section {
                    Picker("班级", selection: $selectedClassID) {
                        ForEach(classes) { group in
                            Text(group.name).tag(Optional(group.persistentModelID))
                        }
                    }
                    HStack {
                        Button { weekStart = Week.shift(weekStart, by: -1) } label: {
                            Image(systemName: "chevron.left")
                        }
                        Spacer()
                        Text(Week.label(weekStart)).font(.headline)
                        Spacer()
                        Button { weekStart = Week.shift(weekStart, by: 1) } label: {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(weekStart >= Week.start(of: .now))
                    }
                    .buttonStyle(.borderless)
                }

                if let group = selectedClass {
                    classOverview(group)

                    let ungraded = ungradedSubmissions(group)
                    if !ungraded.isEmpty {
                        Section {
                            Button("AI 批改本周未批改的（\(ungraded.count) 份）", systemImage: "sparkles") {
                                AnalysisCoordinator.shared.enqueueAll(ungraded)
                            }
                        } footer: {
                            Text("周报只统计已批改的作业。也可以进入单份作业手动录入结果。")
                        }
                    }

                    Section {
                        Button {
                            Task { await generateAll(group) }
                        } label: {
                            Label(batchRunning ? "正在逐个生成…" : "为全班生成报告", systemImage: "sparkles")
                        }
                        .disabled(batchRunning)
                    }

                    Section("学生") {
                        ForEach(group.sortedStudents) { student in
                            studentRow(student)
                        }
                    }
                }
            }
            .navigationTitle("周报告")
            .navigationDestination(for: WeeklyReport.self) { ReportDetailView(report: $0) }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView("暂无班级", systemImage: "doc.text", description: Text("先到「学生」页添加班级"))
                }
            }
            .onAppear {
                if selectedClassID == nil { selectedClassID = classes.first?.persistentModelID }
            }
            .errorAlert($errorText)
        }
    }

    @ViewBuilder
    private func classOverview(_ group: ClassGroup) -> some View {
        let subs = group.students.flatMap { ReportGenerator.submissions(of: $0, weekStart: weekStart) }
        let stats = ReportGenerator.stats(subs)
        Section("全班概况") {
            HStack(spacing: 12) {
                StatTile(title: "已批改作业", value: "\(stats.submissionCount)")
                StatTile(title: "平均正确率", value: stats.accuracyText)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            if !stats.errorTypeCounts.isEmpty {
                LabeledContent("高频错误", value: stats.errorTypeCounts.prefix(3).map { "\($0.name)×\($0.count)" }.joined(separator: " "))
            }
            if !stats.pointCounts.isEmpty {
                LabeledContent("共性薄弱点", value: stats.pointCounts.prefix(3).map { $0.name }.joined(separator: "、"))
            }
        }
    }

    @ViewBuilder
    private func studentRow(_ student: Student) -> some View {
        let count = ReportGenerator.submissions(of: student, weekStart: weekStart).count
        if let report = student.report(forWeek: weekStart) {
            NavigationLink(value: report) {
                HStack {
                    Text(student.name)
                    Spacer()
                    Text(String(format: "%.0f%%", report.accuracy * 100)).foregroundStyle(.secondary)
                    Image(systemName: "doc.text.fill").foregroundStyle(.green)
                }
            }
        } else {
            HStack {
                Text(student.name)
                Spacer()
                Text("\(count) 份已批改").font(.caption).foregroundStyle(.secondary)
                if generatingIDs.contains(student.persistentModelID) {
                    ProgressView()
                } else {
                    Button("生成") { Task { await generate(student) } }
                        .buttonStyle(.borderless)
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
