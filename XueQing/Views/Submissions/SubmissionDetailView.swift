import SwiftUI
import SwiftData

/// 查看照片 + 校对批改结果
struct SubmissionDetailView: View {
    @Bindable var submission: Submission

    @State private var images: [UIImage] = []
    @State private var mistakes: [Mistake] = []
    /// 圈注版（保存、分享用的就是它）
    @State private var annotated: [UIImage] = []
    /// 选中错题后，那一页带高亮的显示版（只在屏幕上显示）
    @State private var highlightPage: Int?
    @State private var highlightImage: UIImage?
    @State private var selectedMistakeID: UUID?
    @State private var editingMistake: Mistake?
    @State private var editingScore = false
    @State private var showMarks = true
    @State private var currentPage = 0
    @State private var previewIndex: Int?
    @State private var confirmingRegrade = false
    @State private var saving = false
    @State private var notice: String?
    private let errorTypes = AppConfig.errorTypes

    private var isDone: Bool { submission.status == .done }

    private var hasMarks: Bool {
        isDone && mistakes.contains(where: \.hasMark)
    }

    private var showingAnnotated: Bool {
        hasMarks && showMarks && annotated.count == images.count
    }

    /// 屏幕上显示的第 i 页
    private func displayImage(_ i: Int) -> UIImage? {
        guard images.indices.contains(i) else { return nil }
        guard showingAnnotated else { return images[i] }
        if highlightPage == i, let highlightImage { return highlightImage }
        return annotated[i]
    }

