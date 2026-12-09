import SwiftUI
import SwiftData

/// 作业详情页（暗夜星卷视觉版）：暗房画框式红圈检视、百分比得分仪表卡、珊瑚红左边框错题卡片。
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

    private var displayImages: [UIImage] {
        hasMarks && showMarks && annotated.count == images.count ? annotated : images
    }

    private var headerTitle: String {
        if let name = submission.student?.name, !name.isEmpty {
            return "\(name) · \(submission.subject)作业"
        }
        return "\(submission.subject) · \(submission.title)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                darkroomPhotoCard
                gradingSection
                if submission.status == .done {
                    scoreDashboardCard
                    mistakesSection
                    summaryCard
                    reviewedCard
                }
            }
            .padding(16)
        }
        .background(XueQingTheme.pageBackground.ignoresSafeArea())
        .navigationTitle(headerTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                StatusBadge(status: submission.status)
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

    // MARK: - 暗房画框式照片与红圈检视

    private var darkroomPhotoCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 11) {
                HStack {
                    Text(images.isEmpty ? "没有找到照片" : "第 \(currentPage + 1) / \(images.count) 页 · 点击可放大")
                        .font(.caption)
                        .foregroundStyle(Color(hex: 0xCBD5E1))
                    Spacer()
                    if hasMarks {
                        Button {
                            showMarks.toggle()
                        } label: {
                            Text(showMarks ? "红圈标注：开" : "红圈标注：关")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(showMarks ? Color(hex: 0xFDA4AF) : Color(hex: 0xCBD5E1))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    showMarks ? Color(hex: 0xF43F5E, alpha: 0.25) : Color.white.opacity(0.12),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !images.isEmpty {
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
                    .frame(height: 350)
                    .background(Color(hex: 0x020617), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    HStack {
                        Button {
                            Task { await save([displayImages[safe: currentPage]].compactMap { $0 }) }
                        } label: {
                            Label("保存本页", systemImage: "square.and.arrow.down")
                                .font(.caption)
                                .foregroundStyle(Color(hex: 0xCBD5E1))
                        }
                        Spacer()
                        if images.count > 1 {
                            Button {
                                Task { await save(displayImages) }
                            } label: {
                                Label("全部保存", systemImage: "square.and.arrow.down.on.square")
                                    .font(.caption)
                                    .foregroundStyle(Color(hex: 0xCBD5E1))
                            }
                            Spacer()
                        }
                        if let image = displayImages[safe: currentPage] {
                            ShareLink(
                                item: Image(uiImage: image),
                                preview: SharePreview(shareTitle, image: Image(uiImage: image))
                            ) {
                                Label("分享图片", systemImage: "square.and.arrow.up")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color(hex: 0xA5B4FC))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                    .padding(.horizontal, 4)
                }
            }
            .padding(14)
            .background(XueQingTheme.starrySlate, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

            Text("\(submission.title) · \(submission.date.shortLabel)" + (hasMarks && showMarks ? " · 保存和分享的是圈注后的图片" : ""))
                .font(.caption)
                .foregroundStyle(XueQingTheme.textSecondary)
                .padding(.horizontal, 6)
        }
    }

    // MARK: - 未批改/失败时的批改触发区

    @ViewBuilder
    private var gradingSection: some View {
        if submission.status != .done {
            XueQingCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let message = submission.errorMessage, submission.status == .failed {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(XueQingTheme.barCoralEnd)
                    }
                    if !submission.isGrading {
                        Button {
                            AnalysisCoordinator.shared.enqueue(submission)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(XueQingTheme.starlightGold)
                                Text("AI 批改这份作业")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(XueQingTheme.aiMagicGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    if submission.needsGrading {
                        Button {
                            submission.errorMessage = nil
                            submission.status = .done
                        } label: {
                            Label("手动录入结果", systemImage: "pencil")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(XueQingTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 百分比得分仪表卡

    private var scoreDashboardCard: some View {
        let pctText = submission.accuracy.map { String(format: "%.0f%%", $0 * 100) } ?? "-"
        return XueQingCard {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Text(pctText)
                        .font(.subheadline.monospacedDigit().weight(.black))
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                        .background(
                            LinearGradient(colors: [XueQingTheme.barIndigoStart, XueQingTheme.barIndigoEnd], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本次得分（可微调）")
                            .font(.caption)
                            .foregroundStyle(XueQingTheme.textSecondary)
                        Text("正确 \(submission.correctCount) / 共 \(submission.totalCount) 题")
                            .font(.headline.monospacedDigit().weight(.heavy))
                            .foregroundStyle(XueQingTheme.textPrimary)
                    }
                    Spacer()
                    Button {
                        confirmingRegrade = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "sparkles").font(.caption2)
                            Text("重批").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(XueQingTheme.chipForeground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(XueQingTheme.chipBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Divider()
                Stepper("题目总数：\(submission.totalCount)", value: $submission.totalCount, in: 0...300)
                    .font(.subheadline.monospacedDigit())
                Stepper("正确题数：\(submission.correctCount)", value: $submission.correctCount, in: 0...max(submission.totalCount, 0))
                    .font(.subheadline.monospacedDigit())
            }
        }
    }

    // MARK: - 珊瑚红左边框错题卡片

    private var mistakesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("错题明细（\(mistakes.count)）")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XueQingTheme.textSecondary)
                Spacer()
                Button {
                    mistakes.append(Mistake(no: "", type: errorTypes.first ?? "其他", point: "", note: ""))
                } label: {
                    Label("添加错题", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(XueQingTheme.chipForeground)
                }
            }
            .padding(.horizontal, 4)

            ForEach($mistakes) { $m in
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color(hex: 0xF43F5E))
                        .frame(width: 4)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(m.no.trimmed.isEmpty ? "错题" : "第 \(m.no) 题")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(XueQingTheme.crimsonRed, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                            Picker("类型", selection: $m.type) {
                                ForEach(typeOptions(including: m.type), id: \.self) { Text($0).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(XueQingTheme.starlightAmber)

                            Spacer()

                            if let page = m.page, m.box != nil {
                                Button("去掉圈注") {
                                    m.box = nil
                                    m.page = nil
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(hex: 0xF43F5E))
                                .buttonStyle(.plain)
                                .accessibilityLabel("去掉第 \(page) 页圈注")
                            }

                            Button(role: .destructive) {
                                mistakes.removeAll { $0.id == m.id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(XueQingTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            TextField("题号", text: $m.no)
                                .frame(width: 68)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 10))
                            TextField("知识点", text: $m.point)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .font(.subheadline)

                        TextField("错因说明", text: $m.note, axis: .vertical)
                            .font(.footnote)
                            .foregroundStyle(XueQingTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 10))

                        if let page = m.page, m.box != nil {
                            Text("已在第 \(page) 页照片圈出位置")
                                .font(.caption2)
                                .foregroundStyle(XueQingTheme.textSecondary)
                        }
                    }
                    .padding(12)
                }
                .background(XueQingTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
                )
            }
        }
    }

    private var summaryCard: some View {
        XueQingCard {
            Text("作业评语")
                .font(.caption.weight(.bold))
                .foregroundStyle(XueQingTheme.chipForeground)
                .padding(.bottom, 8)
            TextField("输入面向老师的客观评语", text: $submission.summary, axis: .vertical)
                .font(.subheadline)
                .padding(10)
                .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var reviewedCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            XueQingCard(padding: 14) {
                Toggle("已人工核对确认", isOn: $submission.reviewed)
                    .font(.subheadline.weight(.bold))
                    .tint(XueQingTheme.emeraldGreen)
            }
            Text("AI 可能看错手写内容，建议快速核对后再开启确认。")
                .font(.caption)
                .foregroundStyle(XueQingTheme.textSecondary)
                .padding(.horizontal, 6)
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
