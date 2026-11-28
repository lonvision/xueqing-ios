import SwiftUI
import SwiftData

/// 查看照片 + 校对 AI 批改结果
struct SubmissionDetailView: View {
    @Bindable var submission: Submission

    @State private var images: [UIImage] = []
    @State private var mistakes: [Mistake] = []
    @State private var previewIndex: Int?
    @State private var confirmingRegrade = false
    private let errorTypes = AppConfig.errorTypes

    var body: some View {
        Form {
            Section {
                if images.isEmpty {
                    Text("没有找到照片").foregroundStyle(.secondary)
                } else {
                    TabView {
                        ForEach(images.indices, id: \.self) { i in
                            Image(uiImage: images[i])
                                .resizable()
                                .scaledToFit()
                                .onTapGesture { previewIndex = i }
                        }
                    }
                    .tabViewStyle(.page)
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                    .frame(height: 380)
                }
            } footer: {
                Text("\(submission.student?.name ?? "") · \(submission.date.shortLabel) · 共 \(submission.imageFileNames.count) 页，点图片可放大")
            }

            Section {
                HStack {
                    StatusBadge(status: submission.status)
                    Spacer()
                    if submission.isGrading {
                        ProgressView()
                    }
                }
                if let message = submission.errorMessage, submission.status == .failed {
                    Text(message).font(.footnote).foregroundStyle(.red)
                }
                if !submission.isGrading {
                    Button(submission.status == .done ? "重新 AI 批改" : "AI 批改", systemImage: "sparkles") {
                        if submission.status == .done {
                            confirmingRegrade = true
                        } else {
                            AnalysisCoordinator.shared.enqueue(submission)
                        }
                    }
                }
                if submission.needsGrading {
                    Button("手动录入结果", systemImage: "square.and.pencil") {
                        submission.errorMessage = nil
                        submission.status = .done
                    }
                }
            } header: {
                Text("批改")
            } footer: {
                if submission.needsGrading {
                    Text("照片已保存。可以让 AI 批改，也可以自己录入题数、正确数和错题。")
                }
            }

            if submission.status == .done {
                Section("结果") {
                    Stepper("题目数：\(submission.totalCount)", value: $submission.totalCount, in: 0...300)
                    Stepper("正确：\(submission.correctCount)", value: $submission.correctCount, in: 0...max(submission.totalCount, 0))
                }

                Section("错题（\(mistakes.count)）") {
                    ForEach($mistakes) { $m in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                TextField("题号", text: $m.no)
                                    .frame(width: 70)
                                Picker("类型", selection: $m.type) {
                                    ForEach(typeOptions(including: m.type), id: \.self) { Text($0).tag($0) }
                                }
                            }
                            TextField("知识点", text: $m.point)
                            TextField("说明", text: $m.note, axis: .vertical)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { mistakes.remove(atOffsets: $0) }

                    Button("添加错题", systemImage: "plus") {
                        mistakes.append(Mistake(no: "", type: errorTypes.first ?? "其他", point: "", note: ""))
                    }
                }

                Section("评语") {
                    TextField("评语", text: $submission.summary, axis: .vertical)
                }

                Section {
                    Toggle("已人工确认", isOn: $submission.reviewed)
                } footer: {
                    Text("AI 可能看错手写内容，建议快速核对后再勾选。")
                }
            }
        }
        .navigationTitle("\(submission.subject) · \(submission.title)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            images = submission.imageFileNames.compactMap { ImageStore.load($0) }
            mistakes = submission.mistakes
        }
        .onChange(of: mistakes) { _, newValue in
            submission.mistakes = newValue
        }
        .onChange(of: submission.statusRaw) { _, _ in
            mistakes = submission.mistakes
        }
        .onChange(of: submission.totalCount) { _, total in
            if submission.correctCount > total { submission.correctCount = total }
        }
        .confirmationDialog("重新 AI 批改会覆盖当前结果（包括你手动改过的内容）", isPresented: $confirmingRegrade, titleVisibility: .visible) {
            Button("重新批改", role: .destructive) {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            Button("取消", role: .cancel) {}
        }
        .fullScreenCover(item: Binding(
            get: { previewIndex.map { PreviewItem(index: $0) } },
            set: { previewIndex = $0?.index }
        )) { item in
            ImagePreview(image: images[item.index]) { previewIndex = nil }
        }
    }

    private func typeOptions(including current: String) -> [String] {
        errorTypes.contains(current) || current.isEmpty ? errorTypes : errorTypes + [current]
    }
}

private struct PreviewItem: Identifiable {
    let index: Int
    var id: Int { index }
}

private struct ImagePreview: View {
    let image: UIImage
    let onClose: () -> Void
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(MagnifyGesture().onChanged { scale = max(1, $0.magnification) })
                .onTapGesture(count: 2) { scale = scale > 1 ? 1 : 2.5 }
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .padding()
        }
    }
}
