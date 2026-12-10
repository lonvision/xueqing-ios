import SwiftUI
import SwiftData

/// 「学生」页：班级切换 + 班级概况 + 学生列表（本周正确率、最近 5 次趋势、今日状态）
struct StudentsHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]

    @AppStorage(SelectedClass.key) private var selectedClassName = ""
    @State private var search = ""
    @State private var showingNewClass = false
    @State private var showingAddStudent = false
    @State private var showingImport = false
    @State private var confirmingDeleteClass = false
    @State private var managingRoster = false
    @State private var newName = ""

    private var selectedClass: ClassGroup? {
        SelectedClass.resolve(classes, name: selectedClassName)
    }

    private var weekStart: Date { Week.start(of: .now) }

    private var filteredStudents: [Student] {
        let list = selectedClass?.sortedStudents ?? []
        let key = search.trimmed
        return key.isEmpty ? list : list.filter { $0.name.contains(key) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    classChips
                    if let group = selectedClass {
                        metrics(group)
                        studentList(group)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("学生")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SpectrumMiniBars().accessibilityHidden(true)
                }
            }
            .searchable(text: $search, prompt: "搜索姓名")
            .navigationDestination(for: Student.self) { StudentDetailView(student: $0) }
            .navigationDestination(isPresented: $managingRoster) {
                if let group = selectedClass { StudentListView(group: group) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if selectedClass != nil {
                            Button("添加学生", systemImage: "person.badge.plus") {
                                newName = ""
                                showingAddStudent = true
                            }
                            Button("批量导入名单", systemImage: "list.bullet.clipboard") {
                                showingImport = true
                            }
                            Button("调整顺序 / 删除学生", systemImage: "arrow.up.arrow.down") {
                                managingRoster = true
                            }
                            Divider()
                        }
                        Button("新建班级", systemImage: "plus.rectangle.on.rectangle") {
                            newName = ""
                            showingNewClass = true
                        }
                        if selectedClass != nil {
                            Button("删除当前班级", systemImage: "trash", role: .destructive) {
                                confirmingDeleteClass = true
                            }
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityLabel("添加与管理")
                }
            }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView {
                        Label("还没有班级", systemImage: "person.2")
                    } description: {
                        Text("新建班级后，可以批量粘贴学生名单")
                    } actions: {
                        Button("新建班级") {
                            newName = ""
                            showingNewClass = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if selectedClass?.students.isEmpty == true {
                    ContentUnavailableView {
                        Label("班级里还没有学生", systemImage: "person.badge.plus")
                    } description: {
                        Text("可以一次粘贴整个班的名单")
                    } actions: {
                        Button("批量导入名单") { showingImport = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .alert("新建班级", isPresented: $showingNewClass) {
                TextField("班级名称，如 四年级(2)班", text: $newName)
                Button("取消", role: .cancel) {}
                Button("创建") {
                    let name = newName.trimmed
                    guard !name.isEmpty, !classes.contains(where: { $0.name == name }) else { return }
                    context.insert(ClassGroup(name: name))
                    try? context.save()
                    selectedClassName = name
                }
            }
            .alert("添加学生", isPresented: $showingAddStudent) {
                TextField("姓名", text: $newName)
                Button("取消", role: .cancel) {}
                Button("添加") {
                    if let group = selectedClass { Roster.add([newName], to: group, context: context) }
                }
            }
            .sheet(isPresented: $showingImport) {
                RosterImportSheet { names in
                    if let group = selectedClass { Roster.add(names, to: group, context: context) }
                }
            }
            .confirmationDialog(
                "删除「\(selectedClass?.name ?? "")」会同时删除班里所有学生、作业记录和学情总结，不能恢复。",
                isPresented: $confirmingDeleteClass,
                titleVisibility: .visible
            ) {
                Button("删除班级", role: .destructive) { deleteSelectedClass() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    // MARK: - 班级胶囊

    private var classChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(classes) { group in
                    let selected = group.persistentModelID == selectedClass?.persistentModelID
                    Button {
                        selectedClassName = group.name
                    } label: {
                        Text("\(group.name) · \(group.students.count)")
                            .font(.subheadline.weight(selected ? .bold : .regular))
                            .foregroundStyle(selected ? Color.white : Theme.accentText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? Theme.accent : XueQingTheme.chipBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if !classes.isEmpty {
                    Button {
                        newName = ""
                        showingNewClass = true
                    } label: {
                        Text("+ 班级")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 概况

    private func metrics(_ group: ClassGroup) -> some View {
        let students = group.students
        let stats = ReportGenerator.stats(students.flatMap { ReportGenerator.submissions(of: $0, weekStart: weekStart) })
        let missing = students.filter { $0.todaySubmissions.isEmpty }.count
        let attention = students.filter(\.needsAttention).count
        return HStack(spacing: 10) {
            MetricTile(title: "本周平均", value: stats.accuracyText, stripe: Theme.skyGradient)
            MetricTile(title: "今日未交", value: "\(missing)", stripe: Theme.indigoGradient)
            MetricTile(title: "需关注", value: "\(attention)", tint: attention > 0 ? Theme.coral : .primary, stripe: Theme.coralGradient)
        }
    }

    // MARK: - 学生列表

    private func studentList(_ group: ClassGroup) -> some View {
        let list = filteredStudents
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(search.trimmed.isEmpty ? "按名单顺序" : "搜索结果 \(list.count) 人")
                Spacer()
                Text("近 5 次 · 本周正确率")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            ForEach(list) { student in
                Divider().padding(.leading, 62)
                NavigationLink(value: student) {
                    StudentRow(student: student, weekStart: weekStart)
                }
                .buttonStyle(.plain)
            }
        }
        .cardBackground()
    }

    private func deleteSelectedClass() {
        guard let group = selectedClass else { return }
        for student in group.students {
            for sub in student.submissions { ImageStore.delete(sub.imageFileNames) }
        }
        context.delete(group)
        try? context.save()
        selectedClassName = classes.first { $0.persistentModelID != group.persistentModelID }?.name ?? ""
    }
}

private struct StudentRow: View {
    let student: Student
    let weekStart: Date

    var body: some View {
        let attention = student.needsAttention
        let week = ReportGenerator.stats(ReportGenerator.submissions(of: student, weekStart: weekStart))
        HStack(spacing: 12) {
            StudentAvatar(name: student.name, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(student.name).font(.body.weight(.bold))
                todayChip(attention: attention)
            }
            Spacer()
            MiniBars(values: student.recentAccuracies())
            Text(week.accuracyText)
                .font(.headline.weight(.black).monospacedDigit())
                .foregroundStyle(attention ? Theme.coral : .primary)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func todayChip(attention: Bool) -> some View {
        let today = student.todaySubmissions
        let ungraded = today.filter(\.needsGrading).count
        if attention, today.isEmpty || today.allSatisfy({ $0.status == .done }) {
            Chip(text: "正确率连续下滑", color: Theme.coral)
        } else if today.isEmpty {
            Chip(text: "今日未交")
        } else if ungraded > 0 {
            Chip(text: "\(ungraded) 份未批改", color: Theme.warning)
        } else if today.contains(where: \.isGrading) {
            Chip(text: "AI 批改中", color: Theme.info)
        } else {
            Chip(text: "今日已批改", color: Theme.success)
        }
    }
}
