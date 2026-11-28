import SwiftUI
import SwiftData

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
                        HStack {
                            Text(group.name)
                            Spacer()
                            Text("\(group.students.count) 人").foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(classes[i]) }
                }
            }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView("还没有班级", systemImage: "person.3", description: Text("点右上角 + 新建班级"))
                }
            }
            .navigationTitle("班级")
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
                TextField("班级名称", text: $newName)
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
                VStack(alignment: .leading) {
                    Text("每行一个名字，也可以用逗号、顿号或空格分隔。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $importText)
                        .border(Color.gray.opacity(0.3))
                }
                .padding()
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
