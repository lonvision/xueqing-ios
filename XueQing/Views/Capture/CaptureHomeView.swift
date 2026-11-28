import SwiftUI
import SwiftData

struct CaptureHomeView: View {
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]
    @Query(sort: \Submission.date, order: .reverse) private var allSubmissions: [Submission]

    @AppStorage(AppConfig.Keys.defaultSubject) private var subject = "数学"
    @AppStorage(AppConfig.Keys.autoAnalyze) private var autoAnalyze = false
    @State private var selectedClassID: PersistentIdentifier?
    @State private var title = ""
    @State private var showingBatch = false

    private var selectedClass: ClassGroup? {
        classes.first { $0.persistentModelID == selectedClassID } ?? classes.first
    }

    private var todaySubmissions: [Submission] {
        allSubmissions.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var effectiveTitle: String {
        title.trimmed.isEmpty ? "\(Date.now.dayLabel)作业" : title.trimmed
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("本次作业") {
                    Picker("班级", selection: $selectedClassID) {
                        ForEach(classes) { group in
                            Text(group.name).tag(Optional(group.persistentModelID))
                        }
                    }
                    TextField("科目", text: $subject)
                    TextField("作业名（可选，默认用日期）", text: $title)
                }

                Section {
                    Button {
                        showingBatch = true
                    } label: {
                        Label("按名单连拍", systemImage: "camera.on.rectangle")
                    }
                    .disabled(selectedClass?.students.isEmpty ?? true)
                } footer: {
                    Text(autoAnalyze
                         ? "按学生顺序依次扫描，拍完一位自动切到下一位，拍完后自动 AI 批改。"
                         : "按学生顺序依次扫描，拍完一位自动切到下一位。拍完只保存照片，需要时再点「AI 批改」。")
                }

                Section("今天已录入 \(todaySubmissions.count) 份") {
                    let ungraded = todaySubmissions.filter(\.needsGrading)
                    if !ungraded.isEmpty {
                        Button("AI 批改今天未批改的（\(ungraded.count) 份）", systemImage: "sparkles") {
                            AnalysisCoordinator.shared.enqueueAll(ungraded)
                        }
                    }
                    ForEach(todaySubmissions) { sub in
                        NavigationLink(value: sub) {
                            SubmissionRow(submission: sub, showStudent: true)
                        }
                    }
                }
            }
            .navigationTitle("拍作业")
            .navigationDestination(for: Submission.self) { SubmissionDetailView(submission: $0) }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView(
                        "先添加班级和学生",
                        systemImage: "person.3",
                        description: Text("到「学生」页新建班级并导入名单")
                    )
                }
            }
            .onAppear {
                if selectedClassID == nil { selectedClassID = classes.first?.persistentModelID }
            }
            .fullScreenCover(isPresented: $showingBatch) {
                if let group = selectedClass {
                    BatchCaptureView(students: group.sortedStudents, subject: subject.trimmed, title: effectiveTitle)
                }
            }
        }
    }
}
