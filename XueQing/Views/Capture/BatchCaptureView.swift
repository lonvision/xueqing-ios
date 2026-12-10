import SwiftUI
import SwiftData
import PhotosUI

/// 按名单连拍：深色全屏，一次处理一位学生，保存后自动跳到下一位。
struct BatchCaptureView: View {
    let students: [Student]
    let subject: String
    let title: String
    var startIndex = 0
    /// 进入前今天已经拍过的学生
    var alreadyCaptured: Set<PersistentIdentifier> = []

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var index = 0
    @State private var showingScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var capturedIDs: Set<PersistentIdentifier> = []
    @State private var skippedIDs: Set<PersistentIdentifier> = []
    @State private var savedCount = 0
    @State private var errorText: String?

    // 连拍固定用「暗夜星卷」深色
    private let bg = XueQingTheme.starryDeep
    private let panel = XueQingTheme.starryNavy
    private let dim = Color(hex: 0xA5B4CB)

    private var current: Student? {
        students.indices.contains(index) ? students[index] : nil
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x1C2550), bg, Color(hex: 0x070B16)],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                topBar
                if let student = current {
                    progress
                    avatarStrip
                    nameCard(student)
                    controls
                } else {
                    finished
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onAppear {
            capturedIDs = alreadyCaptured
            index = min(max(startIndex, 0), students.count)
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

    // MARK: - 顶部

    private var topBar: some View {
        HStack {
            Button("结束") { dismiss() }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(panel, in: Capsule())
            Spacer()
            Text("\(subject) · \(title)")
                .font(.subheadline)
                .foregroundStyle(dim)
                .lineLimit(1)
            Spacer()
            Menu {
                Button("上一位", systemImage: "chevron.left") { index = max(0, index - 1) }
                    .disabled(index == 0)
                Button("回到第一位", systemImage: "arrow.uturn.backward") { index = 0 }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 36)
                    .background(panel, in: Circle())
            }
            .accessibilityLabel("更多")
        }
        .buttonStyle(.plain)
    }

    private var progress: some View {
        VStack(spacing: 8) {
            HStack {
                Text("第 \(index + 1) / \(students.count) 位")
                Spacer()
                Text("已拍 \(capturedIDs.count) · 跳过 \(skippedIDs.count)")
            }
            .font(.footnote)
            .foregroundStyle(dim)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(panel)
                    Capsule().fill(XueQingTheme.progressSpectrumGradient)
                        .frame(width: geo.size.width * CGFloat(capturedIDs.count) / CGFloat(max(students.count, 1)))
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - 学生头像条

    private var avatarStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(students.enumerated()), id: \.offset) { i, student in
                        Button {
                            index = i
                        } label: {
                            avatar(student, isCurrent: i == index)
                        }
                        .buttonStyle(.plain)
                        .id(i)
                    }
                }
                .padding(.vertical, 2)
            }
            .onAppear { proxy.scrollTo(index, anchor: .center) }
            .onChange(of: index) { _, i in
                withAnimation { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }

    private func avatar(_ student: Student, isCurrent: Bool) -> some View {
        let id = student.persistentModelID
        let captured = capturedIDs.contains(id)
        let skipped = skippedIDs.contains(id)
        return VStack(spacing: 5) {
            ZStack {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.indigoGradient)
                } else if captured {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.skyGradient)
                } else if skipped {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(XueQingTheme.starlightGold.opacity(0.2))
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panel)
                }
                if captured && !isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                } else if skipped && !isCurrent {
                    Text("跳").font(.system(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0xFCD34D))
                } else {
                    Text(String(student.name.prefix(1)))
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(isCurrent ? .white : dim)
                }
            }
            .frame(width: 40, height: 40)
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(Color(hex: 0xA5B4FC), lineWidth: isCurrent ? 2 : 0)
                    .padding(-3)
            )
            Text(student.name)
                .font(.caption2.weight(isCurrent ? .bold : .regular))
                .foregroundStyle(isCurrent ? .white : dim)
                .lineLimit(1)
        }
        .frame(width: 48)
        .padding(.vertical, 3)
    }

    // MARK: - 当前学生

    private func nameCard(_ student: Student) -> some View {
        let paper = UnevenRoundedRectangle(
            topLeadingRadius: 12, bottomLeadingRadius: 12,
            bottomTrailingRadius: 12, topTrailingRadius: 44, style: .continuous
        )
        return VStack(spacing: 10) {
            Text("现在拍")
                .font(.subheadline)
                .foregroundStyle(dim)
            Text(student.name)
                .font(.system(size: 56, weight: .black))
                .tracking(4)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text("第 \(index + 1) 位")
                .font(.subheadline)
                .foregroundStyle(dim)
            if capturedIDs.contains(student.persistentModelID) {
                Label("今天已拍过，再拍会新增一份", systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color(hex: 0x7DD3FC))
            } else {
                Text("把作业放进框里 · 可连续扫多页")
                    .font(.footnote)
                    .foregroundStyle(Color(hex: 0xCBD5E1))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .padding(.top, 6)
            }
        }
        .padding(24)
        .frame(maxWidth: 280, maxHeight: 360)
        .background(
            paper.fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.03)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(paper.stroke(Color(hex: 0xCBD5E1, alpha: 0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        .overlay(alignment: .topTrailing) {
            AIStar(size: 28).offset(x: 10, y: -18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 底部按钮

    private var controls: some View {
        HStack(alignment: .top) {
            PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                sideButton("相册", systemImage: "photo")
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showingScanner = true
            } label: {
                VStack(spacing: 6) {
                    ZStack {
                        Circle().fill(AngularGradient(
                            colors: [XueQingTheme.barSkyStart, XueQingTheme.barIndigoStart, XueQingTheme.barCoralStart, XueQingTheme.barSkyStart],
                            center: .center))
                        Circle().fill(bg).padding(6)
                        Circle().fill(Color(hex: 0xF8FAFC)).padding(12)
                        Image(systemName: "doc.viewfinder")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(XueQingTheme.starrySlate)
                    }
                    .frame(width: 86, height: 86)
                    Text("扫描").font(.footnote)
                }
            }
            .buttonStyle(.plain)
            .disabled(!DocumentScanner.isSupported)
            .opacity(DocumentScanner.isSupported ? 1 : 0.4)
            .accessibilityLabel("扫描作业")

            Spacer()

            Button {
                skipCurrent()
            } label: {
                sideButton("跳过", systemImage: "forward")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
    }

    private func sideButton(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 22))
                .frame(width: 52, height: 52)
                .background(panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(text).font(.footnote)
        }
        .frame(width: 72)
        .padding(.top, 16)
    }

    // MARK: - 完成

    private var finished: some View {
        VStack(spacing: 16) {
            Spacer()
            SpectrumMiniBars()
                .scaleEffect(2.6)
                .frame(height: 64)
            Text("名单拍完了")
                .font(.title.bold())
            Text(AppConfig.autoAnalyze
                 ? "本次录入 \(savedCount) 份，正在后台 AI 批改。"
                 : "本次录入 \(savedCount) 份，已保存。需要时在「今日」点「AI 批改」。")
                .font(.subheadline)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
            if !skippedIDs.isEmpty {
                Button("补拍跳过的 \(skippedIDs.count) 位") {
                    if let i = students.firstIndex(where: { skippedIDs.contains($0.persistentModelID) }) {
                        index = i
                    }
                }
                .foregroundStyle(Color(hex: 0xA5B4FC))
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Text("完成")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.actionGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 动作

    private func skipCurrent() {
        guard let student = current else { return }
        if !capturedIDs.contains(student.persistentModelID) {
            skippedIDs.insert(student.persistentModelID)
        }
        advance()
    }

    /// 跳到下一位；已经到最后时进入完成页
    private func advance() {
        index += 1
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
            skippedIDs.remove(student.persistentModelID)
            savedCount += 1
            if AppConfig.autoAnalyze {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            advance()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
