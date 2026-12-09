import SwiftUI
import SwiftData

/// 班级列表页（暗夜星卷视觉版）：三阶色彩头像、删除同步清理照片、流畅跳转学生名单。
struct ClassListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]

    @State private var showingAdd = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(classes) { group in
                    NavigationLink(value: group) {
                        HStack(spacing: 12) {
                            StudentAvatar(name: group.name, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name)
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(XueQingTheme.textPrimary)
                                Text("\(group.students.count) 名学生")
                                    .font(.caption)
                                    .foregroundStyle(XueQingTheme.textSecondary)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                }
                .onDelete { offsets in
                    for i in offsets {
                        let group = classes[i]
                        for student in group.students {
                            for sub in student.submissions {
                                ImageStore.delete(sub.imageFileNames)
                            }
                        }
                        context.delete(group)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(XueQingTheme.pageBackground.ignoresSafeArea())
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView("还没有班级", systemImage: "person.2", description: Text("点右上角 + 新建班级"))
                }
            }
            .navigationTitle("班级与学生")
            .navigationDestination(for: ClassGroup.self) { StudentListView(group: $0) }
            .toolbar {
                Button {
                    newName = ""
                    showingAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
            .alert("新建班级", isPresented: $showingAdd) {
                TextField("班级名称（如：四年级 2 班）", text: $newName)
                Button("取消", role: .cancel) {}
                Button("创建") {
                    let name = newName.trimmed
                    if !name.isEmpty { context.insert(ClassGroup(name: name)) }
                }
            }
        }
    }
}

struct StudentListView: View {
    @Environment(\.modelContext) private var context
    @Bindable var group: ClassGroup

    @State private var showingAdd = false
    @State private var newName = ""
    @State private var showingImport = false
    @State private var importText = ""

    var body: some View {
        List {
            ForEach(group.sortedStudents) { student in
                NavigationLink(value: student) {
                    HStack(spacing: 12) {
                        StudentAvatar(name: student.name, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(student.name)
                                .font(.body.weight(.bold))
                                .foregroundStyle(XueQingTheme.textPrimary)
                            Text("作业 \(student.submissions.count) 次")
                                .font(.caption)
                                .foregroundStyle(XueQingTheme.textSecondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(XueQingTheme.cardBackground)
            }
            .onDelete { offsets in
                let list = group.sortedStudents
                for i in offsets {
                    let target = list[i]
                    for sub in target.submissions {
                        ImageStore.delete(sub.imageFileNames)
                    }
                    context.delete(target)
                }
            }
            .onMove { from, to in
                var list = group.sortedStudents
                list.move(fromOffsets: from, toOffset: to)
                for (i, student) in list.enumerated() { student.sortIndex = i }
            }
        }
        .scrollContentBackground(.hidden)
        .background(XueQingTheme.pageBackground.ignoresSafeArea())
        .overlay {
            if group.students.isEmpty {
                ContentUnavailableView("还没有学生", systemImage: "person.badge.plus", description: Text("点右上角添加，或批量粘贴名单"))
            }
        }
        .navigationTitle(group.name)
        .navigationDestination(for: Student.self) { StudentDetailView(student: $0) }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Menu {
                    Button("添加学生", systemImage: "person.badge.plus") {
                        newName = ""
                        showingAdd = true
                    }
                    Button("批量导入名单", systemImage: "list.bullet.clipboard") {
                        importText = ""
                        showingImport = true
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("添加学生", isPresented: $showingAdd) {
            TextField("姓名", text: $newName)
            Button("取消", role: .cancel) {}
            Button("添加") { addStudents([newName.trimmed]) }
        }
        .sheet(isPresented: $showingImport) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 10) {
                    Text("每行一个名字，也可以用逗号、顿号或空格分隔。")
                        .font(.footnote)
                        .foregroundStyle(XueQingTheme.textSecondary)
                    TextEditor(text: $importText)
                        .padding(8)
                        .background(XueQingTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
                        )
                }
                .padding()
                .background(XueQingTheme.pageBackground.ignoresSafeArea())
                .navigationTitle("批量导入")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showingImport = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("导入") {
                            let names = importText
                                .components(separatedBy: CharacterSet(charactersIn: "\n,，、 \t"))
                                .map(\.trimmed)
                            addStudents(names)
                            showingImport = false
                        }
                    }
                }
            }
        }
    }

    private func addStudents(_ names: [String]) {
        let existing = Set(group.students.map(\.name))
        var next = (group.students.map(\.sortIndex).max() ?? -1) + 1
        for name in names where !name.isEmpty && !existing.contains(name) {
            let student = Student(name: name, sortIndex: next)
            context.insert(student)
            student.classGroup = group
            next += 1
        }
        try? context.save()
    }
}
