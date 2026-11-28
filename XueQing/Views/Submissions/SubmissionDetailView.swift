import SwiftUI
import SwiftData

/// 查看照片 + 校对 AI 批改结果
struct SubmissionDetailView: View {
    @Bindable var submission: Submission

    @State private var images: [UIImage] = []
    @State private var mistakes: [Mistake] = []
    @State private var annotated: [UIImage] = []
    @State private var showMarks = true
    @State private var currentPage = 0
    @State private var previewIndex: Int?
    @State private var confirmingRegrade = false
    @State private var saving = false
    @State private var notice: String?
    private let errorTypes = AppConfig.errorTypes

    private var hasMarks: Bool {
        submission.status == .done && mistakes.contains(where: \.hasMark)
    }

    /// 当前显示的图片：有圈注且打开开关时显示圈注版
    private var displayImages: [UIImage] {
        hasMarks && showMarks && annotated.count == images.count ? annotated : images
    }

    var body: some View {
        Form {
            Section {
                if images.isEmpty {
                    Text("没有找到照片").foregroundStyle(.secondary)
                } else {
                    TabView(selection: $currentPage) {
                        ForEach(displayImages.indices, id: \.self) { i in
                            Image(uiImage: displayImages[i])
                                .resizable()
                                .scaledToFit()
                                .onTapGesture { previewIndex = i }
                                .tag(i)
                        }
                    }
                    .tabViewStyle(.page)
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                    .frame(height: 380)
                }

                if hasMarks {
                    Toggle("显示错题圈注", isOn: $showMarks)
                }
                if !images.isEmpty {
                    HStack {
                        Button {
                            Task { await save([displayImages[safe: currentPage]].compactMap { $0 }) }
                        } label: {
                            Label("保存本页", systemImage: "square.and.arrow.down")
                        }
                        Spacer()
                        if images.count > 1 {
                            Button {
                                Task { await save(displayImages) }
                            } label: {
                                Label("全部保存", systemImage: "square.and.arrow.down.on.square")
                            }
                            Spacer()
                        }
                        if let image = displayImages[safe: currentPage] {
                            ShareLink(
                                item: Image(uiImage: image),
                                preview: SharePreview(shareTitle, image: Image(uiImage: image))
                            ) {
                                Label("分享", systemImage: "square.and.arrow.up")
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(saving)
                }
            } footer: {
                Text("\(submission.student?.name ?? "") · \(submission.date.shortLabel) · 共 \(submission.imageFileNames.count) 页，点图片可放大。"
                     + (hasMarks && showMarks ? "保存和分享的是圈注后的图片。" : ""))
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
                            if let page = m.page, m.box != nil {
                                HStack {
                                    Label("已在第 \(page) 页圈出", systemImage: "circle.dashed")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                    Spacer()
                                    Button("去掉圈注") {
                                        m.box = nil
                                        m.page = nil
                                    }
                                    .font(.caption)
                                    .buttonStyle(.borderless)
                                }
                            }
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
            refreshAnnotated()
        }
        .onChange(of: mistakes) { _, newValue in
            submission.mistakes = newValue
            refreshAnnotated()
        }
        .alert("提示", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(notice ?? "")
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
            ImagePreview(image: displayImages[safe: item.index] ?? images[item.index]) { previewIndex = nil }
        }
    }

    private var shareTitle: String {
        "\(submission.student?.name ?? "作业") \(submission.subject) \(submission.date.dayLabel)"
    }

    private func refreshAnnotated() {
        annotated = images.enumerated().map { index, image in
            ImageAnnotator.render(image, mistakes: mistakes, pageIndex: index)
        }
    }

    private func save(_ list: [UIImage]) async {
        guard !list.isEmpty else { return }
        saving = true
        defer { saving = false }
        do {
            try await PhotoSaver.save(list)
            notice = "已保存 \(list.count) 张图片到相册。"
        } catch {
            notice = error.localizedDescription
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
