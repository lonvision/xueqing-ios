import SwiftUI
import SwiftData

struct StudentListView: View {
    @Environment(\.modelContext) private var context
    @Bindable var group: ClassGroup

    @State private var showingAdd = false
    @State private var newName = ""
    @State private var showingImport = false

    var body: some View {
        List {
            ForEach(group.sortedStudents) { student in
                NavigationLink(value: student) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(student.name)
                        Text("作业 \(student.submissions.count) 次")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let list = group.sortedStudents
                for i in offsets { context.delete(list[i]) }
            }
            .onMove { from, to in
                var list = group.sortedStudents
                list.move(fromOffsets: from, toOffset: to)
                for (i, student) in list.enumerated() { student.sortIndex = i }
            }
        }
        .overlay {
            if group.students.isEmpty {
                ContentUnavailableView("还没有学生", systemImage: "person.badge.plus", description: Text("点右上角添加，或批量粘贴名单"))
            }
        }
        .navigationTitle(group.name)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Menu {
                    Button("添加学生", systemImage: "person.badge.plus") {
                        newName = ""
                        showingAdd = true
                    }
                    Button("批量导入名单", systemImage: "list.bullet.clipboard") {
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
            RosterImportSheet { addStudents($0) }
        }
    }

    private func addStudents(_ names: [String]) {
        Roster.add(names, to: group, context: context)
    }
}

// MARK: - 名单工具

enum Roster {
    /// 把名字加入班级（跳过空名和重名），排在名单最后
    static func add(_ names: [String], to group: ClassGroup, context: ModelContext) {
        var existing = Set(group.students.map(\.name))
        var next = (group.students.map(\.sortIndex).max() ?? -1) + 1
        for name in names.map(\.trimmed) where !name.isEmpty && !existing.contains(name) {
            let student = Student(name: name, sortIndex: next)
            context.insert(student)
            student.classGroup = group
            existing.insert(name)
            next += 1
        }
        try? context.save()
    }

    static func parse(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "\n,，、 \t"))
            .map(\.trimmed)
            .filter { !$0.isEmpty }
    }
}

/// 批量粘贴名单
struct RosterImportSheet: View {
    let onImport: ([String]) -> Void

    @Environment(\.dismiss) var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading) {
                Text("每行一个名字，也可以用逗号、顿号或空格分隔。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .padding(4)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
            }
            .padding()
            .navigationTitle("批量导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("导入") {
                        onImport(Roster.parse(text))
                        dismiss()
                    }
                }
            }
        }
    }
}
