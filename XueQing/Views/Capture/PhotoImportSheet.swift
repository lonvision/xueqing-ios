import SwiftUI
import SwiftData
import PhotosUI

/// 从相册给某个学生导入作业照片：按拍摄日期自动分组，每组存成一份作业，日期和作业名可以改
struct PhotoImportSheet: View {
    let student: Student
    let items: [PhotosPickerItem]

    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    @AppStorage(AppConfig.Keys.defaultSubject) var subject = "数学"

    @State var groups: [ImportGroup] = []
    @State var loading = true
    @State var saving = false
    @State var errorText: String?

    private var pageCount: Int {
        groups.reduce(0) { $0 + $1.images.count }
    }

    var body: some View {
        NavigationStack {
            Form {
                if loading {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("正在读取照片和拍摄日期…")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if groups.isEmpty {
                    Section {
                        Text("没有读到可用的照片。")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        TextField("科目", text: $subject)
                    } header: {
                        Text("科目")
                    } footer: {
                        Text("共 \(pageCount) 张照片，按拍摄日期分成 \(groups.count) 份作业。同一天的照片算一份作业的多页。")
                    }

                    ForEach($groups) { $group in
                        Section {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(group.images.indices, id: \.self) { i in
                                        Image(uiImage: group.images[i])
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 64, height: 80)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            DatePicker("作业日期", selection: $group.date, in: ...Date.now, displayedComponents: .date)
                            TextField("作业名", text: $group.title)
                        } header: {
                            HStack(spacing: 6) {
                                if group.recognized {
                                    Image(systemName: "calendar.badge.checkmark")
                                        .foregroundStyle(Theme.sky)
                                    Text("识别到拍摄日期 · \(group.images.count) 张")
                                } else {
                                    Image(systemName: "calendar.badge.exclamationmark")
                                        .foregroundStyle(Theme.gold)
                                    Text("未识别到日期，请确认 · \(group.images.count) 张")
                                }
                            }
                        }
                    }

                    if AppConfig.autoAnalyze {
                        Section {
                            Label("导入后会自动加入 AI 批改", systemImage: "sparkle")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("导入 · \(student.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(groups.count > 1 ? "导入 \(groups.count) 份" : "导入") { save() }
                        .disabled(loading || saving || groups.isEmpty)
                }
            }
            .errorAlert($errorText)
            .task {
                let photos = await PhotoImport.load(items)
                groups = PhotoImport.groupByDay(photos) { "\($0.dayLabel)作业" }
                loading = false
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        saving = true
        defer { saving = false }
        let subj = subject.trimmed.isEmpty ? "数学" : subject.trimmed
        do {
            var created: [Submission] = []
            for group in groups {
                let names = try group.images.map { try ImageStore.save($0) }
                let title = group.title.trimmed.isEmpty ? "\(group.date.dayLabel)作业" : group.title.trimmed
                let submission = Submission(subject: subj, title: title)
                context.insert(submission)
                submission.date = group.date
                submission.student = student
                submission.imageFileNames = names
                created.append(submission)
            }
            try context.save()
            if AppConfig.autoAnalyze {
                AnalysisCoordinator.shared.enqueueAll(created)
            }
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
