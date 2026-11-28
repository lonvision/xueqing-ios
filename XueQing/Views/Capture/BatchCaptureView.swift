import SwiftUI
import SwiftData
import PhotosUI

/// 按名单连拍：一次处理一位学生，保存后自动跳到下一位。
struct BatchCaptureView: View {
    let students: [Student]
    let subject: String
    let title: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var index = 0
    @State private var showingScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var capturedIDs: Set<PersistentIdentifier> = []
    @State private var errorText: String?

    private var current: Student? {
        students.indices.contains(index) ? students[index] : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let student = current {
                    Spacer()
                    Text("\(index + 1) / \(students.count)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text(student.name)
                        .font(.system(size: 52, weight: .bold))
                    if capturedIDs.contains(student.persistentModelID) {
                        Label("已拍过，再拍会新增一份", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Spacer()

                    Button {
                        showingScanner = true
                    } label: {
                        Label("扫描作业", systemImage: "doc.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!DocumentScanner.isSupported)

                    PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                        Label("从相册选择", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    HStack {
                        Button("上一位") { index -= 1 }
                            .disabled(index == 0)
                        Spacer()
                        Button("跳过") { index += 1 }
                    }
                    .padding(.top, 8)
                } else {
                    ContentUnavailableView(
                        "全部完成",
                        systemImage: "checkmark.seal",
                        description: Text(AppConfig.autoAnalyze
                            ? "本次录入 \(capturedIDs.count) 份，正在后台 AI 批改"
                            : "本次录入 \(capturedIDs.count) 份，已保存。需要时可在列表里点「AI 批改」")
                    )
                    Button("返回") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .navigationTitle("\(subject) · \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("结束") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showingScanner) {
                DocumentScanner(
                    onFinish: { images in
                        showingScanner = false
                        save(images)
                    },
                    onCancel: { showingScanner = false }
                )
                .ignoresSafeArea()
            }
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    var images: [UIImage] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let image = UIImage(data: data) {
                            images.append(image)
                        }
                    }
                    photoItems = []
                    save(images)
                }
            }
            .errorAlert($errorText)
        }
    }

    private func save(_ images: [UIImage]) {
        guard let student = current, !images.isEmpty else { return }
        do {
            let names = try images.map { try ImageStore.save($0) }
            let submission = Submission(subject: subject, title: title)
            context.insert(submission)
            submission.student = student
            submission.imageFileNames = names
            try context.save()
            capturedIDs.insert(student.persistentModelID)
            if AppConfig.autoAnalyze {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            index += 1
        } catch {
            errorText = error.localizedDescription
        }
    }
}