    /// 保存、分享用的图片（不带高亮）
    private var exportImages: [UIImage] {
        showingAnnotated ? annotated : images
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                scoreCard
                photoCard
                if isDone {
                    mistakesSection
                    commentCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(submission.student?.name ?? "作业").font(.headline)
                    Text("\(submission.subject) · \(submission.date.shortLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onAppear {
            images = submission.imageFileNames.compactMap { ImageStore.load($0) }
            mistakes = submission.mistakes
            refreshAnnotated()
        }
        .onChange(of: mistakes) { _, newValue in
            submission.mistakes = newValue
            refreshAnnotated()
        }
        .onChange(of: submission.statusRaw) { _, _ in
            selectedMistakeID = nil
            mistakes = submission.mistakes
        }
        .onChange(of: submission.totalCount) { _, total in
            if submission.correctCount > total { submission.correctCount = total }
        }
        .alert("提示", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
        .confirmationDialog("重新 AI 批改会覆盖当前结果（包括你手动改过的内容）", isPresented: $confirmingRegrade, titleVisibility: .visible) {
            Button("重新批改", role: .destructive) {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            Button("取消", role: .cancel) {}
        }
        .sheet(item: $editingMistake) { m in
            MistakeEditor(
                draft: m,
                isNew: !mistakes.contains { $0.id == m.id },
                errorTypes: typeOptions(including: m.type),
                onSave: { saveMistake($0) },
                onDelete: { deleteMistake(m.id) }
            )
        }
        .fullScreenCover(item: Binding(
            get: { previewIndex.map { PreviewItem(index: $0) } },
            set: { previewIndex = $0?.index }
        )) { item in
            if let image = displayImage(item.index) {
                ImagePreview(image: image) { previewIndex = nil }
            }
        }
    }

    // MARK: - 分数 / 状态

    @ViewBuilder
    private var scoreCard: some View {
        if isDone {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text("\(submission.correctCount)")
                                .font(.system(size: 34, weight: .bold).monospacedDigit())
                            Text("/\(submission.totalCount)")
                                .font(.title3.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text("正确率 \(percentText(submission.accuracy))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Spacer()
                            if submission.reviewed {
                                Chip(text: "已人工确认", color: Theme.sky, systemImage: "checkmark.seal.fill")
                            } else {
                                Chip(text: "待确认", color: Theme.gold)
                            }
                        }
                        ratioBar
                        HStack {
                            Text("对 \(submission.correctCount)").foregroundStyle(Theme.sky)
                            Spacer()
                            Text(mistakeSummary).foregroundStyle(Theme.coral)
                        }
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }
                }

                if editingScore || submission.totalCount == 0 {
                    Divider()
                    Stepper("题目数：\(submission.totalCount)", value: $submission.totalCount, in: 0...300)
                    Stepper("正确：\(submission.correctCount)", value: $submission.correctCount, in: 0...max(submission.totalCount, 0))
                }
                if submission.totalCount > 0 {
                    Button(editingScore ? "收起" : "修改题数和正确数") {
                        withAnimation { editingScore.toggle() }
                    }
                    .font(.footnote)
                }
            }
            .card()
        } else if submission.isGrading {
            HStack(spacing: 12) {
                ProgressView()
                Text("AI 正在批改，稍等片刻…")
                    .font(.subheadline)
                Spacer()
                StatusBadge(status: submission.status)
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                StatusBadge(status: submission.status)
                if let message = submission.errorMessage, submission.status == .failed {
                    Text(message).font(.footnote).foregroundStyle(Theme.danger)
                }
                Text("照片已保存。可以让 AI 批改，也可以自己录入题数、正确数和错题。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .card()
        }
    }

    /// 对错比例条：光谱色 = 对，珊瑚红 = 错
    private var ratioBar: some View {
        let total = max(submission.totalCount, 1)
        let right = CGFloat(min(submission.correctCount, total)) / CGFloat(total)
        return GeometryReader { geo in
            HStack(spacing: 2) {
                Capsule()
                    .fill(LinearGradient(colors: [XueQingTheme.barSkyStart, XueQingTheme.barIndigoStart],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, (geo.size.width - 2) * right))
                Capsule().fill(Theme.coralGradient)
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private var mistakeSummary: String {
        let wrong = max(submission.totalCount - submission.correctCount, 0)
        var counts: [String: Int] = [:]
        for m in mistakes { counts[m.type, default: 0] += 1 }
        let types = counts.sorted { $0.value > $1.value }.prefix(2).map { "\($0.key) ×\($0.value)" }
        return ([wrong > 0 ? "错 \(wrong)" : "全对"] + types).joined(separator: " · ")
    }

    // MARK: - 照片

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if images.isEmpty {
                Text("没有找到照片").foregroundStyle(.secondary)
            } else {
                HStack {
                    if hasMarks {
                        Picker("显示", selection: $showMarks) {
                            Text("圈注").tag(true)
                            Text("原图").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                    Spacer()
                    Text("第 \(currentPage + 1) / \(images.count) 页")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TabView(selection: $currentPage) {
                    ForEach(images.indices, id: \.self) { i in
                        if let image = displayImage(i) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .onTapGesture { previewIndex = i }
                                .tag(i)
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .always : .never))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .frame(height: 380)
                .background(Color(hex: 0xF8FAFC))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8,
                                                  bottomTrailingRadius: 8, topTrailingRadius: 28, style: .continuous))

                Text(showingAnnotated ? "点图片可放大。保存和分享的是圈注后的图片。" : "点图片可放大。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card(padding: 10)
    }

    // MARK: - 错题

    private var mistakesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("错题 \(mistakes.count)").font(.headline)
                SpectrumMiniBars().scaleEffect(0.75)
                Spacer()
                Button("添加错题", systemImage: "plus") {
                    editingMistake = Mistake(no: "", type: errorTypes.first ?? "其他", point: "", note: "")
                }
                .font(.subheadline)
            }
            .padding(.horizontal, 2)
            .padding(.top, 4)

            if mistakes.isEmpty {
                Text("没有错题。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            }
            ForEach(mistakes) { m in
                MistakeCard(
                    mistake: m,
                    selected: selectedMistakeID == m.id,
                    onEdit: { editingMistake = m }
                )
                .onTapGesture { select(m) }
            }
            if mistakes.contains(where: \.hasMark) {
                Text("点错题卡片，照片上对应的圈会高亮。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)
            }
        }
    }

    private var commentCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("评语").font(.headline)
            TextField("写几句评语（可选）", text: $submission.summary, axis: .vertical)
                .lineLimit(2...8)
        }
        .card()
    }

    // MARK: - 底部操作栏

    private var bottomBar: some View {
        HStack(spacing: 8) {
            if isDone {
                Menu {
                    Button("保存本页", systemImage: "square.and.arrow.down") {
                        Task { await save([exportImages[safe: currentPage]].compactMap { $0 }) }
                    }
                    if images.count > 1 {
                        Button("全部保存（\(images.count) 页）", systemImage: "square.and.arrow.down.on.square") {
                            Task { await save(exportImages) }
                        }
                    }
                } label: {
                    barIcon("保存", systemImage: "square.and.arrow.down")
                }
                .disabled(images.isEmpty || saving)

                if let image = exportImages[safe: currentPage] {
                    ShareLink(
                        item: Image(uiImage: image),
                        preview: SharePreview(shareTitle, image: Image(uiImage: image))
                    ) {
                        barIcon("分享", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    confirmingRegrade = true
                } label: {
                    VStack(spacing: 3) {
                        AIStar(size: 19)
                        Text("重批").font(.caption2).foregroundStyle(Theme.gold)
                    }
                    .frame(width: 48, height: 48)
                }
                .disabled(submission.isGrading)

                Button {
                    withAnimation { submission.reviewed.toggle() }
                } label: {
                    if submission.reviewed {
                        Label("已确认", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(Theme.sky)
                            .background(Theme.sky.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        GradientButtonLabel(height: 48) {
                            Label("确认无误", systemImage: "checkmark")
                        }
                    }
                }
                .accessibilityHint(submission.reviewed ? "再点一次取消确认" : "AI 可能看错手写内容，核对后再确认")
            } else {
                Button {
                    submission.errorMessage = nil
                    submission.status = .done
                    editingScore = true
                } label: {
                    Text("手动录入")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(Theme.accentText)
                        .background(XueQingTheme.chipBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(submission.isGrading)

                Button {
                    AnalysisCoordinator.shared.enqueue(submission)
                } label: {
                    GradientButtonLabel(height: 48) {
                        HStack(spacing: 6) {
                            AIStar(size: 15)
                            Text(submission.isGrading ? "批改中…" : "AI 批改")
                        }
                    }
                }
                .disabled(submission.isGrading)
                .opacity(submission.isGrading ? 0.6 : 1)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private func barIcon(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage).font(.system(size: 19))
            Text(text).font(.caption2)
        }
        .foregroundStyle(.primary)
        .frame(width: 48, height: 48)
    }

    // MARK: - 动作

    private var shareTitle: String {
        "\(submission.student?.name ?? "作业") \(submission.subject) \(submission.date.dayLabel)"
    }

    private func select(_ m: Mistake) {
        if selectedMistakeID == m.id {
            selectedMistakeID = nil
        } else {
            selectedMistakeID = m.id
            if let page = m.page, m.box != nil, images.indices.contains(page - 1) {
                showMarks = true
                withAnimation { currentPage = page - 1 }
            }
        }
        refreshHighlight()
    }

    private func saveMistake(_ m: Mistake) {
        if let i = mistakes.firstIndex(where: { $0.id == m.id }) {
            mistakes[i] = m
        } else {
            mistakes.append(m)
        }
    }

    private func deleteMistake(_ id: UUID) {
        mistakes.removeAll { $0.id == id }
        if selectedMistakeID == id { selectedMistakeID = nil }
    }

    private func refreshAnnotated() {
        annotated = images.enumerated().map { index, image in
            ImageAnnotator.render(image, mistakes: mistakes, pageIndex: index)
        }
        refreshHighlight()
    }

    private func refreshHighlight() {
        guard let id = selectedMistakeID,
              let m = mistakes.first(where: { $0.id == id }),
              m.hasMark, let page = m.page,
              images.indices.contains(page - 1)
        else {
            highlightPage = nil
            highlightImage = nil
            return
        }
        highlightImage = ImageAnnotator.render(images[page - 1], mistakes: mistakes, pageIndex: page - 1, highlightID: id)
        highlightPage = page - 1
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

// MARK: - 错题卡片

private struct MistakeCard: View {
    let mistake: Mistake
    let selected: Bool
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            MistakeNumber(text: mistake.no.trimmed.isEmpty ? "?" : mistake.no.trimmed)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if !mistake.type.isEmpty {
                        Chip(text: mistake.type, color: Theme.color(forErrorType: mistake.type))
                    }
                    if !mistake.point.trimmed.isEmpty {
                        Text(mistake.point)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                if !mistake.note.trimmed.isEmpty {
                    Text(mistake.note).font(.subheadline)
                }
                if !mistake.hasMark {
                    Text("未在照片上圈出")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Button(action: onEdit) {
                Image(systemName: "square.and.pencil")
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("编辑错题")
        }
        .card(padding: 12, radius: 14)
        .overlay(
            LinearGradient(colors: [Theme.coral.opacity(selected ? 0.16 : 0), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.coral, lineWidth: selected ? 1.5 : 0)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - 错题编辑

struct MistakeEditor: View {
    @State var draft: Mistake
    let isNew: Bool
    let errorTypes: [String]
    let onSave: (Mistake) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("题号", text: $draft.no)
                    Picker("错误类型", selection: $draft.type) {
                        ForEach(errorTypes, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("知识点", text: $draft.point)
                    TextField("说明", text: $draft.note, axis: .vertical)
                        .lineLimit(2...6)
                }
                if let page = draft.page, draft.box != nil {
                    Section {
                        Label("已在第 \(page) 页圈出", systemImage: "circle.dashed")
                            .foregroundStyle(Theme.danger)
                        Button("去掉圈注", role: .destructive) {
                            draft.box = nil
                            draft.page = nil
                        }
                    }
                }
                if !isNew {
                    Section {
                        Button("删除这道错题", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "添加错题" : "编辑错题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                }
            }
        }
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
